import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:katering_app/core.dart';
import 'package:katering_app/main.dart';

double _lum(Color c) {
  double f(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double _contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  Order sample() => Order(
        id: '1', kode: 'SNT-001', nama: 'Budi', wa: '081234567890', alamat: 'Jl. Merdeka 1',
        status: 'Menunggu Pembayaran', tgl: today().add(const Duration(days: 8)), jam: '10:00',
        porsi: 60, total: 1500000, siap: false, items: [('Nasi Ayam', 60)], notes: ['Tanpa MSG'],
        sumber: 'aplikasi', sim: false,
      );

  Widget wrap(Widget child, {Brightness b = Brightness.light}) =>
      MaterialApp(theme: buildTheme(b), home: Scaffold(body: child));

  testWidgets('design system widgets render in light mode', (t) async {
    await t.pumpWidget(wrap(ListView(children: [
      const SectionTitle('Judul', sub: 'Subjudul', icon: Icons.event_rounded),
      const Empty('Belum ada data', sub: 'Coba lagi nanti'),
      OrderCard(sample(), showMoney: true, address: true, phone: 'masked', onTap: () {}),
      const AnimatedBar(value: .5, color: kAcc),
      PickerField(icon: Icons.event_rounded, label: 'Tanggal', hint: 'Pilih', onTap: () {}),
      QtyField(controller: TextEditingController(text: '50'), onChanged: () {}),
      const SkeletonList(count: 2),
    ])));
    expect(find.text('SNT-001'), findsOneWidget);
    expect(find.text('Belum ada data'), findsOneWidget);
    expect(find.text('Judul'), findsOneWidget);
    expect(find.text('Tanpa MSG'), findsOneWidget);
  });

  testWidgets('design system widgets render in dark mode', (t) async {
    await t.pumpWidget(wrap(ListView(children: [
      OrderCard(sample(), showMoney: true, address: true, phone: 'full'),
      const NoteBox(lines: ['Alergi kacang'], danger: true),
      const SkeletonList(count: 1),
    ]), b: Brightness.dark));
    expect(find.text('SNT-001'), findsOneWidget);
    expect(find.text('Alergi kacang'), findsOneWidget);
  });

  testWidgets('qty stepper bumps by 10', (t) async {
    final c = TextEditingController(text: '50');
    var changed = 0;
    await t.pumpWidget(wrap(QtyField(controller: c, onChanged: () => changed++)));
    await t.tap(find.byIcon(Icons.add_rounded));
    expect(c.text, '60');
    await t.tap(find.byIcon(Icons.remove_rounded));
    await t.tap(find.byIcon(Icons.remove_rounded));
    expect(c.text, '40');
    expect(changed, 3);
  });

  group('Rules', () {
    test('default sesuai perilaku lama', () {
      const r = Rules();
      expect(r.kapasitas, 500);
      expect(r.minPorsi, 50);
      expect(r.leadTime, 7);
      expect(r.batasBatal, 4);
      expect(r.jamMulai, 6);
      expect(r.jamSelesai, 18);
      expect(r.batasBayar, 5);
      expect(r.jamLabel, '06:00–18:00');
    });

    test('baca dari app_settings dengan fallback untuk nilai rusak', () {
      final r = Rules.fromMap({
        'kapasitas_harian': '300', 'min_porsi': '25', 'lead_time_hari': '10',
        'batas_batal_hari': '6', 'jam_antar_mulai': '8', 'jam_antar_selesai': '16', 'batas_bayar_hari': '7',
      });
      expect(r.kapasitas, 300);
      expect(r.minPorsi, 25);
      expect(r.leadTime, 10);
      expect(r.batasBatal, 6);
      expect(r.jamMulai, 8);
      expect(r.jamSelesai, 16);
      expect(r.batasBayar, 7);
      expect(Rules.fromMap({'kapasitas_harian': 'abc'}).kapasitas, 500);
      expect(Rules.fromMap(const {}).minPorsi, 50);
    });

    test('bolehBatal mengikuti batasBatal (H-4 = boleh sampai 4 hari sebelum)', () {
      const r = Rules(batasBatal: 4);
      expect(r.bolehBatal(today().add(const Duration(days: 4))), true);
      expect(r.bolehBatal(today().add(const Duration(days: 5))), true);
      expect(r.bolehBatal(today().add(const Duration(days: 3))), false);
      expect(r.bolehBatal(today()), false);
    });

    test('batasBayarTanggal menghitung H-batasBayar', () {
      const r = Rules(batasBayar: 5);
      expect(r.batasBayarTanggal(DateTime(2026, 12, 20)), DateTime(2026, 12, 15));
    });

    test('minTanggal mengikuti leadTime', () {
      const r = Rules(leadTime: 10);
      expect(r.minTanggal(), today().add(const Duration(days: 10)));
    });
  });

  group('Kontras WCAG (minimal 4.5:1 untuk teks)', () {
    for (final pal in [kLight, kDark]) {
      final mode = pal.dark ? 'dark' : 'light';
      test('teks semantik di atas tint solid ($mode)', () {
        expect(_contrast(pal.danger, pal.dangerSoft), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.warning, pal.warningSoft), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.success, pal.successSoft), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.info, pal.infoSoft), greaterThanOrEqualTo(4.5));
      });
      test('teks utama, muted, brand di atas bg/surface ($mode)', () {
        expect(_contrast(pal.ink, pal.surface), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.muted, pal.surface), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.muted, pal.bg), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.brand, pal.surface), greaterThanOrEqualTo(4.5));
      });
      test('teks tombol filled ($mode)', () {
        expect(_contrast(pal.onBrand, pal.brand), greaterThanOrEqualTo(4.5));
      });
      test('teks brand/warning/muted di atas tint soft ($mode)', () {
        expect(_contrast(pal.brandText, pal.soft), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.warningText, pal.soft), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.warningText, pal.warningSoft), greaterThanOrEqualTo(4.5));
        expect(_contrast(pal.muted, pal.soft), greaterThanOrEqualTo(4.5));
      });
    }
    test('teks putih di atas gradient header (light)', () {
      for (final g in kLight.grad) {
        expect(_contrast(Colors.white, g), greaterThanOrEqualTo(4.5));
      }
    });
    test('teks snackbar di atas background toast', () {
      expect(_contrast(Colors.white, const Color(0xFF33261D)), greaterThanOrEqualTo(4.5));
      expect(_contrast(Colors.white, const Color(0xFF3A2C22)), greaterThanOrEqualTo(4.5));
      expect(_contrast(Colors.white, const Color(0xFFB91C1C)), greaterThanOrEqualTo(4.5));
    });
  });
}
