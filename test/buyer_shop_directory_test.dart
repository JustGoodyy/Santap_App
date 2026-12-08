import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:katering_app/core.dart';
import 'package:katering_app/main.dart' show AuthGate;
import 'package:katering_app/shop_session.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const buyer = '11111111-1111-4000-8000-000000000001';
const melati = {
  'id': '22222222-2222-4000-8000-000000000002',
  'name': 'Dapur Melati',
  'slug': 'dapur-melati'
};
const santap = {'id': legacyShopId, 'name': 'Santap', 'slug': 'santap'};

class _TestAuthStorage extends GotrueAsyncStorage {
  final values = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => values[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async => values.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  List<Map<String, dynamic>> memberships = [];
  final menuRequests = <String?>[];
  var melatiHasMenu = true;
  var emailStatus = 'not_required';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({'santap.shop.$buyer': 'santap'});
    final transport = MockClient((request) async {
      final shop = request.headers['x-santap-shop'];
      Object response;
      switch (request.url.pathSegments.last) {
        case 'token':
          final expiry = DateTime.now()
                  .add(const Duration(days: 1))
                  .millisecondsSinceEpoch ~/
              1000;
          final payload = base64Url
              .encode(utf8.encode(jsonEncode({'exp': expiry, 'sub': buyer})));
          response = {
            'access_token': 'e30.$payload.sig',
            'refresh_token': 'test',
            'token_type': 'bearer',
            'expires_in': 86400,
            'user': {
              'id': buyer,
              'aud': 'authenticated',
              'email': jsonDecode(request.body)['email'],
              if (jsonDecode(request.body)['email'] == 'google@example.test')
                'app_metadata': {'provider': 'google'},
              if (jsonDecode(request.body)['email'] ==
                  'rina@dapur-melati.staf.katering.app')
                'app_metadata': {
                  'santap_staff': {'shop': melati['id']}
                },
              'created_at': '2026-01-01T00:00:00Z'
            }
          };
        case 'shop_staff':
          response = memberships;
        case 'buyer_email_status':
          response = emailStatus;
        case 'buyer-email':
          final action = jsonDecode(request.body);
          if (action['action'] == 'confirm') {
            if (action['proof'] != '12345678') {
              return http.Response('{"message":"Kode tidak cocok."}', 400,
                  headers: {'content-type': 'application/json'});
            }
            emailStatus = 'verified';
          }
          response = {'message': 'Periksa email.'};
        case 'logout':
          response = {};
        case 'catering_shops':
          response = request.url.queryParameters['id'] == 'eq.${melati['id']}'
              ? [melati]
              : [melati, santap];
        case 'profiles':
          response = {'id': buyer, 'role': 'Buyer', 'username': 'Pelanggan'};
        case 'my_role':
          response = 'Buyer';
        case 'app_settings':
        case 'shop_settings':
          response = [
            {'key': 'min_porsi', 'value': shop == melati['id'] ? '25' : '50'}
          ];
        case 'menus':
          menuRequests.add(shop);
          response = [
            if (shop != melati['id'] || melatiHasMenu)
              {
                'id': 1,
                'nama': shop == melati['id'] ? 'Paket Melati' : 'Paket Santap',
                'harga': 20000
              }
          ];
        default:
          throw StateError('Permintaan tidak terduga: ${request.url.path}');
      }
      return http.Response(jsonEncode(response), 200,
          request: request, headers: {'content-type': 'application/json'});
    });
    await Supabase.initialize(
        url: 'https://santap.example.test',
        publishableKey: 'test',
        httpClient: transport,
        authOptions: FlutterAuthClientOptions(
            pkceAsyncStorage: _TestAuthStorage(),
            autoRefreshToken: false,
            persistSession: false,
            detectSessionInUri: false));
  });
  setUp(() async {
    memberships = [];
    menuRequests.clear();
    melatiHasMenu = true;
    emailStatus = 'not_required';
    await sb.auth
        .signInWithPassword(email: 'buyer@example.test', password: 'test');
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets(
      'pelanggan memilih toko sebelum katalog dan bisa berganti menu serta ketentuan',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ListenableBuilder(
        listenable: shopSession,
        builder: (_, child) =>
            ProviderScope(key: ValueKey(shopSession.generation), child: child!),
        child: const MaterialApp(home: AuthGate())));
    await tester.pumpAndSettle();
    expect(find.text('Pilih toko katering'), findsOneWidget);
    expect(find.text('Santap'), findsOneWidget);
    expect(menuRequests, isEmpty);

    await tester.tap(find.text('Dapur Melati'));
    await tester.pumpAndSettle();
    expect(find.text('Paket Melati'), findsOneWidget);
    expect(find.text('Minimal 25 porsi per pesanan'), findsOneWidget);
    expect(menuRequests.last, melati['id']);

    await tester.tap(find.byTooltip('Ganti toko'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Santap'));
    await tester.pumpAndSettle();
    expect(find.text('Paket Santap'), findsOneWidget);
    expect(find.text('Paket Melati'), findsNothing);
    expect(find.text('Minimal 50 porsi per pesanan'), findsOneWidget);
    expect(menuRequests.last, legacyShopId);

    melatiHasMenu = false;
    await tester.tap(find.byTooltip('Ganti toko'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dapur Melati'));
    await tester.pumpAndSettle();
    expect(find.text('Toko ini belum memiliki menu aktif.'), findsOneWidget);
    expect(find.text('Pesan Sekarang'), findsNothing);
    final changeShop = find.widgetWithText(OutlinedButton, 'Ganti toko');
    expect(changeShop.hitTestable(), findsOneWidget);
    await tester.tap(changeShop);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Santap'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya, lanjutkan'));
    for (var i = 0; i < 10 && find.byType(TextField).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(sb.auth.currentUser, isNull);
    expect(find.byType(TextField), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).first, 'buyer@example.test');
    await tester.enterText(find.byType(TextField).last, 'test');
    final login = find.widgetWithText(FilledButton, 'Masuk');
    await tester.ensureVisible(login);
    await tester.tap(login);
    await tester.pumpAndSettle();
    expect(find.text('Pilih toko katering'), findsOneWidget);
    expect(sb.headers.containsKey('x-santap-shop'), isFalse);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets(
      'pembeli Google bisa memilih toko lalu memverifikasi kode sebelum memesan',
      (tester) async {
    emailStatus = 'pending';
    await sb.auth
        .signInWithPassword(email: 'google@example.test', password: 'test');
    await tester.pumpWidget(ListenableBuilder(
        listenable: shopSession,
        builder: (_, child) =>
            ProviderScope(key: ValueKey(shopSession.generation), child: child!),
        child: const MaterialApp(home: AuthGate())));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pengaturan email'), findsOneWidget);
    await tester.tap(find.text('Dapur Melati'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pesan'));
    await tester.pumpAndSettle();
    expect(find.text('Buat Pesanan'), findsNothing);
    await tester.tap(find.text('Buka pengaturan email'));
    await tester.pumpAndSettle();
    // FunctionsClient encodes and decodes its response on a background isolate.
    Future<void> submitEmailAction(String label, Finder result) async {
      final button = find.widgetWithText(FilledButton, label);
      await tester.runAsync(() => tester.tap(button));
      for (var attempt = 0; result.evaluate().isEmpty && attempt < 100; attempt++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(result, findsOneWidget);
    }
    await submitEmailAction('Kirim email verifikasi', find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '11111111');
    await submitEmailAction('Verifikasi email', find.text('Kode tidak cocok.'));
    await tester.pumpAndSettle();
    expect(find.text('Kode tidak cocok.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '12345678');
    await submitEmailAction('Verifikasi email', find.textContaining('Email terverifikasi.'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Email terverifikasi.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Data penerima'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    shopSession.endSession();
    await tester.pump(const Duration(minutes: 1));
  });

  test('staf langsung masuk ke toko keanggotaannya', () async {
    memberships = [
      {'role': 'Produksi', 'catering_shops': melati}
    ];
    await shopSession.restore(buyer);
    expect(shopSession.active.id, melati['id']);
    expect(shopSession.account, buyer);
  });

  test('ID staf membuka toko pemberi akun meski sebelumnya memilih toko lain',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('santap.shop.$buyer', 'santap');
    await sb.auth.signInWithPassword(
        email: loginEmail('dapur-melati/rina'), password: 'test');
    await shopSession.restore(buyer);
    expect(shopSession.active.id, melati['id']);
    await expectLater(shopSession.select(buyer, legacyShop), throwsStateError);
    expect(sb.headers['x-santap-shop'], melati['id']);
  });
}
