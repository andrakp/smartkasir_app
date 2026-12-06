// Layar Transaksi Kasir POS (Point of Sale) & Keranjang Belanja Dinamis SmartKasir
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/database_helper.dart';
import '../helpers/thermal_receipt_helper.dart';
import '../models/produk.dart';
import '../models/pelanggan.dart';
import '../models/cart_item.dart';
import '../models/transaksi.dart';

class TransaksiPosPage extends StatefulWidget {
  const TransaksiPosPage({super.key});

  @override
  State<TransaksiPosPage> createState() => _TransaksiPosPageState();
}

class _TransaksiPosPageState extends State<TransaksiPosPage> {
  // Warna utama Navy Poliban
  static const Color _navy = Color(0xFF1E3A8A);

  // Format mata uang Rupiah
  final _currency = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  // Data Sesi Kasir & Pelanggan
  int _activeCashierId = 1;
  String _activeCashierName = 'Ahmad Kasir';
  List<Pelanggan> _daftarPelanggan = [];
  int? _idPelangganTerpilih; // null = Pelanggan Umum

  // Filter Kategori & Pencarian
  int _kategoriTerpilih = 0;
  final List<String> _kategoriList = ['Semua', 'Makanan', 'Minuman', 'Snack'];
  final _searchController = TextEditingController();
  String _keywordPencarian = '';

  // Data Produk dari SQLite
  late Future<List<Produk>> _produkFuture;

  // State Keranjang Belanja Dinamis (In-Memory Cart State)
  final Map<int, CartItem> _cart = {};

  // Perhitungan Akumulasi Keranjang
  int get _totalItemCart => _cart.values.fold(0, (sum, item) => sum + item.kuantiti);
  double get _totalBelanjaCart => _cart.values.fold(0.0, (sum, item) => sum + item.subtotal);

  // Objek pelanggan yang sedang dipilih (dicari dari ID)
  Pelanggan? get _pelangganTerpilih {
    if (_idPelangganTerpilih == null) return null;
    for (final p in _daftarPelanggan) {
      if (p.id == _idPelangganTerpilih) return p;
    }
    return null;
  }

  String get _namaPelangganTampil => _pelangganTerpilih?.namaPelanggan ?? 'Pelanggan Umum';

