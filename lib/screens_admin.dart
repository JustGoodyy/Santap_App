import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'whatsapp_settings.dart';
import 'shop_session.dart' show shopSession;
import 'order_revisions.dart';
import 'wa_order_draft.dart';

// ======================= DETAIL PESANAN =======================
void showOrderDetail(BuildContext context, Order o, {bool buyer = false}) {
  showModalBottomSheet(
    context: context, showDragHandle: true, isScrollControlled: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false, initialChildSize: .8, maxChildSize: .95,
      builder: (ctx, sc) {
        final pal = ctx.pal;
        return FutureBuilder(
          future: sb.from('order_events').select('status,at').eq('order_id', o.id).order('at'),
          builder: (c, s) {
            final ev = s.hasData ? (s.data as List).cast<Map>() : const <Map>[];
            return ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), children: [
              Row(children: [
                Text(o.kode, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                Expanded(child: Align(alignment: Alignment.centerRight, child: StatusChip(o.status))),
              ]),
              const SizedBox(height: 4),
              Text(o.nama, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              kvRow(pal, 'Acara', '${fmtDate(o.tgl)}${o.jam.isEmpty ? '' : ', ${o.jam}'}'),
              kvRow(pal, 'Alamat', o.alamat),
              kvRow(pal, 'WhatsApp', buyer ? o.wa : maskPhone(o.wa)),
              if (!buyer) kvRow(pal, 'Sumber', sumberLabel(o.sumber)),
              kvRow(pal, 'Porsi', '${o.porsi}'),
              kvRow(pal, 'Total', rp(o.total)),
              const SizedBox(height: 8),
              const Text('Menu', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final i in o.items) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${i.$1} ×${i.$2}')),
              if (o.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                NoteBox(lines: o.notes, title: 'Catatan modifikasi menu'),
              ],
              if (buyer && o.status == 'Menunggu Pembayaran') ...[const SizedBox(height: 14), PaymentInfo(total: o.total, tgl: o.tgl)],
              if (o.bukti != null) buktiSection(ctx, 'bukti-bayar', o.bukti!, 'Bukti bayar'),
              if (o.penerima != null) ...[const SizedBox(height: 14), kvRow(pal, 'Diterima oleh', o.penerima!)],
              if (o.buktiAntar != null) buktiSection(ctx, 'bukti-antar', o.buktiAntar!, 'Bukti pengantaran'),
              const SizedBox(height: 18),
              const Text('Riwayat proses', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              if (!s.hasData) const Center(child: CircularProgressIndicator()),
              if (s.hasData && ev.isEmpty) Text('Belum ada riwayat.', style: TextStyle(color: pal.muted)),
              for (var k = 0; k < ev.length; k++) timelineStep(ctx, ev[k], k == ev.length - 1),
            ]);
          },
        );
      },
    ),
  );
}

Widget kvRow(Pal pal, String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 90, child: Text(k, style: TextStyle(color: pal.muted))),
        Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );

Widget timelineStep(BuildContext c, Map e, bool last) {
  final st = statusStyle('${e['status']}', c.pal.dark);
  final t = DateTime.parse('${e['at']}').toLocal();
  return IntrinsicHeight(
    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 26,
        child: Column(children: [
          Container(width: 14, height: 14, margin: const EdgeInsets.only(top: 3), decoration: BoxDecoration(color: st.fg, shape: BoxShape.circle)),
          if (!last) Expanded(child: Container(width: 2, color: c.pal.line)),
        ]),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['status']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(t), style: TextStyle(fontSize: 12, color: c.pal.muted)),
          ]),
        ),
      ),
    ]),
  );
}

// ======================= DAFTAR PESANAN =======================
class AdminOrders extends ConsumerStatefulWidget {
  const AdminOrders({super.key});
  @override
  ConsumerState<AdminOrders> createState() => _AdminOrdersState();
}

