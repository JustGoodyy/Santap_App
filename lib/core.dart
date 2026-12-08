import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'shop_session.dart';

const kPri = Color(0xFFBC5A2E);
const kAcc = Color(0xFFE8A87C);

class Rules {
  const Rules({this.kapasitas = 500, this.minPorsi = 50, this.leadTime = 7, this.batasBatal = 4,
      this.jamMulai = 6, this.jamSelesai = 18, this.batasBayar = 5, this.batasRevisi = 2});
  final int kapasitas, minPorsi, leadTime, batasBatal, jamMulai, jamSelesai, batasBayar, batasRevisi;

  factory Rules.fromMap(Map<String, String> m) {
    int v(String k, int d) => int.tryParse(m[k] ?? '') ?? d;
    return Rules(
      kapasitas: v('kapasitas_harian', 500),
      minPorsi: v('min_porsi', 50),
      leadTime: v('lead_time_hari', 7),
      batasBatal: v('batas_batal_hari', 4),
      jamMulai: v('jam_antar_mulai', 6),
      jamSelesai: v('jam_antar_selesai', 18),
      batasBayar: v('batas_bayar_hari', 5),
      batasRevisi: v('batas_revisi_hari', 2),
    );
  }

  String get jamLabel => '${jamMulai.toString().padLeft(2, '0')}:00–${jamSelesai.toString().padLeft(2, '0')}:00';
  DateTime minTanggal() => today().add(Duration(days: leadTime));
  bool bolehBatal(DateTime tgl) => daysTo(tgl) >= batasBatal;
  DateTime batasBayarTanggal(DateTime tgl) => DateTime(tgl.year, tgl.month, tgl.day).subtract(Duration(days: batasBayar));
}

// ---------- tema ----------
class Pal {
  const Pal(this.bg, this.surface, this.line, this.muted, this.soft, this.dark,
      {required this.ink, required this.onBrand, required this.grad, required this.gradAlt,
       required this.dangerSoft, required this.warningSoft, required this.successSoft, required this.infoSoft,
       this.success = const Color(0xFF15803D), this.warning = const Color(0xFFA16207),
       this.danger = const Color(0xFFB91C1C), this.info = const Color(0xFF1D4ED8)});
  final Color bg, surface, line, muted, soft;
  final Color success, warning, danger, info;
  final Color dangerSoft, warningSoft, successSoft, infoSoft;
  final Color ink, onBrand;
  final List<Color> grad, gradAlt;
  final bool dark;
  Color get brand => dark ? kAcc : kPri;
  Color get brandText => dark ? kAcc : grad[0];
  Color get warningText => dark ? warning : const Color(0xFF854D0E);
}

const kLight = Pal(Color(0xFFFAF6F1), Colors.white, Color(0xFFEDE3D8), Color(0xFF6E5F52), Color(0xFFF8E9DE), false,
    ink: Color(0xFF26190F), onBrand: Colors.white,
    grad: [Color(0xFF9C4520), Color(0xFFB4532A), Color(0xFFBC5A2E)],
    gradAlt: [Color(0xFFA84E24), Color(0xFFBC5A2E), Color(0xFFB4532A)],
    dangerSoft: Color(0xFFFEE2E2), warningSoft: Color(0xFFFEF9C3), successSoft: Color(0xFFDCFCE7), infoSoft: Color(0xFFDBEAFE));
const kDark = Pal(Color(0xFF171210), Color(0xFF211A16), Color(0xFF362B24), Color(0xFFA89684), Color(0xFF33241B), true,
    ink: Color(0xFFF0E8E0), onBrand: Color(0xFF241309),
    grad: [Color(0xFF241610), Color(0xFF332015), Color(0xFF452C1C)],
    gradAlt: [Color(0xFF2C1B13), Color(0xFF3E281B), Color(0xFF523522)],
    dangerSoft: Color(0xFF3A2222), warningSoft: Color(0xFF3A3013), successSoft: Color(0xFF1E3325), infoSoft: Color(0xFF1E2A3D),
    success: Color(0xFF8FD9A0), warning: Color(0xFFFACC15), danger: Color(0xFFFCA5A5), info: Color(0xFF93C5FD));

