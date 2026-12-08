import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'core.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsState();
}

class _AnalyticsState extends ConsumerState<AnalyticsScreen> {
  final teks = TextEditingController();
  Map<String, dynamic>? hasil;
  bool busy = false;

  Future<void> klasifikasi() async {
    if (teks.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      final r = await sb.rpc('ml_classify', params: {'p_teks': teks.text});
      if (mounted) setState(() => hasil = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) toast(context, errMsg(e), err: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _sec(String t, String? sub) => SectionTitle(t, sub: sub);

  Widget _box(Widget child) => Container(
        width: double.infinity, padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.pal.line)),
        child: child,
      );

  Widget _bar(String l, String r, double v, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(l, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Text(r, style: TextStyle(fontSize: 12, color: context.pal.muted)),
          ]),
          const SizedBox(height: 5),
          AnimatedBar(value: v, color: c),
        ]),
      );

  Widget _async<T>(AsyncValue<T> v, VoidCallback retry, Widget Function(T) build) => v.when(
        loading: () => const SkeletonList(count: 1, padding: EdgeInsets.zero),
        error: (e, _) => ErrorBox(e, onRetry: retry),
        data: build,
      );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final rules = ref.watch(rulesP);
    return Scaffold(
      appBar: AppBar(title: const Text('Analitik Cerdas', style: TextStyle(fontWeight: FontWeight.w800)), backgroundColor: pal.bg),
      body: RefreshIndicator(
        onRefresh: () async { ref.invalidate(forecastP); ref.invalidate(riskP); ref.invalidate(loyaltyP); ref.invalidate(notesSumP); ref.invalidate(modelsP); },
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.science_outlined, size: 20, color: pal.brand), const SizedBox(width: 10),
              const Expanded(child: Text('Model dilatih dari data simulasi. Hasilnya indikatif untuk demonstrasi metode, bukan prediksi yang andal untuk keputusan bisnis nyata.',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
            ]),
          ),

          _sec('Prakiraan permintaan 14 hari', 'Regresi linear: tren waktu dan hari dalam minggu'),
          _async(ref.watch(forecastP), () => ref.invalidate(forecastP), (rows) {
            final n = rows.length;
            return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: math.max(n * 44.0, 300), height: 190, child: CustomPaint(painter: ForecastPainter(rows, pal.brand, pal, rules.kapasitas))),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 14, runSpacing: 4, children: [
                _leg(pal.brand.withValues(alpha: .35), 'Prediksi model'), _leg(pal.brand, 'Sudah tercatat'), _leg(pal.danger, 'Batas ${rules.kapasitas}'),
              ]),
              const SizedBox(height: 6),
              Text('Garis tipis = rentang ±1 simpangan baku. Jika porsi tercatat sudah melebihi prediksi, perkiraan akhir minimal sebesar porsi tercatat.',
                  style: TextStyle(fontSize: 11.5, color: pal.muted)),
            ]));
          }),

          _sec('Risiko pembatalan', 'Regresi logistik pada pesanan aktif'),
          _async(ref.watch(riskP), () => ref.invalidate(riskP), (rows) {
            final w = rows.where((r) => r['pita'] == 'Waspada').toList();
            return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${w.length} dari ${rows.length} pesanan aktif berstatus Waspada', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (w.isEmpty) Text('Tidak ada pesanan berisiko.', style: TextStyle(color: pal.muted)),
              for (final r in w.take(8))
                _bar('${r['kode']} · ${r['nama']}', '${((r['probabilitas'] as num) * 100).round()}% · ${r['porsi']} porsi · ${sumberLabel('${r['sumber']}')}',
                    (r['probabilitas'] as num).toDouble() / 0.5, pal.warning),
            ]));
          }),

          _sec('Pelanggan loyal', 'SVM linear pada recency, frekuensi, monetary'),
          _async(ref.watch(loyaltyP), () => ref.invalidate(loyaltyP), (rows) {
            final mx = rows.fold<double>(1, (m, r) => math.max(m, (r['skor'] as num).toDouble()));
            final loyal = rows.where((r) => r['segmen'] == 'Loyal').length;
            return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$loyal loyal dari ${rows.length} pelanggan teratas (menurut skor)', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final r in rows.take(8))
                _bar('${r['nama']} · ${r['segmen']}', '${r['pesanan']} pesanan · Rp${(r['belanja_juta'] as num).toStringAsFixed(1)} jt · ${r['recency_hari']} hr lalu',
                    (r['skor'] as num).toDouble() / mx, r['segmen'] == 'Loyal' ? pal.success : pal.warning),
            ]));
          }),

          _sec('Klasifikasi catatan menu', 'Naive Bayes pada catatan modifikasi'),
          _async(ref.watch(notesSumP), () => ref.invalidate(notesSumP), (rows) {
            final total = rows.fold<int>(0, (s, r) => s + (r['jumlah'] as int));
            return _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final r in rows)
                _bar(kategoriLabel(r['kategori']), '${r['jumlah']} catatan · contoh: ${r['contoh']}', total == 0 ? 0 : (r['jumlah'] as int) / total,
                    r['kategori'] == 'alergi' ? pal.danger : pal.brand),
              const Divider(height: 24),
              const Text('Coba klasifikasi', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(controller: teks, onSubmitted: (_) => klasifikasi(), decoration: InputDecoration(
                hintText: 'mis. jangan pakai kacang ya',
                suffixIcon: IconButton(icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow_rounded), onPressed: busy ? null : klasifikasi),
              )),
              if (hasil != null) ...[
                const SizedBox(height: 10),
                Text('Kategori: ${kategoriLabel(hasil!['kelas'])}', style: TextStyle(fontWeight: FontWeight.w800, color: pal.brandText)),
                if ((hasil!['probabilitas'] as Map).isEmpty)
                  Text('Tidak ada kata yang dikenal model.', style: TextStyle(fontSize: 12, color: pal.muted))
                else
                  for (final e in ((hasil!['probabilitas'] as Map).entries.toList()..sort((a, b) => (b.value as num).compareTo(a.value as num))))
                    _bar(kategoriLabel(e.key), '${((e.value as num) * 100).toStringAsFixed(0)}%', (e.value as num).toDouble(), pal.brand),
              ],
            ]));
          }),

          _sec('Kualitas model', 'Hasil validasi pada data simulasi'),
          _async(ref.watch(modelsP), () => ref.invalidate(modelsP), (rows) => Column(children: [
                for (final m in rows)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(16), width: double.infinity,
                    decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m['algoritma']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(_ringkas(m), style: const TextStyle(fontSize: 13)),
                      if (m['catatan'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${m['catatan']}', style: TextStyle(fontSize: 12, color: pal.muted))),
                    ]),
                  ),
              ])),
        ]),
      ),
    );
  }

  String _ringkas(Map<String, dynamic> m) {
    final x = Map<String, dynamic>.from(m['metrics'] as Map);
    switch ('${m['name']}') {
      case 'permintaan':
        final a = Map<String, dynamic>.from(x['model'] as Map), b = Map<String, dynamic>.from(x['baseline_rata_rata'] as Map);
        return 'MAE ${a['MAE']} porsi, R² ${a['R2']} (baseline rata-rata: R² ${b['R2']})';
      case 'pembatalan':
        return 'ROC-AUC ${x['auc']}, PR-AUC ${x['ap']} (acak: 0.5 dan ${x['laju_dasar']})';
      case 'loyalitas':
        return 'Akurasi ${x['akurasi_cv']} vs baseline ${x['baseline_akurasi']}, F1 ${x['f1_cv']} (${x['pelanggan']} pelanggan)';
      default:
        return 'Akurasi CV ${x['akurasi_cv']}, F1 makro ${x['f1_macro_cv']} (baseline ${x['baseline']}), ${x['n']} contoh latih';
    }
  }

  Widget _leg(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 5),
        Text(t, style: TextStyle(fontSize: 12, color: context.pal.muted)),
      ]);
}