class _AdminOrdersState extends ConsumerState<AdminOrders> {
  static const filters = ['Semua', 'Menunggu Pembayaran', 'Pesanan Dikonfirmasi', 'Masuk Jadwal Produksi', 'Sedang Diantar', 'Selesai', 'Dibatalkan'];
  String q = '';
  int shown = 20;

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(orderFilterP);
    final rules = ref.watch(rulesP);
    final pal = context.pal;
    return ref.watch(adminOrdersP).when(
          loading: () => const SkeletonList(count: 6),
          error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(adminOrdersP)),
          data: (all) {
            var list = filter == 'Semua'
                ? all
                : all.where((o) => o.status == filter || (filter == 'Sedang Diantar' && o.status == 'Pengantaran Tertunda')).toList();
            if (q.trim().isNotEmpty) {
              final k = q.trim().toLowerCase();
              list = list.where((o) => o.nama.toLowerCase().contains(k) || o.kode.toLowerCase().contains(k)).toList();
            }
            // aktif dulu (tanggal terdekat), selesai/batal di bawah
            list = [...list]..sort((a, b) {
                final fa = (a.status == 'Selesai' || a.status == 'Dibatalkan') ? 1 : 0;
                final fb = (b.status == 'Selesai' || b.status == 'Dibatalkan') ? 1 : 0;
                if (fa != fb) return fa - fb;
                return fa == 0 ? a.tgl.compareTo(b.tgl) : b.tgl.compareTo(a.tgl);
              });
            int count(String f) => f == 'Semua' ? all.length
                : all.where((o) => o.status == f || (f == 'Sedang Diantar' && o.status == 'Pengantaran Tertunda')).length;
            return RefreshIndicator(
              onRefresh: () async { ref.invalidate(adminOrdersP); await ref.read(adminOrdersP.future); },
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 96), children: [
                TextField(
                  onChanged: (v) => setState(() { q = v; shown = 20; }),
                  decoration: InputDecoration(
                    hintText: 'Cari nama atau kode pesanan', prefixIcon: const Icon(Icons.search_rounded), isDense: true,
                    hintStyle: TextStyle(color: pal.muted),
                    suffixIcon: q.isEmpty ? null : IconButton(tooltip: 'Hapus pencarian', icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => q = '')),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final f in filters)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(f),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: filter == f ? pal.brand.withValues(alpha: .14) : pal.line.withValues(alpha: .6),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text('${count(f)}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: filter == f ? pal.brand : pal.muted)),
                            ),
                          ]),
                          selected: filter == f, selectedColor: pal.soft,
                          onSelected: (_) {
                            ref.read(orderFilterP.notifier).state = f;
                            setState(() => shown = 20);
                          },
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  Empty(q.trim().isNotEmpty ? 'Tidak ada hasil untuk "$q".' : 'Tidak ada pesanan.',
                      sub: q.trim().isNotEmpty ? 'Coba kata kunci lain atau ubah filter status.' : 'Pesanan dengan status ini akan muncul di sini.',
                      icon: Icons.receipt_long_outlined)
                else
                  for (var k = 0; k < list.length && k < shown; k++)
                    FadeSlideIn(delay: Duration(milliseconds: (k > 5 ? 5 : k) * 40),
                        child: OrderCard(list[k], showMoney: true, address: true, phone: 'masked', showSource: true,
                            onTap: () => showOrderDetail(context, list[k]), actions: _actions(list[k], rules))),
                if (list.length > shown) Padding(padding: const EdgeInsets.only(top: 4, bottom: 8),
                    child: Center(child: OutlinedButton.icon(
                      onPressed: () => setState(() => shown += 20),
                      icon: const Icon(Icons.expand_more_rounded),
                      label: Text('Muat lebih banyak (sisa ${list.length - shown})')))),
              ]),
            );
          },
        );
  }

  List<Widget> _actions(Order o, Rules rules) {
    final d = daysTo(o.tgl);
    final a = <Widget>[revisionButton(context,o,'Admin')];
    if (o.status == 'Menunggu Pembayaran') {
      a.add(FilledButton.icon(
          onPressed: () async {
            if (await confirmDlg(context, 'Pembayaran ${o.kode} (${rp(o.total)}) sudah LUNAS?', title: 'Konfirmasi pembayaran') && mounted) {
              await run(context, ref, () => sb.rpc('confirm_payment', params: {'p_id': o.id}), ok: 'Pembayaran dikonfirmasi');
            }
          },
          icon: const Icon(Icons.verified_rounded), label: const Text('Konfirmasi Lunas')));
    }
    if (o.status == 'Pesanan Dikonfirmasi') {
      a.add(OutlinedButton.icon(
          onPressed: () => run(context, ref, () => sb.rpc('start_production', params: {'p_id': o.id}), ok: 'Masuk jadwal produksi'),
          icon: const Icon(Icons.soup_kitchen_rounded), label: const Text('Ke Jadwal Produksi')));
    }
    if (!['Selesai', 'Dibatalkan'].contains(o.status)) {
      if (rules.bolehBatal(o.tgl)) {
        a.add(TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: context.pal.danger),
            onPressed: () async {
              if (await confirmDlg(context, 'Batalkan pesanan ${o.kode}? Pelanggan akan diberi tahu lewat WhatsApp.', title: 'Batalkan pesanan', danger: true) && mounted) {
                await run(context, ref, () => sb.rpc('cancel_order', params: {'p_id': o.id}), ok: 'Pesanan dibatalkan');
              }
            },
            icon: const Icon(Icons.cancel_outlined), label: const Text('Batalkan')));
      } else {
        a.add(Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.lock_rounded, size: 15, color: context.pal.muted), const SizedBox(width: 4),
          Text('Tidak dapat dibatalkan (H-$d)', style: TextStyle(color: context.pal.muted, fontSize: 12.5)),
        ]));
      }
    }
    return a;
  }
}

// ======================= BUAT PESANAN =======================
class _Item {
  _Item(this.menuId, [String amount = '50']) : qty = TextEditingController(text: amount);
  int menuId;
  final TextEditingController qty;
}

