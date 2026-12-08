import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katering_app/checkout_store.dart';
import 'package:katering_app/core.dart';
import 'package:katering_app/order_revisions.dart';
import 'package:katering_app/shop_session.dart';
import 'package:katering_app/shops.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('pemilik bisa membuka formulir toko pada layar sempit',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ProviderScope(
        overrides: [shopMembershipsP.overrideWith((_) async => [])],
        child: const MaterialApp(home: ShopPicker(isAdmin: false))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daftarkan usaha katering'));
    await tester.pumpAndSettle();
    expect(find.text('Nama usaha'), findsOneWidget);
    expect(find.text('Alamat singkat untuk pelanggan'), findsOneWidget);
    expect(find.text('Buat toko'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('draf toko lama tetap terbaca dan pesanan toko lain terpisah', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final oldClient = CheckoutStore(prefs, 'pelanggan');
    await oldClient.edit({'nama': 'Rapat kantor'});
    final oldShop =
        CheckoutStore(prefs, checkoutAccountKey('pelanggan', legacyShopId));
    final otherShop =
        CheckoutStore(prefs, checkoutAccountKey('pelanggan', 'toko-b'));
    expect(oldShop.draft?['nama'], 'Rapat kantor');
    expect(otherShop.draft, isNull);
    await otherShop.prepare({'p_nama': 'Acara keluarga'});
    expect(oldShop.pending, isNull);
  });

  testWidgets(
      'dapur melihat selisih per menu dan bisa membaca revisi pada layar ponsel',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final order = Order(
        id: 'order-a',
        kode: 'ORD-01',
        nama: 'Pelanggan',
        wa: '',
        alamat: '',
        status: 'Pesanan Dikonfirmasi',
        tgl: today().add(const Duration(days: 7)),
        jam: '10:00',
        porsi: 400,
        total: 4000000,
        siap: false,
        items: const [],
        notes: const [],
        sumber: 'aplikasi',
        sim: false);
    Map<String, dynamic> item(int id, String name, int qty) =>
        {'menu_id': id, 'menu_nama': name, 'qty': qty};
    await tester.pumpWidget(ProviderScope(
        overrides: [
          kitchenHistoryP(order.id).overrideWith((_) async => [
                {
                  'id': 'revisi-a',
                  'state': 'approved',
                  'before_total': 4000000,
                  'after_total': 4000000,
                  'read_at': null,
                  'before_items': [item(1, 'Ayam', 300), item(2, 'Ikan', 100)],
                  'after_items': [item(1, 'Ayam', 280), item(2, 'Ikan', 120)],
                }
              ]),
        ],
        child:
            MaterialApp(home: RevisionScreen(order: order, role: 'Produksi'))));
    await tester.pumpAndSettle();
    expect(find.text('Ayam: 300 → 280 porsi (-20)'), findsOneWidget);
    expect(find.text('Ikan: 100 → 120 porsi (+20)'), findsOneWidget);
    expect(find.text('Tandai dibaca dapur'), findsOneWidget);
    expect(find.text('Setujui'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