extension PalX on BuildContext {
  Pal get pal => Theme.of(this).brightness == Brightness.dark ? kDark : kLight;
}

class ThemeCtl extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('theme');
    if (v != null) state = ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
  }

  Future<void> set(ThemeMode m) async {
    state = m;
    final p = await SharedPreferences.getInstance();
    await p.setString('theme', m.name);
  }
}

final themeP = NotifierProvider<ThemeCtl, ThemeMode>(ThemeCtl.new);

class ThemeMenu extends ConsumerWidget {
  const ThemeMenu({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(themeP);
    return PopupMenuButton<ThemeMode>(
      tooltip: 'Tema',
      icon: Icon(m == ThemeMode.dark ? Icons.dark_mode_rounded : (m == ThemeMode.light ? Icons.light_mode_rounded : Icons.brightness_6_rounded), color: Colors.white),
      onSelected: (v) => ref.read(themeP.notifier).set(v),
      itemBuilder: (_) => [
        for (final e in {ThemeMode.system: 'Ikuti sistem', ThemeMode.light: 'Terang', ThemeMode.dark: 'Gelap'}.entries)
          CheckedPopupMenuItem(value: e.key, checked: m == e.key, child: Text(e.value)),
      ],
    );
  }
}

SupabaseClient get sb => Supabase.instance.client;

String rp(num n) => NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0).format(n);
String rpc(num n) => NumberFormat.compactCurrency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 1).format(n);
String fmtDate(DateTime d) => DateFormat('EEE, d MMM yyyy', 'id_ID').format(d);
String iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String maskPhone(String s) => s.length < 8 ? s : '${s.substring(0, 4)}••••${s.substring(s.length - 3)}';

DateTime today() {
  final n = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime(n.year, n.month, n.day);
}

int daysTo(DateTime d) => DateTime(d.year, d.month, d.day).difference(today()).inDays;

String errMsg(Object e) => e is PostgrestException ? e.message : (e is AuthException ? e.message : 'Terjadi kesalahan: $e');

({Color bg, Color fg, IconData icon}) statusStyle(String s, [bool dark = false]) {
  final (Color lf, Color lb, Color df, IconData ic) = switch (s) {
    'Menunggu Pembayaran' => (const Color(0xFF854D0E), const Color(0xFFFEF9C3), const Color(0xFFFACC15), Icons.hourglass_top_rounded),
    'Pesanan Dikonfirmasi' => (const Color(0xFF1E40AF), const Color(0xFFDBEAFE), const Color(0xFF93C5FD), Icons.verified_rounded),
    'Masuk Jadwal Produksi' => (const Color(0xFF5B21B6), const Color(0xFFEDE9FE), const Color(0xFFC4B5FD), Icons.soup_kitchen_rounded),
    'Sedang Diantar' => (const Color(0xFF065F46), const Color(0xFFD1FAE5), const Color(0xFF6EE7B7), Icons.delivery_dining_rounded),
    'Selesai' => (const Color(0xFF14532D), const Color(0xFFBBF7D0), const Color(0xFF86EFAC), Icons.check_circle_rounded),
    'Dibatalkan' => (const Color(0xFF991B1B), const Color(0xFFFEE2E2), const Color(0xFFFCA5A5), Icons.cancel_rounded),
    _ => (const Color(0xFF9A3412), const Color(0xFFFFEDD5), const Color(0xFFFDBA74), Icons.report_problem_rounded),
  };
  return dark ? (bg: df.withValues(alpha: .16), fg: df, icon: ic) : (bg: lb, fg: lf, icon: ic);
}

