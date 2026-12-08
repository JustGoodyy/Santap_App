import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'analytics.dart';
import 'core.dart';
import 'screens_ops.dart' show RekapView;

double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key, required this.onOpenOrders});
  final void Function(String filter) onOpenOrders;
  @override
  ConsumerState<DashboardScreen> createState() => _DashState();
}

class _DashState extends ConsumerState<DashboardScreen> {
  int days = 30;

  @override
  Widget build(BuildContext context) => ref.watch(dashP(days)).when(
        loading: () => const SkeletonList(count: 6),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(dashP(days))),
        data: (d) {
          final pal = context.pal;
          final rules = ref.watch(rulesP);
          final cur = _n(d['omzet_periode']), prev = _n(d['omzet_sebelumnya']);
          final delta = prev == 0 ? null : (cur - prev) / prev * 100;
          final pesanan = _n(d['pesanan_periode']);
          final batalPct = pesanan == 0 ? 0.0 : _n(d['batal_periode']) / pesanan * 100;
          final width = MediaQuery.sizeOf(context).width;
          final columns = width >= 900 ? 3 : 2;
          final w = (width - 32 - 10 * (columns - 1)) / columns;
          final tren = [for (final t in (d['tren'] as List)) _n(t['omzet'])];
          final ma = [for (var i = 0; i < tren.length; i++) _avg(tren.sublist(i < 6 ? 0 : i - 6, i + 1))];
          final pipe = (d['pipeline'] as List).cast<Map>();
          final alerts = (d['perhatian'] as List).cast<Map>();
          return RefreshIndicator(
            onRefresh: () async { ref.invalidate(dashP(days)); await ref.read(dashP(days).future); },
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [pal.brand.withValues(alpha: .08), pal.brand.withValues(alpha: .03)]),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: pal.brand.withValues(alpha: .15)),
                ),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(side: BorderSide.none, foregroundColor: pal.brandText, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Rekap produksi')),
                    body: const RekapView(),
                  ))),
                  icon: const Icon(Icons.soup_kitchen_outlined),
                  label: const Text('Lihat porsi yang harus dimasak'),
                ),
              ),
              const SizedBox(height: 10),
              if (d['ada_simulasi'] == true)
                Container(
                  margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Icon(Icons.science_outlined, size: 20, color: pal.brand), const SizedBox(width: 10),
                    const Expanded(child: Text('Data simulasi dipakai untuk demo. Angka bukan transaksi nyata.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                  ]),
                ),
              Row(children: [
                for (final p in [7, 30, 90])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(label: Text('$p hari'), selected: days == p, selectedColor: pal.soft, onSelected: (_) => setState(() => days = p)),
                  ),
              ]),
              const SizedBox(height: 12),
              FadeSlideIn(child: Wrap(spacing: 10, runSpacing: 10, children: [
                _kpi(context, w, 'Omzet hari ini', rpc(_n(d['omzet_hari_ini'])), 'Bulan ini ${rpc(_n(d['omzet_bulan']))}', Icons.payments_rounded, pal.success),
                _kpi(context, w, 'Omzet $days hari', rpc(cur), delta == null ? 'Belum ada pembanding' : '${delta >= 0 ? '▲' : '▼'} ${delta.abs().toStringAsFixed(0)}% vs periode lalu', Icons.trending_up_rounded, delta == null || delta >= 0 ? pal.success : pal.danger),
                _kpi(context, w, 'Piutang', rpc(_n(d['piutang_nilai'])), '${d['piutang_jumlah']} pesanan belum bayar', Icons.hourglass_top_rounded, pal.warning),
                _kpi(context, w, 'Pesanan masuk', '${pesanan.toInt()}', 'Rata-rata ${rpc(_n(d['rata_nilai']))}', Icons.receipt_long_rounded, pal.info),
                _kpi(context, w, 'Tingkat batal', '${batalPct.toStringAsFixed(1)}%', 'Nilai batal ${rpc(_n(d['batal_nilai']))}', Icons.cancel_outlined, pal.danger),
                _kpi(context, w, 'Omzet 7 hari', rpc(_n(d['omzet_7h'])), 'Terkonfirmasi lunas', Icons.calendar_view_week_rounded, pal.success),
              ])),
              _sec(context, 'Tren omzet', 'Rata-rata bergerak 7 hari'),
              _box(context, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(height: 150, width: double.infinity, child: CustomPaint(painter: LinePainter(ma, pal.brand, pal.line))),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(_dm((d['tren'] as List).first['tgl']), style: TextStyle(fontSize: 11.5, color: pal.muted)),
                  Text('Puncak ${rpc(ma.isEmpty ? 0 : ma.reduce((a, b) => a > b ? a : b))}/hari', style: TextStyle(fontSize: 11.5, color: pal.muted)),
                  Text(_dm((d['tren'] as List).last['tgl']), style: TextStyle(fontSize: 11.5, color: pal.muted)),
                ]),
              ])),
              _sec(context, 'Proses pesanan', 'Ketuk untuk membuka daftar'),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final p in pipe)
                  Pressable(
                    onTap: () => widget.onOpenOrders(p['status'] == 'Pengantaran Tertunda' ? 'Sedang Diantar' : p['status'] as String),
                    child: Container(
                      width: w, padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        StatusChip(p['status'] as String),
                        const SizedBox(height: 10),
                        Text('${p['jumlah']}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                        Text(rpc(_n(p['nilai'])), style: TextStyle(fontSize: 12.5, color: pal.muted)),
                      ]),
                    ),
                  ),
              ]),
              _sec(context, 'Perlu perhatian', null),
              if (alerts.isEmpty)
                _box(context, Row(children: [Icon(Icons.check_circle_rounded, color: pal.success), const SizedBox(width: 10), const Text('Semua aman.', style: TextStyle(fontWeight: FontWeight.w600))]))
              else
                for (final a in alerts)
                  Pressable(
                    onTap: () => widget.onOpenOrders('Semua'),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: pal.line)),
                      child: Row(children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (a['jenis'] == 'tertunda' ? pal.danger : pal.warning).withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(a['jenis'] == 'tertunda' ? Icons.report_problem_rounded : (a['jenis'] == 'belum_produksi' ? Icons.alarm_rounded : Icons.hourglass_bottom_rounded),
                              size: 18, color: a['jenis'] == 'tertunda' ? pal.danger : pal.warning),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['kode']} · ${a['nama']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text('${a['detail']}', style: TextStyle(fontSize: 12.5, color: pal.muted)),
                        ])),
                        Icon(Icons.chevron_right_rounded, color: pal.muted),
                      ]),
                    ),
                  ),
              _sec(context, 'Menu terlaris', 'Berdasarkan omzet, $days hari'),
              _box(context, Column(children: [
                for (final m in (d['menu_terlaris'] as List).cast<Map>())
                  _bar(context, '${m['menu']}', '${_n(m['porsi']).toInt()} porsi · ${rpc(_n(m['omzet']))}', _n(m['omzet']) / _maxOf(d['menu_terlaris'] as List, 'omzet'), pal.brand),
              ])),
              _sec(context, 'Sumber pesanan', null),
              _box(context, Column(children: [
                for (final s in (d['sumber'] as List).cast<Map>())
                  _bar(context, sumberLabel('${s['sumber']}'), '${s['jumlah']} pesanan · ${rpc(_n(s['omzet']))}', _n(s['jumlah']) / _maxOf(d['sumber'] as List, 'jumlah'), pal.info),
              ])),
              _sec(context, 'Kapasitas 7 hari ke depan', 'Batas ${rules.kapasitas} porsi/hari'),
              _box(context, Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final k in (d['kapasitas_7h'] as List).cast<Map>()) _capCol(context, k, rules.kapasitas),
              ])),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen())),
                icon: const Icon(Icons.insights_outlined),
                label: const Text('Analitik data simulasi'),
              ),
            ]),
          );
        },
      );

  double _avg(List<double> v) => v.isEmpty ? 0 : v.reduce((a, b) => a + b) / v.length;
  double _maxOf(List l, String k) {
    var m = 1.0;
    for (final e in l) { if (_n(e[k]) > m) m = _n(e[k]); }
    return m;
  }
  String _dm(dynamic s) => DateFormat('d MMM', 'id_ID').format(DateTime.parse('$s'));

  Widget _sec(BuildContext c, String t, String? sub) => SectionTitle(t, sub: sub);

  Widget _box(BuildContext c, Widget child) => Container(
        width: double.infinity, padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: c.pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.pal.line)),
        child: child,
      );

  Widget _kpi(BuildContext c, double w, String label, String value, String sub, IconData ic, Color col) => Container(
        width: w, padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.pal.line),
          boxShadow: [BoxShadow(color: (c.pal.dark ? Colors.black : col).withValues(alpha: c.pal.dark ? .18 : .06), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: col.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)), child: Icon(ic, size: 16, color: col)),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: c.pal.muted, fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 12),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]))),
          const SizedBox(height: 3),
          Text(sub, style: TextStyle(fontSize: 11.5, color: col == c.pal.danger || col == c.pal.success ? col : c.pal.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
        ]),
      );

  Widget _bar(BuildContext c, String l, String r, double v, Color col) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(l, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5), overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Text(r, style: TextStyle(fontSize: 12, color: c.pal.muted)),
          ]),
          const SizedBox(height: 5),
          AnimatedBar(value: v, color: col),
        ]),
      );

  Widget _capCol(BuildContext c, Map k, int cap) {
    final p = _n(k['porsi']);
    final r = p / cap;
    final col = r >= .9 ? c.pal.danger : (r >= .5 ? c.pal.warning : c.pal.success);
    final d = DateTime.parse('${k['tgl']}');
    return Expanded(
      child: Column(children: [
        Text('${p.toInt()}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: col, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 4),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 70 * r.clamp(0.04, 1).toDouble()),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (_, h, __) => Container(height: h, margin: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5))),
        ),
        const SizedBox(height: 4),
        Text(DateFormat('E', 'id_ID').format(d), style: TextStyle(fontSize: 10.5, color: c.pal.muted)),
        Text('${d.day}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class LinePainter extends CustomPainter {
  LinePainter(this.v, this.color, this.grid);
  final List<double> v;
  final Color color, grid;

  @override
  void paint(Canvas c, Size s) {
    if (v.isEmpty) return;
    final mx = v.reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity).toDouble();
    final dx = v.length > 1 ? s.width / (v.length - 1) : 0.0;
    final pts = [for (var i = 0; i < v.length; i++) Offset(i * dx, s.height - (v[i] / mx) * (s.height - 8) - 4)];
    final gp = Paint()..color = grid..strokeWidth = 1;
    for (var k = 0; k < 4; k++) {
      final y = s.height * k / 3;
      c.drawLine(Offset(0, y), Offset(s.width, y), gp);
    }
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) { path.lineTo(p.dx, p.dy); }
    final area = Path.from(path)..lineTo(s.width, s.height)..lineTo(0, s.height)..close();
    c.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: .35), color.withValues(alpha: 0)]).createShader(Rect.fromLTWH(0, 0, s.width, s.height)));
    c.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant LinePainter o) => o.v != v || o.color != color || o.grid != grid;
}
