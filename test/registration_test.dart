import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katering_app/buyer.dart';

void main() {
  testWidgets('pendaftaran pemilik meminta nama usaha pada layar ponsel', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 720);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(const MaterialApp(home: RegisterScreen()));
    expect(find.text('Nama usaha katering'), findsNothing);
    await t.tap(find.text('Pemilik katering'));
    await t.pumpAndSettle();
    expect(find.text('Nomor WhatsApp usaha'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Nama lengkap pemilik'), 'Raja');
    final submit = find.text('Daftar sebagai pemilik');
    await t.ensureVisible(submit);
    await t.tap(submit);
    await t.pumpAndSettle();
    expect(find.text('Isi nama usaha katering.'), findsOneWidget);
    await t.ensureVisible(find.text('Pelanggan'));
    await t.tap(find.text('Pelanggan'));
    await t.pumpAndSettle();
    expect(find.text('Nama usaha katering'), findsNothing);
    expect(find.text('Raja'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