String kategoriLabel(dynamic k) => switch ('$k') {
      'alergi' => 'Alergi / pantangan',
      'ganti_menu' => 'Ganti menu',
      'pedas' => 'Tingkat pedas',
      'kemasan' => 'Kemasan',
      'rasa' => 'Rasa / bahan',
      _ => 'Lainnya',
    };

String sumberLabel(String s) => switch (s) { 'aplikasi' => 'Aplikasi', 'whatsapp' => 'WhatsApp', _ => 'Admin (manual)' };

// ---------- avatar helper ----------
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.size = 44});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [pal.grad[1], pal.grad[2]], begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: Colors.white.withValues(alpha: .5), width: 2),
        boxShadow: [BoxShadow(color: pal.brand.withValues(alpha: .25), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      alignment: Alignment.center,
      child: Text(initial, style: TextStyle(color: Colors.white, fontSize: size * 0.4, fontWeight: FontWeight.w800)),
    );
  }
}

class Order {
  Order({required this.id, required this.kode, required this.nama, required this.wa, required this.alamat,
      required this.status, required this.tgl, required this.jam, required this.porsi, required this.total,
      required this.siap, required this.items, required this.notes, required this.sumber, required this.sim,
      this.kendala, this.bukti, this.menuIds = const [], this.progres = 'belum', this.penerima, this.buktiAntar});
  final String id, kode, nama, wa, alamat, status, jam, sumber;
  final DateTime tgl;
  final int porsi, total;
  final bool siap, sim;
  final List<(String, int)> items;
  final List<String> notes;
  final String? kendala, bukti, penerima, buktiAntar;
  final List<int> menuIds;
  final String progres;

  factory Order.fromMap(Map<String, dynamic> m) {
    final its = <(String, int)>[];
    final ids = <int>[];
    for (final i in (m['order_items'] ?? m['items'] ?? []) as List) {
      if (i['menu_id'] != null) ids.add((i['menu_id'] as num).toInt());
      its.add((((i['menu_nama'] ?? i['menu']) as String), (i['qty'] as num).toInt()));
    }
    final ns = <String>[];
    for (final n in (m['order_notes'] ?? m['catatan'] ?? []) as List) {
      ns.add(n is Map ? n['catatan'] as String : n as String);
    }
    final jam = (m['jam'] ?? '') as String;
    return Order(
      id: m['id'] as String, kode: m['kode'] as String, nama: (m['nama'] ?? '') as String,
      wa: (m['wa'] ?? '') as String, alamat: (m['alamat'] ?? '') as String, status: m['status'] as String,
      tgl: DateTime.parse(m['tgl'] as String), jam: jam.length >= 5 ? jam.substring(0, 5) : '',
      porsi: (m['porsi'] as num).toInt(), total: ((m['total'] ?? 0) as num).toInt(),
      siap: (m['siap'] ?? false) as bool, items: its, notes: ns,
      sumber: (m['sumber'] ?? 'admin') as String, sim: (m['is_simulated'] ?? false) as bool,
      kendala: m['kendala'] as String?, bukti: m['bukti_url'] as String?, menuIds: ids,
      progres: (m['progres'] ?? 'belum') as String, penerima: m['diterima_oleh'] as String?, buktiAntar: m['bukti_antar_url'] as String?,
    );
  }
}

// ---------- data / providers ----------
List<Order> _orders(dynamic r) => (r as List).map((e) => Order.fromMap(Map<String, dynamic>.from(e))).toList();
List<Map<String, dynamic>> _rows(dynamic r) => (r as List).map((e) => Map<String, dynamic>.from(e)).toList();

final profileP = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final profile = await sb.from('profiles').select().eq('id', sb.auth.currentUser!.id).single();
  if (shopSession.active.id == legacyShopId) return profile;
  final role = await sb.rpc('my_role');
  if (role == null) throw StateError('Akun tidak aktif di toko ini.');
  return {...profile, 'role': role};
});
final adminOrdersP = FutureProvider.autoDispose<List<Order>>((ref) async => _orders(await sb
    .from('orders').select('*, order_items(menu_id,menu_nama,qty), order_notes(catatan)').order('tgl').order('jam').order('kode')));
