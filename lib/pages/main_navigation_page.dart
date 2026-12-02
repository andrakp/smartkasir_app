// Mengimpor pustaka dasar antarmuka Flutter Material 3
import 'package:flutter/material.dart';

// Mengimpor layar Tab 0: Beranda & Katalog Produk (Modul M11)
import 'dashboard_page.dart';
// Mengimpor layar Tab 1: Transaksi Kasir POS & Keranjang Belanja (Modul M14)
import 'transaksi_pos_page.dart';
// Mengimpor layar Tab 2: Riwayat Penjualan & Laporan Omzet (Modul M14)
import 'riwayat_transaksi_page.dart';
// Mengimpor layar Tab 3: Profil Toko & Kelola Staf Karyawan (Modul M12)
import 'profil_toko_page.dart';

// Widget berstatus untuk mengelola kerangka navigasi bawah (BottomNavigationBar)
class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({super.key});

  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  // Warna utama Navy Poliban
  static const Color _navy = Color(0xFF1E3A8A);

  // Indeks tab menu yang sedang aktif (default: 0 = Beranda)
  int _currentIndex = 0;

  // Penghitung penyegaran: setiap pindah tab, Beranda & Riwayat dibangun ulang
  // agar stok produk dan laporan omzet selalu menampilkan data terbaru dari SQLite.
  int _refreshKey = 0;

  void _pindahTab(int index) {
    setState(() {
      _currentIndex = index;
      _refreshKey++;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Daftar 4 layar menu utama aplikasi SmartKasir (100% Aktif)
    final pages = <Widget>[
      // Indeks 0: Beranda (Katalog Produk & CRUD SQLite) — disegarkan tiap pindah tab
      DashboardPage(key: ValueKey('beranda_$_refreshKey')),
      // Indeks 1: Kasir POS — TIDAK disegarkan agar isi keranjang tidak hilang saat pindah tab
      const TransaksiPosPage(),
      // Indeks 2: Riwayat & Laporan Omzet — disegarkan tiap pindah tab
      RiwayatTransaksiPage(key: ValueKey('riwayat_$_refreshKey')),
      // Indeks 3: Profil Toko, Staf Karyawan & Pelanggan CRM
      const ProfilTokoPage(),
    ];

    return Scaffold(
      // IndexedStack menjaga state tiap tab (misalnya isi keranjang POS) tetap hidup
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),

      // Wadah dekorasi bilah navigasi bawah dengan efek elevasi bayangan halus
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _pindahTab,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: _navy,
          unselectedItemColor: Colors.grey.shade500,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
          unselectedLabelStyle: const TextStyle(fontSize: 10),
          items: const [
            // Tab 0: Beranda
            BottomNavigationBarItem(
              icon: Icon(Icons.storefront_outlined),
              activeIcon: Icon(Icons.storefront),
              label: 'Beranda',
            ),
            // Tab 1: Kasir POS
            BottomNavigationBarItem(
              icon: Icon(Icons.shopping_cart_outlined),
              activeIcon: Icon(Icons.shopping_cart),
              label: 'Kasir',
            ),
            // Tab 2: Riwayat Transaksi
            BottomNavigationBarItem(
              icon: Icon(Icons.receipt_long_outlined),
              activeIcon: Icon(Icons.receipt_long),
              label: 'Riwayat',
            ),
            // Tab 3: Toko & Pengaturan
            BottomNavigationBarItem(
              icon: Icon(Icons.store_outlined),
              activeIcon: Icon(Icons.store),
              label: 'Toko',
            ),
          ],
        ),
      ),
    );
  }
}