  @override
  void initState() {
    super.initState();
    _produkFuture = DatabaseHelper.instance.getAllProduk();
    _muatSesiKasirDanPelanggan();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Membaca nilai int dari SharedPreferences dengan aman (mencoba beberapa kunci)
  int? _bacaInt(SharedPreferences prefs, List<String> keys) {
    for (final k in keys) {
      final v = prefs.get(k);
      if (v is int) return v;
      if (v is String) {
        final parsed = int.tryParse(v);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  // Membaca nilai String dari SharedPreferences dengan aman (mencoba beberapa kunci)
  String? _bacaString(SharedPreferences prefs, List<String> keys) {
    for (final k in keys) {
      final v = prefs.get(k);
      if (v is String && v.isNotEmpty) return v;
    }
    return null;
  }

  // Memuat data kasir aktif dari SharedPreferences dan daftar pelanggan dari SQLite
  Future<void> _muatSesiKasirDanPelanggan() async {
    final prefs = await SharedPreferences.getInstance();
    final pelangganList = await DatabaseHelper.instance.getAllPelanggan();
    if (!mounted) return;
    setState(() {
      // Mendukung kunci dari modul M12 (active_cashier_*) maupun M14 (*_kasir_aktif)
      _activeCashierId = _bacaInt(prefs, ['active_cashier_id', 'id_kasir_aktif']) ?? 1;
      _activeCashierName =
          _bacaString(prefs, ['active_cashier_name', 'nama_kasir_aktif']) ?? 'Ahmad Kasir';
      _daftarPelanggan = pelangganList;
    });
  }

  // Memuat katalog produk dari basis data SQLite
  void _muatKatalogProduk() {
    setState(() {
      if (_keywordPencarian.trim().isNotEmpty) {
        _produkFuture = DatabaseHelper.instance.searchProduk(_keywordPencarian.trim());
      } else {
        _produkFuture = DatabaseHelper.instance.getProdukByKategori(_kategoriList[_kategoriTerpilih]);
      }
    });
  }

  // Menampilkan pesan singkat di bawah layar
  void _tampilkanPesan(String pesan, Color warna) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: warna,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  // Menambahkan produk ke dalam keranjang
  void _tambahKeCart(Produk produk) {
    if (produk.id == null) return;

    if (produk.stok <= 0) {
      _tampilkanPesan('Stok ${produk.nama} habis!', Colors.red.shade700);
      return;
    }

    setState(() {
      final item = _cart[produk.id!];
      if (item != null) {
        if (!item.tambahKuantiti()) {
          _tampilkanPesan(
            'Stok tidak mencukupi! Maksimal ${produk.nama} adalah ${produk.stok}',
            Colors.orange.shade800,
          );
        }
      } else {
        _cart[produk.id!] = CartItem(produk: produk, kuantiti: 1);
      }
    });
  }

  // Mengurangi kuantiti atau menghapus item dari keranjang
  void _kurangiDariCart(int idProduk) {
    setState(() {
      final item = _cart[idProduk];
      if (item == null) return;
      if (item.kuantiti > 1) {
        item.kurangiKuantiti();
      } else {
        _cart.remove(idProduk);
      }
    });
  }

  // Menghapus item tertentu dari keranjang
  void _hapusItemCart(int idProduk) {
    setState(() {
      _cart.remove(idProduk);
    });
  }

  // Mengosongkan keranjang belanja
  void _resetCart() {
    setState(() {
      _cart.clear();
      _idPelangganTerpilih = null;
    });
  }

  // Dialog konfirmasi kosongkan keranjang
  void _konfirmasiKosongkan() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kosongkan Keranjang?'),
        content: const Text('Seluruh barang belanjaan di keranjang akan dihapus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              _resetCart();
            },
            child: const Text('Kosongkan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text('Transaksi Kasir POS'),
        centerTitle: true,
        actions: [
          if (_cart.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Kosongkan Keranjang',
              onPressed: _konfirmasiKosongkan,
            ),
        ],
      ),
      body: Column(
        children: [
          // 1. BILAH INFO SESI KASIR BERTUGAS & PILIHAN MEMBER PELANGGAN
          _buildBilahKasirPelanggan(),

          // 2. KOTAK PENCARIAN PRODUK
          _buildKotakPencarian(),

          // 3. FILTER KATEGORI PRODUK
          _buildFilterKategori(),
          const SizedBox(height: 8),

          // 4. GRID KATALOG PRODUK DARI SQLITE
          Expanded(child: _buildGridKatalog()),
        ],
      ),

      // 5. BILAH KERANJANG BAWAH (STICKY BOTTOM CART BAR)
      bottomSheet: _cart.isEmpty ? null : _buildBilahKeranjang(),
    );
  }

  // ---------------------------------------------------------------
  // WIDGET BAGIAN-BAGIAN HALAMAN
  // ---------------------------------------------------------------

  Widget _buildBilahKasirPelanggan() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Colors.white,
      child: Row(
        children: [
          // Info Kasir Aktif
          Expanded(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: _navy.withValues(alpha: 0.1),
                  child: const Icon(Icons.badge_outlined, size: 18, color: _navy),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Kasir Bertugas:', style: TextStyle(fontSize: 10, color: Colors.grey)),
                      Text(
                        _activeCashierName,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _navy),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Dropdown Pilihan Pelanggan CRM (memakai ID agar aman dari error dropdown)
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  value: _pelangganTerpilih == null ? null : _idPelangganTerpilih,
                  isExpanded: true,
                  hint: const Text('Pelanggan Umum', style: TextStyle(fontSize: 12)),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Pelanggan Umum', style: TextStyle(fontSize: 12)),
                    ),
                    ..._daftarPelanggan.where((p) => p.id != null).map(
                          (p) => DropdownMenuItem<int?>(
                            value: p.id,
                            child: Text(
                              '${p.namaPelanggan} (${p.kodePelanggan})',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                  ],
                  onChanged: (val) {
                    setState(() => _idPelangganTerpilih = val);
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKotakPencarian() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Cari barang atau scan SKU...',
          prefixIcon: const Icon(Icons.search, size: 20, color: _navy),
          suffixIcon: _keywordPencarian.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    _keywordPencarian = '';
                    _muatKatalogProduk();
                  },
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
        ),
        onChanged: (val) {
          _keywordPencarian = val;
          _muatKatalogProduk();
        },
      ),
    );
  }

  Widget _buildFilterKategori() {
    return SizedBox(
      height: 38,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _kategoriList.length,
        itemBuilder: (context, index) {
          final isSelected = _kategoriTerpilih == index;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_kategoriList[index]),
              selected: isSelected,
              selectedColor: _navy,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: isSelected ? Colors.white : Colors.black87,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              onSelected: (selected) {
                if (selected) {
                  _kategoriTerpilih = index;
                  _searchController.clear();
                  _keywordPencarian = '';
                  _muatKatalogProduk();
                }
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildGridKatalog() {
    return FutureBuilder<List<Produk>>(
      future: _produkFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Terjadi kesalahan: ${snapshot.error}'));
        }
        final produkList = snapshot.data ?? [];
        if (produkList.isEmpty) {
          return const Center(child: Text('Katalog barang kosong'));
        }

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: 180,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: produkList.length,
          itemBuilder: (context, index) => _buildKartuProduk(produkList[index]),
        );
      },
    );
  }

  Widget _buildKartuProduk(Produk p) {
    final inCartQty = _cart[p.id]?.kuantiti ?? 0;
    final isOutOfStock = p.stok <= 0;

    return Card(
      elevation: 1,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: inCartQty > 0 ? _navy : Colors.transparent,
          width: inCartQty > 0 ? 1.5 : 0,
        ),
      ),
      child: InkWell(
        onTap: isOutOfStock ? null : () => _tambahKeCart(p),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Badge Kategori
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      p.kategori,
                      style: TextStyle(fontSize: 10, color: Colors.blue.shade900, fontWeight: FontWeight.bold),
                    ),
                  ),
                  // Badge Jumlah di Keranjang
                  if (inCartQty > 0)
                    CircleAvatar(
                      radius: 11,
                      backgroundColor: _navy,
                      child: Text(
                        '$inCartQty',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Nama Produk
              Text(
                p.nama,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),

              // Harga Jual
              Text(
                _currency.format(p.hargaJual),
                style: const TextStyle(color: _navy, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 4),

              // Indikator Stok
              Row(
                children: [
                  Icon(
                    isOutOfStock ? Icons.cancel_outlined : Icons.inventory_2_outlined,
                    size: 12,
                    color: isOutOfStock ? Colors.red : (p.stok <= 5 ? Colors.orange : Colors.green),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isOutOfStock ? 'Stok Habis' : 'Stok: ${p.stok}',
                    style: TextStyle(
                      fontSize: 10,
                      color: isOutOfStock ? Colors.red : Colors.grey.shade700,
                      fontWeight: isOutOfStock ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBilahKeranjang() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Info Total Kuantiti & Tagihan
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$_totalItemCart item dipilih', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  Text(
                    _currency.format(_totalBelanjaCart),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _navy),
                  ),
                ],
              ),
            ),
            // Tombol Buka Lembar Keranjang Belanja
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.shopping_cart_checkout, size: 20),
              label: const Text('Bayar', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: _tampilkanLembarKeranjang,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // LEMBAR KERANJANG (BOTTOM SHEET)
  // ---------------------------------------------------------------
  void _tampilkanLembarKeranjang() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setModalState) {
            // Memperbarui tampilan sheet dan halaman utama sekaligus
            void segarkan() {
              setModalState(() {});
              setState(() {});
              if (_cart.isEmpty) Navigator.pop(sheetContext);
            }

            final items = _cart.values.toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
                top: 16,
                left: 16,
                right: 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Lembar Keranjang
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.shopping_cart_outlined, color: _navy),
                            const SizedBox(width: 8),
                            Text(
                              'Keranjang Belanja ($_totalItemCart Item)',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    const Divider(),

                    // Daftar Item Belanja di Keranjang
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (context, index) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final idProduk = item.produk.id!;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.produk.nama,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                      Text('${_currency.format(item.produk.hargaJual)} x ${item.kuantiti}',
                                          style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                      Text(_currency.format(item.subtotal),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold, color: _navy, fontSize: 12)),
                                    ],
                                  ),
                                ),
                                // Tombol Kurang / Tambah / Hapus
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                                  onPressed: () {
                                    _kurangiDariCart(idProduk);
                                    segarkan();
                                  },
                                ),
                                Text('${item.kuantiti}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline, color: _navy),
                                  onPressed: () {
                                    _tambahKeCart(item.produk);
                                    segarkan();
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.grey, size: 20),
                                  tooltip: 'Hapus Item',
                                  onPressed: () {
                                    _hapusItemCart(idProduk);
                                    segarkan();
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const Divider(),

                    // Ringkasan Total Belanja
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Tagihan Belanja:',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        Text(_currency.format(_totalBelanjaCart),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _navy)),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Tombol Lanjut ke Dialog Pembayaran
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navy,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _tampilkanDialogPembayaran();
                        },
                        child: const Text(
                          'Lanjutkan Pembayaran Tunai / QRIS',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------
  // DIALOG PEMBAYARAN (HITUNG UANG BAYAR & KEMBALIAN)
  // ---------------------------------------------------------------
  void _tampilkanDialogPembayaran() {
    final bayarController = TextEditingController();
    double nominalBayar = 0.0;
    String metodePembayaran = 'TUNAI';
    final total = _totalBelanjaCart;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final kembali = nominalBayar - total;
            final isLunas = nominalBayar >= total;

            void setNominal(double nilai) {
              setDialogState(() {
                nominalBayar = nilai;
                bayarController.text = nilai.toInt().toString();
              });
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Pembayaran Transaksi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Total Tagihan Box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _navy.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Pembayaran:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                          Text(
                            _currency.format(total),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _navy),
                          ),
                          Text('Pelanggan: $_namaPelangganTampil', style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Pilihan Metode Bayar
                    Row(
                      children: ['TUNAI', 'QRIS', 'TRANSFER'].map((metode) {
                        final isSel = metodePembayaran == metode;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: ChoiceChip(
                              label: Text(
                                metode,
                                style: TextStyle(fontSize: 10, color: isSel ? Colors.white : Colors.black87),
                              ),
                              selected: isSel,
                              selectedColor: _navy,
                              showCheckmark: false,
                              onSelected: (val) {
                                if (!val) return;
                                setDialogState(() => metodePembayaran = metode);
                                // Non-tunai otomatis dibayar pas
                                if (metode != 'TUNAI') setNominal(total);
                              },
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),

                    // Input Field Nominal Bayar
                    TextField(
                      controller: bayarController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Nominal Uang Diterima',
                        prefixText: 'Rp ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onChanged: (val) {
                        // Membuang titik/koma/spasi agar "50.000" tetap terbaca 50000
                        final bersih = val.replaceAll(RegExp(r'[^0-9]'), '');
                        setDialogState(() {
                          nominalBayar = double.tryParse(bersih) ?? 0.0;
                        });
                      },
                    ),
                    const SizedBox(height: 8),

                    // Tombol Pecahan Cepat
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ActionChip(
                          label: const Text('Uang Pas', style: TextStyle(fontSize: 11)),
                          onPressed: () => setNominal(total),
                        ),
                        ...[20000, 50000, 100000].where((n) => n >= total).map((nom) {
                          return ActionChip(
                            label: Text(_currency.format(nom), style: const TextStyle(fontSize: 11)),
                            onPressed: () => setNominal(nom.toDouble()),
                          );
                        }),
                      ],
                    ),
                    const Divider(height: 24),

                    // Tampilan Kembalian
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Uang Kembalian:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        Text(
                          isLunas ? _currency.format(kembali) : 'Kurang ${_currency.format(kembali.abs())}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isLunas ? Colors.green.shade700 : Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: _navy),
                  onPressed: !isLunas
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          _eksekusiSimpanTransaksi(nominalBayar, kembali, metodePembayaran);
                        },
                  child: const Text('Selesaikan Transaksi', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------
  // SIMPAN TRANSAKSI KE SQLITE (ACID) & POTONG STOK OTOMATIS
  // ---------------------------------------------------------------
  Future<void> _eksekusiSimpanTransaksi(double nominalBayar, double kembali, String metode) async {
    // Salin isi keranjang dulu untuk ditampilkan di struk
    final itemsStruk = _cart.values.toList();
    final totalStruk = _totalBelanjaCart;
    final totalItemStruk = _totalItemCart;
    final namaPelanggan = _namaPelangganTampil;

    try {
      final nomorFaktur = await DatabaseHelper.instance.generateNomorFaktur();
      final waktu = DateTime.now();

      // Buat objek Transaksi Induk
      final trx = Transaksi(
        nomorFaktur: nomorFaktur,
        tanggalTransaksi: waktu.toIso8601String(),
        idKaryawan: _activeCashierId,
        idPelanggan: _pelangganTerpilih?.id,
        totalItem: totalItemStruk,
        totalBelanja: totalStruk,
        nominalBayar: nominalBayar,
        nominalKembali: kembali,
        metodePembayaran: metode,
        statusTransaksi: 'SELESAI',
        namaKaryawan: _activeCashierName,
        namaPelanggan: namaPelanggan,
      );

      // Buat list Detail Transaksi
      final details = itemsStruk.map((item) {
        return DetailTransaksi(
          idTransaksi: 0, // Diisi otomatis oleh DatabaseHelper.simpanTransaksi
          idProduk: item.produk.id!,
          namaProduk: item.produk.nama,
          hargaSatuan: item.produk.hargaJual,
          jumlahQty: item.kuantiti,
          subtotal: item.subtotal,
        );
      }).toList();

      // Eksekusi ACID Transaction
      await DatabaseHelper.instance.simpanTransaksi(trx, details);

      if (!mounted) return;

      // Kosongkan keranjang & segarkan stok katalog
      _resetCart();
      _muatKatalogProduk();

      // Tampilkan Dialog Struk Digital
      _tampilkanStrukSukses(
        transaksi: trx,
        details: details,
        waktu: waktu,
        items: itemsStruk,
      );
    } catch (e) {
      if (!mounted) return;
      _tampilkanPesan('Gagal menyimpan transaksi: $e', Colors.red);
    }
  }

  // ---------------------------------------------------------------
  // DIALOG STRUK DIGITAL
  // ---------------------------------------------------------------
  void _tampilkanStrukSukses({
    required Transaksi transaksi,
    required List<DetailTransaksi> details,
    required DateTime waktu,
    required List<CartItem> items,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green, size: 28),
            SizedBox(width: 8),
            Expanded(child: Text('Transaksi Berhasil!')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('No Faktur: ${transaksi.nomorFaktur}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('Waktu: ${DateFormat('dd/MM/yyyy HH:mm').format(waktu)}'),
              Text('Kasir: $_activeCashierName'),
              Text('Pelanggan: ${transaksi.namaPelanggan ?? "Pelanggan Umum"}'),
              Text('Metode: ${transaksi.metodePembayaran}'),
              const Divider(),

              // Rincian barang
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${item.produk.nama}\n${item.kuantiti} x ${_currency.format(item.produk.hargaJual)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(_currency.format(item.subtotal), style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
              const Divider(),

              _barisStruk('Total Belanja:', _currency.format(transaksi.totalBelanja), tebal: true),
              _barisStruk('Uang Bayar:', _currency.format(transaksi.nominalBayar)),
              _barisStruk('Uang Kembali:', _currency.format(transaksi.nominalKembali), tebal: true, warna: Colors.green),
            ],
          ),
        ),
        actions: [
          // [BARU MINGGU 15]: Tombol Preview & Cetak Struk Thermal 58mm (ESC/POS)
          OutlinedButton.icon(
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('Struk Thermal 58mm'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _navy,
              side: const BorderSide(color: _navy),
            ),
            onPressed: () {
              ThermalReceiptHelper.showThermalPreviewDialog(
                context,
                transaksi: transaksi,
                details: details,
              );
            },
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _navy),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Transaksi Baru', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _barisStruk(String label, String nilai, {bool tebal = false, Color? warna}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(
          nilai,
          style: TextStyle(
            fontWeight: tebal ? FontWeight.bold : FontWeight.normal,
            color: warna,
          ),
        ),
      ],
    );
  }
}