final produksiP = FutureProvider.autoDispose<List<Order>>((ref) async => _orders(await sb.rpc('produksi_orders')));
final kurirP = FutureProvider.autoDispose<List<Order>>((ref) async => _orders(await sb.rpc('kurir_orders')));
final menusP = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) async => _rows(await sb.from('menus').select('id,nama,kode,harga,foto_url').eq('aktif', true).order('id')));
final menusAllP = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) async => _rows(await sb.from('menus').select('id,nama,kode,harga,aktif,foto_url').order('id')));
final waLogP = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) async => _rows(await sb.from('wa_outbox').select().order('id', ascending: false).limit(60)));
final calendarP = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, DateTime>((ref, month) async {
  final first = DateTime(month.year, month.month, 1), last = DateTime(month.year, month.month + 1, 0);
  return _rows(await sb.rpc('operational_calendar', params: {'p_from': iso(first), 'p_to': iso(last)}));
});
final dashP = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, days) async =>
    Map<String, dynamic>.from((await sb.rpc('admin_dashboard', params: {'p_days': days})) as Map));
final orderFilterP = StateProvider<String>((ref) => 'Semua');
final forecastP = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async => _rows(await sb.rpc('ml_forecast', params: {'p_days': 14})));
final loyaltyP = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async => _rows(await sb.rpc('ml_loyalty')));
final notesSumP = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async => _rows(await sb.rpc('ml_notes_summary')));
final modelsP = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async => _rows(await sb.from('ml_models').select().order('name')));
final waShowInP = StateProvider<bool>((ref) => false);
final riskP = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async => _rows(await sb.rpc('ml_cancel_risk')));
final rekapP = FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, tgl) async =>
    Map<String, dynamic>.from((await sb.rpc('produksi_rekap', params: {'p_tgl': tgl})) as Map));
final kurirRiwayatP = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async => _rows(await sb.rpc('kurir_riwayat')));
final waInboxP = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) async => _rows(await sb.from('wa_inbox').select().order('id', ascending: false).limit(60)));
final reorderP = StateProvider<Order?>((ref) => null);
final buyerOrdersP = FutureProvider.autoDispose<List<Order>>((ref) async => _orders(await sb
    .from('orders').select('*, order_items(menu_id,menu_nama,qty), order_notes(catatan)').order('created_at', ascending: false)));
final settingsP = FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final r = _rows(await sb.from(shopSession.active.id == legacyShopId ? 'app_settings' : 'shop_settings').select('key,value'));
  return {for (final e in r) e['key'] as String: e['value'] as String};
});
final rulesP = Provider.autoDispose<Rules>((ref) => Rules.fromMap(ref.watch(settingsP).valueOrNull ?? const {}));

void refreshAll(WidgetRef ref) {
  ref.invalidate(settingsP);
  ref.invalidate(adminOrdersP);
  ref.invalidate(produksiP);
  ref.invalidate(kurirP);
  ref.invalidate(waLogP);
  ref.invalidate(waInboxP);
  ref.invalidate(rekapP);
  ref.invalidate(forecastP);
  ref.invalidate(riskP);
  ref.invalidate(loyaltyP);
  ref.invalidate(notesSumP);
  ref.invalidate(kurirRiwayatP);
  ref.invalidate(calendarP);
  ref.invalidate(dashP);
  ref.invalidate(buyerOrdersP);
  ref.invalidate(menusP);
  ref.invalidate(menusAllP);
}

// ---------- UI helpers ----------
void toast(BuildContext c, String m, {bool err = false}) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(
    content: Row(children: [
      Icon(err ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded, color: Colors.white, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(m, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white))),
    ]),
    behavior: SnackBarBehavior.floating,
    backgroundColor: err ? const Color(0xFFB91C1C) : (c.pal.dark ? const Color(0xFF3A2C22) : const Color(0xFF33261D)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    margin: const EdgeInsets.all(16),
    duration: Duration(seconds: err ? 4 : 2)));