class CreateOrderScreen extends ConsumerStatefulWidget {
  const CreateOrderScreen({super.key, this.draft, this.sender = '', this.original = ''});
  final Map<String,dynamic>? draft;
  final String sender, original;
  @override
  ConsumerState<CreateOrderScreen> createState() => _CreateOrderState();
}

class _CreateOrderState extends ConsumerState<CreateOrderScreen> {
  final nama = TextEditingController(), wa = TextEditingController(), alamat = TextEditingController();
  final notes = <TextEditingController>[TextEditingController()];
  List<_Item>? items;
  DateTime? tgl;
  TimeOfDay? jam;
  bool busy = false;
  int? existing;
  List<String> errors = [];

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    if (d == null) return;
    wa.text = widget.sender;
    final date = DateTime.tryParse(d['date'] as String);
    if (date != null && iso(date) == d['date']) tgl = date;
    final time = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(d['time'] as String);
    if (time != null) jam = TimeOfDay(hour:int.parse(time[1]!), minute:int.parse(time[2]!));
    for (final note in (d['notes'] as List).whereType<String>()) {
      if (notes.first.text.isEmpty) { notes.first.text = note; }
      else { notes.add(TextEditingController(text:note)); }
    }
    if (tgl != null) loadCapacity(tgl!);
  }

  String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> pickDate() async {
    final first = ref.read(rulesP).minTanggal();
    final last = first.add(const Duration(days: 365));
    final initial = tgl;
    final d = await showDatePicker(context: context, initialDate: initial == null || initial.isBefore(first) || initial.isAfter(last) ? first : initial, firstDate: first, lastDate: last);
    if (d == null || !mounted) return;
    setState(() { tgl = d; existing = null; });
    await loadCapacity(d);
  }

  Future<void> loadCapacity(DateTime d) async {
    try {
      final r = await sb.rpc('operational_calendar', params: {'p_from': iso(d), 'p_to': iso(d)}) as List;
      if (mounted && tgl == d) setState(() => existing = (r.first['porsi'] as num).toInt());
    } catch (_) {}
  }

  Future<void> pickTime() async {
    final rules = ref.read(rulesP);
    final t = await showTimePicker(context: context, initialTime: jam ?? TimeOfDay(hour: rules.jamMulai, minute: 0), helpText: 'Jam antar (${rules.jamLabel})');
    if (t == null) return;
    if (t.hour < rules.jamMulai || t.hour > rules.jamSelesai || (t.hour == rules.jamSelesai && t.minute > 0)) {
      if (mounted) toast(context, 'Jam antar harus dalam rentang ${rules.jamLabel}.', err: true);
      return;
    }
    setState(() => jam = t);
  }

  Future<void> submit() async {
    final rules = ref.read(rulesP);
    final porsi = items!.fold<int>(0, (s, i) => s + (int.tryParse(i.qty.text) ?? 0));
    final errs = <String>[];
    if (nama.text.trim().isEmpty) errs.add('Nama pelanggan wajib diisi.');
    if (!RegExp(r'^(\+?62|0)8\d{7,12}$').hasMatch(wa.text.replaceAll(RegExp(r'[\s-]'), ''))) errs.add('Nomor WhatsApp tidak valid (contoh: 081234567890).');
    if (alamat.text.trim().isEmpty) errs.add('Alamat pengantaran wajib diisi.');
    if (tgl == null || tgl!.isBefore(rules.minTanggal())) errs.add('Pilih tanggal acara (minimal H-${rules.leadTime}).');
    if (items!.isEmpty || items!.any((i) => (int.tryParse(i.qty.text) ?? 0) <= 0)) errs.add('Pilih menu dan isi jumlah porsinya.');
    if (jam == null) errs.add('Pilih jam pengantaran (${rules.jamLabel}).');
    if (porsi < rules.minPorsi) errs.add('Minimal ${rules.minPorsi} porsi per pesanan (saat ini $porsi porsi).');
    if (errs.isNotEmpty) {
      setState(() => errors = errs);
      return;
    }
    setState(() { busy = true; errors = []; });
    try {
      await sb.rpc('create_order', params: {
        'p_nama': nama.text, 'p_wa': wa.text, 'p_tgl': iso(tgl!),
        'p_jam': '${_hm(jam!)}:00', 'p_alamat': alamat.text,
        'p_items': [for (final i in items!) {'menu_id': i.menuId, 'qty': int.tryParse(i.qty.text) ?? 0}],
        'p_notes': [for (final n in notes) n.text],
      });
      refreshAll(ref);
      if (mounted) { Navigator.pop(context); toast(context, 'Pesanan dibuat, notifikasi WhatsApp masuk antrean'); }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), err: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final menus = ref.watch(menusP);
    return Scaffold(
      appBar: AppBar(title: const Text('Pesanan Baru', style: TextStyle(fontWeight: FontWeight.w800)), backgroundColor: pal.bg),
      body: menus.when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(menusP)),
        data: (ms) {
          if (ms.isEmpty) return const Empty('Belum ada menu aktif di toko ini.');
          items ??= widget.draft == null ? [_Item(ms.first['id'] as int)] : [
            for (final i in widget.draft!['items'] as List)
              if (ms.any((m) => m['id'] == i['menu_id'])) _Item(i['menu_id'] as int, i['qty'].toString()),
          ];
          final rules = ref.watch(rulesP);
          final price = {for (final m in ms) m['id'] as int: (m['harga'] as num).toInt()};
          final porsi = items!.fold<int>(0, (s, i) => s + (int.tryParse(i.qty.text) ?? 0));
          final total = items!.fold<int>(0, (s, i) => s + (int.tryParse(i.qty.text) ?? 0) * (price[i.menuId] ?? 0));
          final used = (existing ?? 0) + porsi;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            if (widget.draft != null) ...[
              const SectionTitle('Periksa draf Gemini', icon:Icons.fact_check_outlined),
              if (widget.original.isNotEmpty) SelectableText(widget.original),
              for (final q in widget.draft!['questions'] as List) Text('• $q'),
              const Text('Periksa menu dan porsi, lalu lengkapi data penerima sebelum menyimpan.'),
            ],
            const SectionTitle('Pelanggan', icon: Icons.person_outline),
            TextField(controller: nama, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nama penerima di lokasi acara')),
            const SizedBox(height: 10),
            TextField(controller: wa, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Nomor WhatsApp aktif', hintText: '08xxxxxxxxxx')),
            const SizedBox(height: 10),
            TextField(controller: alamat, maxLines: 2, decoration: const InputDecoration(labelText: 'Alamat pengantaran', hintText: 'Alamat lengkap, termasuk gedung atau ruangan bila ada')),
            const SectionTitle('Acara', icon: Icons.event_rounded),
            Row(children: [
              Expanded(child: PickerField(icon: Icons.event_rounded, label: 'Tanggal acara', value: tgl == null ? null : fmtDate(tgl!), hint: 'Min. H-${rules.leadTime}', onTap: pickDate)),
              const SizedBox(width: 10),
              Expanded(child: PickerField(icon: Icons.schedule_rounded, label: 'Jam antar', value: jam == null ? null : _hm(jam!), hint: rules.jamLabel, onTap: pickTime)),
            ]),
            if (tgl != null && existing != null) ...[
              const SizedBox(height: 10),
              AnimatedBar(value: (used / rules.kapasitas).clamp(0, 1).toDouble(), color: used > rules.kapasitas ? pal.danger : pal.brand),
              const SizedBox(height: 6),
              Text('Kapasitas ${fmtDate(tgl!)}: $existing + $porsi / ${rules.kapasitas} porsi',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: used > rules.kapasitas ? pal.danger : pal.muted)),
            ],
            SectionTitle('Menu & porsi', sub: 'Minimal ${rules.minPorsi} porsi per pesanan', icon: Icons.restaurant_menu_rounded),
            for (var k = 0; k < items!.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: items![k].menuId, isExpanded: true,
                      items: [for (final m in ms) DropdownMenuItem(value: m['id'] as int, child: Text('${m['nama']} · ${rp(m['harga'] as num)}', overflow: TextOverflow.ellipsis))],
                      onChanged: (v) => setState(() => items![k].menuId = v!),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(width: 128, child: QtyField(controller: items![k].qty, onChanged: () => setState(() {}))),
                  if (items!.length > 1) IconButton(tooltip: 'Hapus menu', onPressed: () => setState(() => items!.removeAt(k)), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
            if (porsi > 0 && porsi < rules.minPorsi) Padding(padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, size: 14, color: pal.warning), const SizedBox(width: 6),
                  Expanded(child: Text('Kurang ${rules.minPorsi - porsi} porsi lagi untuk memenuhi minimum.', style: TextStyle(fontSize: 12.5, color: pal.warning, fontWeight: FontWeight.w600))),
                ])),
            Align(alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => setState(() => items!.add(_Item(ms.first['id'] as int))), icon: const Icon(Icons.add_rounded), label: const Text('Tambah menu'))),
            const SectionTitle('Catatan modifikasi menu', sub: 'Opsional — alergi, pantangan, atau permintaan lain', icon: Icons.note_alt_outlined),
            for (var k = 0; k < notes.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: TextField(controller: notes[k], decoration: const InputDecoration(hintText: 'mis. Ayam diganti Cumi, Tanpa MSG'))),
                  if (notes.length > 1) IconButton(tooltip: 'Hapus catatan', onPressed: () => setState(() => notes.removeAt(k)), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
            Align(alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => setState(() => notes.add(TextEditingController())), icon: const Icon(Icons.add_rounded), label: const Text('Tambah catatan'))),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(16)),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$porsi porsi', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Total pembayaran', style: TextStyle(fontSize: 11, color: pal.muted)),
                ]),
                Text(rp(total), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: pal.brandText)),
              ]),
            ),
            if (errors.isNotEmpty) Container(
              margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: pal.dangerSoft, borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: pal.danger.withValues(alpha: .35))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.error_outline_rounded, size: 16, color: pal.danger), const SizedBox(width: 6),
                  Text('Periksa lagi isian berikut', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: pal.danger)),
                ]),
                const SizedBox(height: 6),
                for (final e in errors) Padding(padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• $e', style: TextStyle(fontSize: 12.5, color: pal.danger, height: 1.35))),
              ]),
            ),
            const SizedBox(height: 14),
            SizedBox(height: 50, child: FilledButton(
              onPressed: busy ? null : submit,
              child: busy
                  ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: pal.onBrand))
                  : const Text('Simpan Pesanan', style: TextStyle(fontSize: 15)),
            )),
          ]);
        },
      ),
    );
  }
}

