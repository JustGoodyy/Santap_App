import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:katering_app/whatsapp_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var reads = 0;
  var connected = false;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://santap.example.test',
      publishableKey: 'test',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, persistSession: false, detectSessionInUri: false),
      httpClient: MockClient((req) async {
        var status = 200;
        Map data = {};
        switch (req.url.pathSegments.last) {
          case 'shop_wa_status':
            reads++;
            if (reads == 1) {
              status = 400;
              data = {'message': 'Uji muat ulang'};
            } else if (connected) {
              data = {'number': '6281234567890', 'hook': 'test'};
            }
          case 'wa-connect':
            connected = true;
          default:
            throw StateError(req.url.path);
        }
        return http.Response(jsonEncode(data), status, request: req,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('coba lagi dan simpan memuat status perangkat tanpa error setState', (t) async {
    await t.pumpWidget(const MaterialApp(home: WhatsAppSettings()));
    await t.pumpAndSettle();
    await t.tap(find.text('Coba lagi'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.enterText(find.byType(TextField).first, '6281234567890');
    await t.enterText(find.byType(TextField).last, 'fixture');
    await t.runAsync(() => t.tap(find.text('Verifikasi dan simpan')));
    final registered = find.text('Nomor pengirim terdaftar: +6281234567890');
    for (var i = 0; registered.evaluate().isEmpty && i < 100; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(reads, 3);
    expect(find.text('Nomor pengirim terdaftar: +6281234567890'), findsOneWidget);
    expect(find.textContaining('Terjadi kesalahan:'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