Future<void> copyText(BuildContext c, String v, {String msg = 'Disalin ke clipboard'}) async {
  await Clipboard.setData(ClipboardData(text: v));
  if (c.mounted) toast(c, msg);
}

Future<void> run(BuildContext c, WidgetRef ref, Future<dynamic> Function() fn, {String? ok}) async {
  try {
    await fn();
    refreshAll(ref);
    if (ok != null && c.mounted) toast(c, ok);
  } catch (e) {
    if (c.mounted) toast(c, errMsg(e), err: true);
  }
}

Future<bool> confirmDlg(BuildContext c, String text, {String title = 'Konfirmasi', bool danger = false}) async =>
    await showDialog<bool>(
      context: c,
      builder: (_) => AlertDialog(
        title: Text(title), content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white) : null,
            onPressed: () => Navigator.pop(c, true), child: const Text('Ya, lanjutkan')),
        ],
      ),
    ) ??
    false;

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final s = statusStyle(status, context.pal.dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(s.icon, size: 13, color: s.fg), const SizedBox(width: 5),
        Flexible(child: Text(status, style: TextStyle(color: s.fg, fontWeight: FontWeight.w700, fontSize: 11.5), overflow: TextOverflow.ellipsis, maxLines: 1)),
      ]),
    );
  }
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.e, {super.key, required this.onRetry});
  final Object e;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Center(
      child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: pal.dangerSoft, shape: BoxShape.circle),
          child: Icon(Icons.cloud_off_rounded, size: 32, color: pal.danger),
        ),
        const SizedBox(height: 14),
        const Text('Gagal memuat data', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 6),
        Text(errMsg(e), textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: 13)),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('Coba lagi')),
      ])),
    );
  }
}

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.sub, this.icon = Icons.restaurant_outlined, this.action});
  final String text;
  final String? sub;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(children: [
        Container(
          width: 68, height: 68,
          decoration: BoxDecoration(color: pal.soft, shape: BoxShape.circle),
          child: Icon(icon, size: 30, color: pal.brand),
        ),
        const SizedBox(height: 14),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        if (sub != null) Padding(padding: const EdgeInsets.only(top: 6),
            child: Text(sub!, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.4))),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 16), child: action),
      ]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.sub, this.icon, this.trailing});
  final String title;
  final String? sub;
  final IconData? icon;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (icon != null) ...[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 15, color: pal.brand),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
          if (trailing != null) trailing!,
        ]),
        if (sub != null) Padding(padding: EdgeInsets.only(top: 3, left: icon != null ? 35 : 0),
            child: Text(sub!, style: TextStyle(fontSize: 12.5, color: pal.muted))),
      ]),
    );
  }
}

class NoteBox extends StatelessWidget {
  const NoteBox({super.key, required this.lines, this.title = 'Catatan khusus', this.danger = false});
  final List<String> lines;
  final String title;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final accent = danger ? pal.danger : pal.warning;
    final fg = danger ? pal.danger : (pal.dark ? const Color(0xFFFACC15) : const Color(0xFF854D0E));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: danger ? pal.dangerSoft : pal.warningSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(danger ? Icons.report_gmailerrorred_rounded : Icons.warning_amber_rounded, size: 15, color: fg),
          const SizedBox(width: 6),
          Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg)),
        ]),
        const SizedBox(height: 6),
        Text(lines.join('\n'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, height: 1.45)),
      ]),
    );
  }
}

class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = .97});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return AnimatedScale(
      scale: _down && !reduce ? widget.scale : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: widget.child,
      ),
    );
  }
}