// ======================= KALENDER KAPASITAS =======================
class CapacityCalendar extends ConsumerStatefulWidget {
  const CapacityCalendar({super.key});
  @override
  ConsumerState<CapacityCalendar> createState() => _CapState();
}

class _CapState extends ConsumerState<CapacityCalendar> {
  DateTime month = DateTime(today().year, today().month);

  Color _col(Pal pal, double r) => r >= .9 ? pal.danger : (r >= .5 ? pal.warning : pal.success);

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final rules = ref.watch(rulesP);
    final data = ref.watch(calendarP(month));
    final minDay = rules.minTanggal();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton.filledTonal(onPressed: () => setState(() => month = DateTime(month.year, month.month - 1)), icon: const Icon(Icons.chevron_left_rounded)),
        Text(DateFormat('MMMM yyyy', 'id_ID').format(month), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        IconButton.filledTonal(onPressed: () => setState(() => month = DateTime(month.year, month.month + 1)), icon: const Icon(Icons.chevron_right_rounded)),
      ]),
      const SizedBox(height: 10),
      Row(children: [for (final h in ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']) Expanded(child: Center(child: Text(h, style: TextStyle(color: pal.muted, fontSize: 12, fontWeight: FontWeight.w700))))]),
      const SizedBox(height: 6),
      data.when(
        loading: () => const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(calendarP(month))),
        data: (rows) {
          final offset = DateTime(month.year, month.month, 1).weekday - 1;
          return GridView.count(
            crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: .74,
            mainAxisSpacing: 4, crossAxisSpacing: 4,
            children: [
              for (var i = 0; i < offset; i++) const SizedBox(),
              for (final r in rows) _cell(pal, r, minDay, rules),
            ],
          );
        },
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 14, runSpacing: 6, children: [
        _legend(pal, pal.success, '< 50%'), _legend(pal, pal.warning, '50–89%'), _legend(pal, pal.danger, '≥ 90%'),
        Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock_outline_rounded, size: 14, color: pal.muted), const SizedBox(width: 4), Text('Belum bisa dipesan (< H-${rules.leadTime})', style: TextStyle(fontSize: 12, color: pal.muted))]),
      ]),
    ]);
  }

  Widget _legend(Pal pal, Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)), const SizedBox(width: 5),
        Text(t, style: TextStyle(fontSize: 12, color: pal.muted)),
      ]);

  Widget _cell(Pal pal, Map<String, dynamic> r, DateTime minDay, Rules rules) {
    final d = DateTime.parse(r['tgl'] as String);
    final p = (r['porsi'] as num).toInt();
    final ratio = p / rules.kapasitas;
    final locked = d.isBefore(minDay);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _detail(d, p, rules),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: d == today() ? pal.brand : pal.line, width: d == today() ? 1.8 : 1)),
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('${d.day}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: locked ? pal.muted : null)),
          if (p > 0) Text('$p', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: locked ? pal.muted : _col(pal, ratio))) else const SizedBox(height: 13),
          ClipRRect(borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: ratio.clamp(0, 1).toDouble(), minHeight: 5,
                  color: locked ? pal.muted.withValues(alpha: .35) : _col(pal, ratio), backgroundColor: pal.line)),
        ]),
      ),
    );
  }

  void _detail(DateTime d, int p, Rules rules) => showModalBottomSheet(
        context: context, showDragHandle: true, isScrollControlled: true,
        builder: (_) => FutureBuilder(
          future: sb.from('orders').select('kode,nama,porsi,status').eq('tgl', iso(d)).neq('status', 'Dibatalkan').or('is_simulated.is.null,is_simulated.eq.false').order('kode'),
          builder: (c, s) {
            final list = s.hasData ? (s.data as List) : const [];
            return SingleChildScrollView(
              child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fmtDate(d), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                Text('$p / ${rules.kapasitas} porsi terpakai · sisa ${rules.kapasitas - p}', style: TextStyle(color: c.pal.muted)),
                const SizedBox(height: 12),
                if (!s.hasData) const Center(child: CircularProgressIndicator()),
                if (s.hasData && list.isEmpty) const Text('Belum ada pesanan di tanggal ini.'),
                for (final o in list)
                  ListTile(contentPadding: EdgeInsets.zero, title: Text('${o['kode']} · ${o['nama']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${o['porsi']} porsi'), trailing: StatusChip(o['status'] as String)),
              ]),
            ));
          },
        ),
      );
}

