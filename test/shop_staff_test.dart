import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:katering_app/shop_session.dart';
import 'package:katering_app/shop_staff.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const shop = Shop(
      '11111111-1111-4000-8000-000000000001', 'Dapur Melati', 'dapur-melati');
  final team = <Map<String, dynamic>>[];
  final requests = <Map<String, dynamic>>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    shopSession.active = shop;
    await Supabase.initialize(
        url: 'https://santap.example.test',
        publishableKey: 'test',
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false,
            persistSession: false,
            detectSessionInUri: false),
        httpClient: MockClient((req) async {
          var code = 200;
          Object data;
          if (req.url.path.endsWith('/shop_staff')) {
            expect(req.url.queryParameters['shop_id'], 'eq.${shop.id}');
            data = team;
          } else if (req.url.path.endsWith('/shop-staff')) {
            expect(req.headers['x-santap-shop'], shop.id);
            final input = jsonDecode(req.body) as Map<String, dynamic>;
            requests.add(input);
            if (input['username'] == 'terpakai') {
              code = 409;
              data = {'error': 'Username sudah terdaftar di toko ini.'};
            } else {
              code = 201;
              final login = '${shop.slug}/${input['username']}';
              team.add({
                'role': input['role'],
                'profiles': {'nama': input['name'], 'username': login}
              });
              data = {'login': login};
            }
          } else {
            throw StateError(req.url.path);
          }
          return http.Response(jsonEncode(data), code,
              request: req, headers: {'content-type': 'application/json'});
        }));
  });
  tearDownAll(() => Supabase.instance.dispose());

  test('ID login staf terpisah per toko dan format akun lama tetap berlaku',
      () {
    expect(loginEmail(' Dapur-Melati/Rina '),
        'rina@dapur-melati.staf.katering.app');
    expect(loginEmail('santap/rina'), 'rina@santap.staf.katering.app');
    expect(loginEmail('admin'), 'admin@katering.app');
    expect(loginEmail('buyer@example.test'), 'buyer@example.test');
  });

  testWidgets(
      'admin mendaftarkan kurir melalui menu staf dan melihat akun di daftar',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const ProviderScope(
        child: MaterialApp(home: Scaffold(body: StaffSettingsLink()))));
    await t.tap(find.text('Staf toko'));
    await t.pumpAndSettle();
    expect(find.text('Belum ada staf dapur atau kurir.'), findsOneWidget);
    await t.tap(find.text('Tambah staf'));
    await t.pumpAndSettle();
    final save = find.text('Daftarkan staf');
    Future<void> submit() async {
      final button = t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Daftarkan staf'));
      final action = button.onPressed! as Future<void> Function();
      // The Functions client serializes JSON on a real isolate.
      await t.runAsync(action);
      await t.pumpAndSettle();
    }

    await t.tap(save);
    await t.pumpAndSettle();
    expect(find.text('Password minimal 8 karakter.'), findsOneWidget);
    expect(requests, isEmpty);
    await t.enterText(find.widgetWithText(TextFormField, 'Nama staf'), 'Rina');
    await t.tap(find.text('Dapur'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kurir').last);
    await t.pumpAndSettle();
    final username = find.widgetWithText(TextFormField, 'Username staf');
    await t.enterText(username, 'terpakai');
    await t.enterText(find.widgetWithText(TextFormField, 'Password staf'),
        'test-fixture-only');
    await t.ensureVisible(save);
    await submit();
    expect(find.text('Username sudah terdaftar di toko ini.'), findsOneWidget);
    await t.enterText(username, 'rina');
    await t.ensureVisible(save);
    await submit();
    expect(requests.last['role'], 'Kurir');
    expect(find.text('Kurir · dapur-melati/rina'), findsOneWidget);
    expect(find.text('test-fixture-only'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