class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.delay = Duration.zero, this.dy = 16});
  final Widget child;
  final Duration delay;
  final double dy;
  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  late final Animation<double> _f = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      _t = Timer(widget.delay, () { if (mounted) _c.forward(); });
    }
  }

  @override
  void dispose() { _t?.cancel(); _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    return AnimatedBuilder(
      animation: _f,
      builder: (_, child) => Opacity(
        opacity: _f.value,
        child: Transform.translate(offset: Offset(0, widget.dy * (1 - _f.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

class AnimatedBar extends StatelessWidget {
  const AnimatedBar({super.key, required this.value, required this.color, this.height = 8, this.background});
  final double value;
  final Color color;
  final double height;
  final Color? background;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: LinearProgressIndicator(value: v, minHeight: height, color: color, backgroundColor: background ?? context.pal.line),
        ),
      );
}

class PickerField extends StatelessWidget {
  const PickerField({super.key, required this.icon, required this.label, required this.onTap, this.value, this.hint});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? value, hint;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: pal.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 11, color: pal.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Row(children: [
            Icon(icon, size: 16, color: value == null ? pal.muted : pal.brand),
            const SizedBox(width: 6),
            Expanded(child: Text(value ?? hint ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, fontWeight: value == null ? FontWeight.w500 : FontWeight.w700, color: value == null ? pal.muted : null))),
            Icon(Icons.expand_more_rounded, size: 18, color: pal.muted),
          ]),
        ]),
      ),
    );
  }
}

class QtyField extends StatelessWidget {
  const QtyField({super.key, required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;

  void _bump(int d) {
    final v = (int.tryParse(controller.text) ?? 0) + d;
    controller.text = '${v < 0 ? 0 : v}';
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget btn(IconData i, VoidCallback on) => SizedBox(
          width: 34, height: 46,
          child: IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: on, icon: Icon(i, size: 17, color: pal.brand)),
        );
    return Container(
      height: 48,
      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: pal.line)),
      child: Row(children: [
        btn(Icons.remove_rounded, () => _bump(-10)),
        Expanded(child: TextField(
          controller: controller, keyboardType: TextInputType.number, textAlign: TextAlign.center,
          onChanged: (_) => onChanged(),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          decoration: const InputDecoration(
            filled: false, isDense: true, contentPadding: EdgeInsets.zero,
            border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
          ),
        )),
        btn(Icons.add_rounded, () => _bump(10)),
      ]),
    );
  }
}