// ======================= KELOLA MENU =======================
class MenuAdmin extends ConsumerStatefulWidget {
  const MenuAdmin({super.key});
  @override
  ConsumerState<MenuAdmin> createState() => _MenuAdminState();
}

class _MenuAdminState extends ConsumerState<MenuAdmin> {
  int? busyId;

  Future<void> _form({Map<String, dynamic>? m}) async {
    final nama = TextEditingController(text: m?['nama'] as String?);
    final kode = TextEditingController(text: m?['kode'] as String?);
    final harga = TextEditingController(text: m == null ? '' : '${m['harga']}');
    final adaFoto = m != null && (m['foto_url'] as String? ?? '').isNotEmpty;
    final go = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(m == null ? 'Tambah Menu' : 'Ubah Menu'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nama, decoration: const InputDecoration(labelText: 'Nama menu')),
          const SizedBox(height: 10),
          TextField(controller: kode, enabled: m == null, textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Kode WhatsApp', hintText: 'mis. AYAM (huruf/angka, 2-12)')),
          const SizedBox(height: 10),
          TextField(controller: harga, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Harga per porsi (Rp)')),
          if (adaFoto) Padding(padding: const EdgeInsets.only(top: 12),
              child: Align(alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: context.pal.danger),
                    onPressed: () => Navigator.pop(context, 'hapus'),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18), label: const Text('Hapus foto menu')))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(context, 'simpan'), child: const Text('Simpan')),
        ],
      ),
    );
    if (!mounted) return;
    if (go == 'hapus') {
      await run(context, ref, () async {
        await sb.from('menus').update({'foto_url': null}).eq('id', m!['id']);
        try { await sb.storage.from('menu-photos').remove(['${m['id']}.jpg']); } catch (_) {}
      }, ok: 'Foto menu dihapus');
      return;
    }
    if (go != 'simpan') return;
    final h = int.tryParse(harga.text.trim()) ?? 0;
    if (nama.text.trim().isEmpty || h <= 0) { toast(context, 'Nama dan harga wajib diisi.', err: true); return; }
    if (m == null) {
      await run(context, ref, () => sb.from('menus').insert({'nama': nama.text.trim(), 'kode': kode.text.trim().toUpperCase(), 'harga': h}), ok: 'Menu ditambahkan');
    } else {
      await run(context, ref, () => sb.from('menus').update({'nama': nama.text.trim(), 'harga': h}).eq('id', m['id']), ok: 'Menu diperbarui');
    }
  }

  Future<void> _gantiFoto(int id) async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context, showDragHandle: true,
      builder: (_) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Foto menu', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Foto tampil di katalog pelanggan', style: TextStyle(fontSize: 12.5, color: context.pal.muted)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.pop(context, ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Kamera'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.pop(context, ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Galeri'))),
          ]),
        ]),
      )),
    );
    if (src == null) return;
    try {
      final x = await ImagePicker().pickImage(source: src, imageQuality: 75, maxWidth: 1200);
      if (x == null) return;
      setState(() => busyId = id);
      final bytes = await x.readAsBytes();
      final path = '$id.jpg';
      await sb.storage.from('menu-photos').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      final url = '${sb.storage.from('menu-photos').getPublicUrl(path)}?t=${DateTime.now().millisecondsSinceEpoch}';
      await sb.from('menus').update({'foto_url': url}).eq('id', id);
      ref.invalidate(menusAllP);
      ref.invalidate(menusP);
      if (mounted) toast(context, 'Foto menu diperbarui');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), err: true);
    } finally {
      if (mounted) setState(() => busyId = null);
    }
  }

  Widget _tile(Pal pal) => Container(
        width: 48, height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [pal.grad[1], pal.grad[2]], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.restaurant_rounded, color: Colors.white, size: 22),
      );

  Widget _thumb(Map<String, dynamic> m, Pal pal) {
    final id = m['id'] as int;
    final url = m['foto_url'] as String?;
    final busy = busyId == id;
    return Tooltip(
      message: 'Ganti foto menu',
      child: GestureDetector(
        onTap: busy ? null : () => _gantiFoto(id),
        child: SizedBox(
          width: 48, height: 48,
          child: Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: url != null && url.isNotEmpty
                  ? Image.network(url, width: 48, height: 48, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _tile(pal),
                      loadingBuilder: (_, child, prog) => prog == null ? child : Container(width: 48, height: 48, color: pal.soft))
                  : _tile(pal),
            ),
            Positioned(right: 0, bottom: 0, child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(6), border: Border.all(color: pal.line)),
              child: busy
                  ? SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.5, color: pal.brand))
                  : Icon(Icons.photo_camera_rounded, size: 10, color: pal.muted),
            )),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ref.watch(menusAllP).when(
          loading: () => const SkeletonList(count: 5),
          error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(menusAllP)),
          data: (ms) => ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('${ms.length} menu', style: TextStyle(color: pal.muted, fontWeight: FontWeight.w600)),
              FilledButton.icon(onPressed: () => _form(), icon: const Icon(Icons.add_rounded), label: const Text('Tambah Menu')),
            ]),
            const SizedBox(height: 12),
            if (ms.isEmpty)
              Empty('Belum ada menu.', sub: 'Tambahkan menu pertama agar bisa dipesan pelanggan.', icon: Icons.restaurant_menu_rounded,
                  action: FilledButton.icon(onPressed: () => _form(), icon: const Icon(Icons.add_rounded), label: const Text('Tambah Menu')))
            else
              for (var k = 0; k < ms.length; k++)
                FadeSlideIn(delay: Duration(milliseconds: (k > 6 ? 6 : k) * 40),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
                      child: Row(children: [
                        _thumb(ms[k], pal),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${ms[k]['nama']}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: ms[k]['aktif'] == true ? null : pal.muted)),
                            const SizedBox(height: 4),
                            Row(children: [
                              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(6)),
                                  child: Text('${ms[k]['kode']}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: pal.brandText))),
                              const SizedBox(width: 8),
                              Text(rp(ms[k]['harga'] as num), style: TextStyle(color: pal.muted, fontSize: 13)),
                            ]),
                          ]),
                        ),
                        IconButton(tooltip: 'Ubah', icon: const Icon(Icons.edit_outlined), onPressed: () => _form(m: ms[k])),
                        Switch(
                          value: ms[k]['aktif'] == true,
                          activeThumbColor: pal.brand,
                          onChanged: (v) => run(context, ref, () => sb.from('menus').update({'aktif': v}).eq('id', ms[k]['id'])),
                        ),
                      ]),
                    )),
            const SizedBox(height: 6),
            Text('Ketuk foto untuk mengganti. Kode dipakai pelanggan saat memesan lewat WhatsApp.', style: TextStyle(fontSize: 12, color: pal.muted)),
          ]),
        );
  }
}

