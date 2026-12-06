import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smartkasir_app/helpers/thermal_receipt_helper.dart';
import 'package:smartkasir_app/main.dart';
import 'package:smartkasir_app/models/transaksi.dart';

void main() {
  testWidgets('SmartKasirApp menampilkan SplashScreenPage', (WidgetTester tester) async {
    await tester.pumpWidget(const SmartKasirApp());

    expect(find.text('SmartKasir'), findsOneWidget);
    expect(find.byIcon(Icons.point_of_sale_rounded), findsOneWidget);

    // Ganti widget tree agar Timer pada SplashScreenPage dibersihkan melalui dispose()
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('ThermalReceiptHelper menghasilkan format struk 58mm dan CSV dengan benar', () {
    const trx = Transaksi(
      id: 1,
      nomorFaktur: 'INV-20261206-001',
      tanggalTransaksi: '2026-12-06T10:30:00.000',
      idKaryawan: 1,
      idPelanggan: 1,
      totalItem: 2,
      totalBelanja: 33000,
      nominalBayar: 50000,
      nominalKembali: 17000,
      metodePembayaran: 'TUNAI',
      namaKaryawan: 'Ahmad Kasir',
      namaPelanggan: 'Warung Bu Siti',
    );

    const details = [
      DetailTransaksi(
        idTransaksi: 1,
        idProduk: 1,
        namaProduk: 'Kopi Susu Gula Aren',
        hargaSatuan: 18000,
        jumlahQty: 1,
        subtotal: 18000,
      ),
      DetailTransaksi(
        idTransaksi: 1,
        idProduk: 2,
        namaProduk: 'Roti Bakar Cokelat',
        hargaSatuan: 15000,
        jumlahQty: 1,
        subtotal: 15000,
      ),
    ];

    final struk = ThermalReceiptHelper.generateThermalText58mm(
      transaksi: trx,
      details: details,
      profilToko: {
        'nama_toko': 'SmartKasir Poliban',
        'alamat_toko': 'Banjarmasin',
        'no_wa': '081234567890',
        'footer_struk': 'Terima Kasih!',
      },
    );

    expect(struk, contains('SMARTKASIR POLIBAN'));
    expect(struk, contains('INV-20261206-001'));
    expect(struk, contains('Kopi Susu Gula Aren'));
    expect(struk, contains('*** LUNAS & SAH ***'));

    final csv = ThermalReceiptHelper.generateCsvReport([trx]);
    expect(csv, contains('Nomor Faktur,Tanggal Transaksi,Kasir'));
    expect(csv, contains('INV-20261206-001,2026-12-06T10:30:00.000,Ahmad Kasir,Warung Bu Siti,TUNAI,2,33000,50000,17000'));
  });
}