class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 5, this.padding = const EdgeInsets.all(16)});
  final int count;
  final EdgeInsets padding;
  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final base = pal.line.withValues(alpha: pal.dark ? .55 : .7);
    final hi = pal.dark ? pal.line : Colors.white;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final v = _c.value * 1.6 - .3;
        final g = LinearGradient(
          colors: [base, hi, base],
          stops: [(v - .25).clamp(0.0, 1.0), v.clamp(0.0, 1.0), (v + .25).clamp(0.0, 1.0)],
        );
        Widget box(double w, double h, {double r = 8}) => Container(
              width: w, height: h,
              decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(r)),
            );
        return ListView(
          padding: widget.padding,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < widget.count; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    box(44, 44, r: 14),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      box(140, 13), const SizedBox(height: 8), box(90, 11),
                    ])),
                    box(72, 24, r: 99),
                  ]),
                  const SizedBox(height: 14),
                  box(double.infinity, 11),
                  const SizedBox(height: 8),
                  box(180, 11),
                ]),
              ),
          ],
        );
      },
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard(this.o, {super.key, this.actions = const [], this.showName = true, this.showMoney = false,
      this.address = false, this.phone = 'none', this.showSource = false, this.onTap});
  final Order o;
  final List<Widget> actions;
  final bool showName, showMoney, address, showSource;
  final String phone; // none | masked | full
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final st = statusStyle(o.status, pal.dark);
    final d = daysTo(o.tgl);
    final active = !['Selesai', 'Dibatalkan'].contains(o.status);
    final card = Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: pal.surface, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.line),
        boxShadow: [
          BoxShadow(color: (pal.dark ? Colors.black : kPri).withValues(alpha: pal.dark ? .18 : .04), blurRadius: 2, offset: const Offset(0, 1)),
          BoxShadow(color: (pal.dark ? Colors.black : kPri).withValues(alpha: pal.dark ? .22 : .06), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 4, color: st.fg.withValues(alpha: .9)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(o.kode, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      if (o.sim) Container(
                        margin: const EdgeInsets.only(left: 8), padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: pal.line.withValues(alpha: .6), borderRadius: BorderRadius.circular(6)),
                        child: Text('SIMULASI', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: pal.muted)),
                      ),
                    ]),
                    const SizedBox(width: 8),
                    Expanded(child: Align(alignment: Alignment.centerRight, child: StatusChip(o.status))),
                  ]),
                  if (showName) Padding(padding: const EdgeInsets.only(top: 6),
                      child: Text(o.nama, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                  const SizedBox(height: 10),
                  Wrap(spacing: 12, runSpacing: 6, children: [
                    _pill(pal, Icons.event_rounded, '${fmtDate(o.tgl)}${o.jam.isEmpty ? '' : ' · ${o.jam}'} · ${d >= 0 ? 'H-$d' : 'H+${-d}'}',
                        color: !active ? null : (d <= 0 ? pal.danger : (d == 1 ? pal.warning : null))),
                    _pill(pal, Icons.restaurant_rounded, '${o.porsi} porsi'),
                    if (showMoney) _pill(pal, Icons.payments_rounded, rp(o.total)),
                    if (showSource) _pill(pal, Icons.alt_route_rounded, sumberLabel(o.sumber)),
                    if (o.siap) _pill(pal, Icons.check_rounded, 'Siap antar', color: pal.success),
                    if (o.status == 'Masuk Jadwal Produksi' && !o.siap && o.progres != 'belum') _pill(pal, Icons.local_fire_department_rounded, o.progres == 'memasak' ? 'Sedang dimasak' : 'Packing', color: pal.brandText),
                    if (o.bukti != null && o.status == 'Menunggu Pembayaran') _pill(pal, Icons.receipt_rounded, 'Bukti bayar masuk', color: pal.brandText),
                  ]),
                  const SizedBox(height: 10),
                  Text(o.items.map((i) => '${i.$1} ×${i.$2}').join(', '), style: const TextStyle(fontSize: 13.5, height: 1.4)),
                  if (o.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
                      child: NoteBox(lines: o.notes, title: 'Catatan modifikasi menu')),
                  if (o.kendala != null) Padding(padding: const EdgeInsets.only(top: 8),
                      child: _iconRow(Icons.error_outline_rounded, 'Kendala: ${o.kendala}', pal.warning)),
                  if (o.penerima != null) Padding(padding: const EdgeInsets.only(top: 8),
                      child: _iconRow(Icons.check_circle_rounded, 'Diterima oleh ${o.penerima}', pal.success, bold: true)),
                  if (address) Padding(padding: const EdgeInsets.only(top: 8),
                      child: _iconRow(Icons.place_outlined, o.alamat, pal.muted)),
                  if (phone != 'none') Padding(padding: const EdgeInsets.only(top: 4),
                      child: _iconRow(Icons.call_outlined, phone == 'full' ? o.wa : maskPhone(o.wa), pal.muted)),
                  if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12),
                      child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
    return onTap == null ? card : Pressable(onTap: onTap, child: card);
  }

  Widget _iconRow(IconData i, String t, Color c, {bool bold = false}) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(i, size: 15, color: c)),
        const SizedBox(width: 6),
        Expanded(child: Text(t, style: TextStyle(fontSize: 13, color: c, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, height: 1.35))),
      ]);

  Widget _pill(Pal pal, IconData i, String t, {Color? color}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 15, color: color ?? pal.muted), const SizedBox(width: 4),
        Flexible(child: Text(t, style: TextStyle(fontSize: 12.5, color: color ?? pal.muted, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis, maxLines: 1)),
      ]);
}