// ======================= LOG WHATSAPP =======================
class WaLog extends ConsumerWidget {
  const WaLog({super.key});

  Future<void> draft(BuildContext context, [Map<String,dynamic>? message]) async {
    final original = message?['message'] as String? ?? '';
    final result = await Navigator.push<Map<String,dynamic>>(context,
      MaterialPageRoute(builder: (_) => WaDraftScreen(original:original)));
    if (result == null || !context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => CreateOrderScreen(
      draft:result, original:original.isEmpty ? result['source'] as String : original, sender:message?['sender'] as String? ?? '')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbound = ref.watch(waShowInP);
    final pal = context.pal;
    final head = Column(children: [
      whatsAppSettingsLink(context),
      if (inbound) TextButton.icon(onPressed: () => draft(context), icon:const Icon(Icons.content_paste),
        label:const Text('Buat draf dari salinan chat')),
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('Keluar'), icon: Icon(Icons.north_east_rounded, size: 16)),
          ButtonSegment(value: true, label: Text('Pesan masuk'), icon: Icon(Icons.south_west_rounded, size: 16)),
        ],
        selected: {inbound},
        onSelectionChanged: (v) => ref.read(waShowInP.notifier).state = v.first,
      ),
      const SizedBox(height: 10),
    ]);
    if (inbound) {
      return ref.watch(waInboxP).when(
            loading: () => const SkeletonList(count: 5),
            error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(waInboxP)),
            data: (rows) => RefreshIndicator(
              onRefresh: () async { ref.invalidate(waInboxP); await ref.read(waInboxP.future); },
              child: ListView(padding: const EdgeInsets.all(16), children: [
                head,
                if (rows.isEmpty) const Empty('Belum ada pesan masuk.'),
                for (final m in rows) _in(context, m),
              ]),
            ),
          );
    }
    return ref.watch(waLogP).when(
          loading: () => const SkeletonList(count: 5),
          error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(waLogP)),
          data: (rows) => RefreshIndicator(
            onRefresh: () async { ref.invalidate(waLogP); await ref.read(waLogP.future); },
            child: ListView(padding: const EdgeInsets.all(16), children: [
              head,
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${rows.length} pesan terakhir', style: TextStyle(color: pal.muted, fontWeight: FontWeight.w600)),
                OutlinedButton.icon(
                  onPressed: () => run(context, ref, () async {
                    final result=await sb.functions.invoke('send-wa',body:{'shop':shopSession.active.id});
                    if ((result.data?['failed'] ?? 0)>0) throw StateError('Ada pesan yang gagal dikirim. Periksa log WhatsApp toko.');
                  }, ok: 'Antrean toko diproses'),
                  icon: const Icon(Icons.send_rounded, size: 18), label: const Text('Kirim ulang antrean')),
              ]),
              const SizedBox(height: 10),
              if (rows.isEmpty) const Empty('Belum ada pesan.'),
              for (final m in rows) _msg(context, m),
            ]),
          ),
        );
  }

  Widget _in(BuildContext context, Map<String, dynamic> m) {
    final pal = context.pal;
    final t = DateTime.parse(m['created_at'] as String).toLocal();
    final res = (m['result'] ?? '') as String;
    final good = res.startsWith('dipesan');
    final bad = res.startsWith('ditolak') || res.startsWith('error');
    final c = good ? pal.success : (bad ? pal.danger : pal.muted);
    final cbg = good ? pal.successSoft : (bad ? pal.dangerSoft : pal.line.withValues(alpha: .4));
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('${DateFormat('d MMM HH:mm', 'id_ID').format(t)} ← ${maskPhone('${m['sender']}')}', style: TextStyle(color: pal.muted, fontSize: 12.5)),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3), decoration: BoxDecoration(color: cbg, borderRadius: BorderRadius.circular(99)),
              child: Text(res.isEmpty ? '${m['intent']}' : res, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12))),
        ]),
        const SizedBox(height: 6),
        Text('${m['message']}', maxLines: 8, overflow: TextOverflow.ellipsis),
        if (m['intent'] == 'obrolan' || (m['intent'] == 'PESAN' && bad))
          TextButton(onPressed: () => draft(context,m), child:const Text('Buat draf dari chat')),
      ]),
    );
  }

  Widget _msg(BuildContext context, Map<String, dynamic> m) {
    final pal = context.pal;
    final st = m['status'] as String;
    final (bg, c, label) = switch (st) {
      'sent' => (pal.successSoft, pal.success, 'Terkirim'),
      'failed' => (pal.dangerSoft, pal.danger, 'Gagal'),
      'sending' => (pal.infoSoft, pal.info, 'Mengirim'),
      _ => (pal.warningSoft, pal.warning, 'Antre'),
    };
    final t = DateTime.parse(m['created_at'] as String).toLocal();
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('${DateFormat('d MMM HH:mm', 'id_ID').format(t)} → ${maskPhone(m['to_number'] as String)}', style: TextStyle(color: pal.muted, fontSize: 12.5)),
          Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
              child: Text(label, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12))),
        ]),
        const SizedBox(height: 6),
        Text(m['body'] as String),
        if (m['error'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${m['error']}', style: TextStyle(color: pal.danger, fontSize: 12))),
      ]),
    );
  }
}

