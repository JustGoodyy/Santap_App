import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katering_app/core.dart';
import 'package:katering_app/screens_admin.dart';

void main() {
  testWidgets('Draf ambigu tidak mengambil 50 porsi dari menu pertama', (tester) async {
    await tester.pumpWidget(ProviderScope(overrides: [
      menusP.overrideWith((ref) async => [{'id': 1, 'nama':'Paket Melati', 'harga':20000}]),
      settingsP.overrideWith((ref) async => {}),
    ], child: const MaterialApp(home: CreateOrderScreen(
      original:'Pesan nasi kotak', sender:'628123456789',
      draft:{'date':'', 'time':'', 'items':[], 'notes':[], 'questions':['Menu yang mana?']},
    ))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Menu yang mana?'), findsOneWidget);
    expect(find.text('628123456789'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
