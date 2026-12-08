import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:santap_web/landing.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets('Navigasi landing pada lebar $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final label in ['Login akun toko', 'Masuk untuk memesan']) {
        await tester.pumpWidget(MaterialApp(
          key: ValueKey(label),
          home: const SantapLanding(),
          routes: {'/masuk': (_) => const Scaffold(body: Text('Form login'))},
        ));
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Form login'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