Widget buktiSection(BuildContext ctx, String bucket, String path, String title) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      const SizedBox(height: 8),
      FutureBuilder<String>(
        future: sb.storage.from(bucket).createSignedUrl(path, 300),
        builder: (c, s) {
          if (s.hasError) return Text('Gagal memuat gambar.', style: TextStyle(color: c.pal.muted));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(s.data!, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Text('Gambar tidak dapat ditampilkan.')),
          );
        },
      ),
    ]);

class PaymentInfo extends ConsumerWidget {
  const PaymentInfo({super.key, required this.total, this.tgl});
  final int total;
  final DateTime? tgl;
  @override
  Widget build(BuildContext c, WidgetRef ref) => ref.watch(settingsP).when(
        loading: () => const LinearProgressIndicator(),
        error: (_, __) => OutlinedButton.icon(
          onPressed: () => ref.invalidate(settingsP),
          icon: const Icon(Icons.refresh), label: const Text('Muat ulang instruksi bayar')),
        data: (m) {
          if ((m['bank_rekening'] ?? '').isEmpty) {
            return OutlinedButton(onPressed: () => ref.invalidate(settingsP), child: const Text('Rekening belum tersedia. Muat ulang'));
          }
          final rek = m['bank_rekening']!;
          final batas = int.tryParse(m['batas_bayar_hari'] ?? '') ?? 5;
          final deadline = tgl == null ? null : fmtDate(DateTime(tgl!.year, tgl!.month, tgl!.day).subtract(Duration(days: batas)));
          return Container(
            width: double.infinity, padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.pal.soft, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Transfer lunas ${rp(total)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              if (deadline != null) Padding(padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Icon(Icons.schedule_rounded, size: 14, color: c.pal.warning), const SizedBox(width: 5),
                    Expanded(child: Text('Batas pembayaran: $deadline (H-$batas)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.pal.warningText))),
                  ])),
              const SizedBox(height: 6),
              Text('${m['bank_nama']} $rek', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text('a.n. ${m['bank_atas_nama']}', style: TextStyle(fontSize: 13, color: c.pal.muted)),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: () => copyText(c, rek, msg: 'Nomor rekening disalin'),
                icon: const Icon(Icons.copy_rounded, size: 16), label: const Text('Salin nomor rekening'),
              )),
              const SizedBox(height: 8),
              Text('Unggah bukti bayar lewat tombol di daftar Riwayat.', style: TextStyle(fontSize: 12, color: c.pal.muted)),
            ]),
          );
        },
      );
}