class ForecastPainter extends CustomPainter {
  ForecastPainter(this.rows, this.col, this.pal, this.cap);
  final List<Map<String, dynamic>> rows;
  final Color col;
  final Pal pal;
  final int cap;

  @override
  void paint(Canvas c, Size s) {
    final n = rows.length;
    if (n == 0) return;
    var mx = cap.toDouble();
    for (final r in rows) {
      mx = math.max(mx, math.max((r['atas'] as num).toDouble(), (r['terisi'] as num).toDouble()));
    }
    mx *= 1.08;
    final bottom = s.height - 24;
    final slot = s.width / n;
    final bw = slot * 0.62;
    double y(num v) => bottom - (v / mx) * (bottom - 8);

    final capPaint = Paint()..color = pal.danger.withValues(alpha: .7)..strokeWidth = 1.2;
    for (double x = 0; x < s.width; x += 8) {
      c.drawLine(Offset(x, y(cap.toDouble())), Offset(math.min(x + 4, s.width), y(cap.toDouble())), capPaint);
    }
    final axis = Paint()..color = pal.line..strokeWidth = 1;
    c.drawLine(Offset(0, bottom), Offset(s.width, bottom), axis);

    for (var i = 0; i < n; i++) {
      final r = rows[i];
      final x0 = i * slot + (slot - bw) / 2;
      final pred = (r['prediksi'] as num).toDouble(), booked = (r['terisi'] as num).toDouble();
      c.drawRRect(RRect.fromLTRBR(x0, y(pred), x0 + bw, bottom, const Radius.circular(5)), Paint()..color = col.withValues(alpha: .35));
      if (booked > 0) {
        c.drawRRect(RRect.fromLTRBR(x0 + bw * .22, y(booked), x0 + bw * .78, bottom, const Radius.circular(4)), Paint()..color = col);
      }
      final cx = x0 + bw / 2;
      final wh = Paint()..color = pal.muted..strokeWidth = 1.4;
      c.drawLine(Offset(cx, y((r['atas'] as num).toDouble())), Offset(cx, y((r['bawah'] as num).toDouble())), wh);
      c.drawLine(Offset(cx - 4, y((r['atas'] as num).toDouble())), Offset(cx + 4, y((r['atas'] as num).toDouble())), wh);
      c.drawLine(Offset(cx - 4, y((r['bawah'] as num).toDouble())), Offset(cx + 4, y((r['bawah'] as num).toDouble())), wh);

      final d = DateTime.parse('${r['tgl']}');
      final tp = TextPainter(
        text: TextSpan(text: DateFormat('E\nd', 'id_ID').format(d), style: TextStyle(fontSize: 10, color: pal.muted, height: 1.1)),
        textAlign: TextAlign.center, textDirection: TextDirection.ltr,
      )..layout(maxWidth: slot);
      tp.paint(c, Offset(i * slot + (slot - tp.width) / 2, bottom + 3));
    }
  }

  @override
  bool shouldRepaint(covariant ForecastPainter o) => o.rows != rows || o.pal != pal || o.cap != cap;
}
