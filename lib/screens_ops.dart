import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core.dart';
import 'rekap_export.dart';
import 'order_revisions.dart';

Widget _seg(int v, ValueChanged<int> on, List<(String, IconData)> items) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SegmentedButton<int>(
        segments: [for (var i = 0; i < items.length; i++) ButtonSegment(value: i, label: Text(items[i].$1), icon: Icon(items[i].$2, size: 16))],
        selected: {v},
        onSelectionChanged: (s) => on(s.first),
      ),
    );

// ======================= DAPUR =======================
class ProduksiScreen extends ConsumerStatefulWidget {
  const ProduksiScreen({super.key});
  @override
  ConsumerState<ProduksiScreen> createState() => _ProduksiState();
}

class _ProduksiState extends ConsumerState<ProduksiScreen> {
  int tab = 0;
  String filter = 'Semua';

  List<Widget> _acts(Order o) {
    if (o.status == 'Pesanan Dikonfirmasi') {
      return [
        FilledButton.icon(
            onPressed: () => run(context, ref, () => sb.rpc('start_production', params: {'p_id': o.id}), ok: 'Masuk jadwal produksi'),
            icon: const Icon(Icons.playlist_add_check_rounded), label: const Text('Mulai Produksi')),
      ];
    }
    final (String? key, String label, IconData icon) = switch (o.progres) {
      'belum' => ('memasak', 'Mulai Masak', Icons.local_fire_department_rounded),
      'memasak' => ('packing', 'Mulai Packing', Icons.inventory_2_outlined),
      _ => (null, 'Siap Antar', Icons.check_circle_rounded),
    };
    return [
      FilledButton.icon(
        onPressed: () => key != null
            ? run(context, ref, () => sb.rpc('set_progress', params: {'p_id': o.id, 'p_progres': key}), ok: label)
            : run(context, ref, () => sb.rpc('mark_ready', params: {'p_id': o.id}), ok: 'Ditandai siap antar'),
        icon: Icon(icon), label: Text(label),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        _seg(tab, (v) => setState(() => tab = v), const [('Antrean', Icons.soup_kitchen_rounded), ('Rekap harian', Icons.summarize_rounded)]),
        Expanded(child: tab == 0 ? _antrean() : const RekapView()),
      ]);

  Widget _antrean() => ref.watch(produksiP).when(
        loading: () => const SkeletonList(count: 5),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(produksiP)),
        data: (all) {
          final pal = context.pal;
          final list = all.where((o) {
            final d = daysTo(o.tgl);
            return switch (filter) { 'Hari ini' => d <= 0, 'Besok' => d == 1, '7 hari' => d <= 7, _ => true };
          }).toList();
          final porsi = list.fold<int>(0, (s, o) => s + o.porsi);
          return RefreshIndicator(
            onRefresh: () async { ref.invalidate(produksiP); await ref.read(produksiP.future); },
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final f in ['Semua', 'Hari ini', 'Besok', '7 hari'])
                    Padding(padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(label: Text(f), selected: filter == f, selectedColor: pal.soft, onSelected: (_) => setState(() => filter = f))),
                ]),
              ),
              const SizedBox(height: 10),
              Text('${list.length} pesanan · $porsi porsi (urut tanggal dan jam acara)', style: TextStyle(color: pal.muted, fontWeight: FontWeight.w600, fontSize: 13)),
              const SizedBox(height: 10),
              if (list.isEmpty)
                const Empty('Tidak ada pesanan untuk diproduksi.', sub: 'Antrean akan terisi setelah pesanan dikonfirmasi dan masuk jadwal.', icon: Icons.soup_kitchen_outlined)
              else
                for (var k = 0; k < list.length; k++)
                  FadeSlideIn(delay: Duration(milliseconds: (k > 5 ? 5 : k) * 40), child: OrderCard(list[k], showName: false,
                    actions: [revisionButton(context,list[k],'Produksi',unread:ref.watch(unreadRevisionsP).valueOrNull?.contains(list[k].id)??false), ..._acts(list[k])])),
            ]),
          );
        },
      );
}

class RekapView extends ConsumerStatefulWidget {
  const RekapView({super.key});
  @override
  ConsumerState<RekapView> createState() => _RekapState();
}

class _RekapState extends ConsumerState<RekapView> {
  DateTime day = today();

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final t0 = today();
    final presets = [('Hari ini', t0), ('Besok', t0.add(const Duration(days: 1))), ('Lusa', t0.add(const Duration(days: 2)))];
    return ref.watch(rekapP(iso(day))).when(
          loading: () => const SkeletonList(count: 4),
          error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(rekapP(iso(day)))),
          data: (d) {
            final menu = (d['menu'] as List).cast<Map>();
            final cat = (d['catatan'] as List).cast<Map>();
            final mx = menu.fold<double>(1, (m, e) => (e['porsi'] as num) > m ? (e['porsi'] as num).toDouble() : m);
            return RefreshIndicator(
              onRefresh: () async { ref.invalidate(rekapP(iso(day))); await ref.read(rekapP(iso(day)).future); },
              child: ListView(padding: const EdgeInsets.all(16), children: [
                SizedBox(
                  height: 38,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final p in presets)
                      Padding(padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(label: Text(p.$1), selected: _same(day, p.$2), selectedColor: pal.soft, onSelected: (_) => setState(() => day = p.$2))),
                    ActionChip(
                      avatar: const Icon(Icons.event_rounded, size: 16), label: const Text('Pilih tanggal'),
                      onPressed: () async {
                        final x = await showDatePicker(context: context, initialDate: day, firstDate: t0.subtract(const Duration(days: 30)), lastDate: t0.add(const Duration(days: 120)));
                        if (x != null) setState(() => day = x);
                      },
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                Text(fmtDate(day), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _kpi(pal, 'Total porsi', '${d['porsi']}', Icons.restaurant_rounded)),
                  const SizedBox(width: 10),
                  Expanded(child: _kpi(pal, 'Pesanan', '${d['pesanan']}', Icons.receipt_long_rounded)),
                ]),
                if ((d['belum_lunas'] as num) > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Icon(Icons.info_outline_rounded, size: 14, color: pal.warning), const SizedBox(width: 6),
                      Expanded(child: Text('${d['belum_lunas']} pesanan belum lunas tidak dihitung.', style: TextStyle(color: pal.warning, fontWeight: FontWeight.w600, fontSize: 12.5))),
                    ]),
                  ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () => exportRekapPdf(context, day, d),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: const Text('Ekspor PDF'))),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () => exportRekapCsv(context, day, d),
                    icon: const Icon(Icons.table_view_outlined, size: 18), label: const Text('Ekspor CSV'))),
                ]),
                const SectionTitle('Yang harus dimasak', icon: Icons.soup_kitchen_rounded),
                _box(pal, menu.isEmpty
                    ? Text('Belum ada pesanan terkonfirmasi.', style: TextStyle(color: pal.muted))
                    : Column(children: [
                        for (final m in menu)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Flexible(child: Text('${m['menu']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5), overflow: TextOverflow.ellipsis)),
                                Text('${m['porsi']} porsi', style: TextStyle(fontWeight: FontWeight.w800, color: pal.brandText)),
                              ]),
                              const SizedBox(height: 5),
                              AnimatedBar(value: (m['porsi'] as num) / mx, color: pal.brand),
                            ]),
                          ),
                      ])),
                const SectionTitle('Catatan khusus', icon: Icons.note_alt_outlined),
                if (cat.isEmpty) _box(pal, Text('Tidak ada catatan.', style: TextStyle(color: pal.muted))),
                for (final c in cat)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _danger(c) ? pal.dangerSoft : pal.warningSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border(left: BorderSide(color: _danger(c) ? pal.danger : pal.warning, width: 3)),
                    ),
                    child: Row(children: [
                      Icon(_danger(c) ? Icons.report_gmailerrorred_rounded : Icons.warning_amber_rounded,
                          size: 18, color: _danger(c) ? pal.danger : pal.warning),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${_danger(c) ? 'ALERGI: ' : ''}${c['catatan']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        const SizedBox(height: 2),
                        Text('${kategoriLabel(c['kategori'])} · ${c['kode']}', style: TextStyle(fontSize: 12, color: pal.muted)),
                      ])),
                      Text('×${c['jumlah']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
              ]),
            );
          },
        );
  }

  bool _danger(Map c) => c['kategori'] == 'alergi' || RegExp(r'alergi|kacang|seafood|udang|gluten').hasMatch('${c['catatan']}');

  Widget _box(Pal pal, Widget child) => Container(
        width: double.infinity, padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
        child: child,
      );

  Widget _kpi(Pal pal, String l, String v, IconData i) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
        child: Row(children: [
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(10)),
              child: Icon(i, size: 18, color: pal.brand)),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
            Text(l, style: TextStyle(fontSize: 12, color: pal.muted)),
          ]),
        ]),
      );
}

// ======================= KURIR =======================
Future<void> _open(Uri u) async => launchUrl(u, mode: LaunchMode.externalApplication);

void _showFoto(BuildContext context, String path) => showDialog(
      context: context,
      builder: (_) => Dialog(
        child: FutureBuilder<String>(
          future: sb.storage.from('bukti-antar').createSignedUrl(path, 300),
          builder: (c, s) {
            if (s.hasError) return const Padding(padding: EdgeInsets.all(24), child: Text('Gagal memuat foto.'));
            if (!s.hasData) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
            return Image.network(s.data!, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Padding(padding: EdgeInsets.all(24), child: Text('Foto tidak dapat ditampilkan.')));
          },
        ),
      ),
    );

class KurirScreen extends ConsumerStatefulWidget {
  const KurirScreen({super.key});
  @override
  ConsumerState<KurirScreen> createState() => _KurirState();
}

class _KurirState extends ConsumerState<KurirScreen> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => Column(children: [
        _seg(tab, (v) => setState(() => tab = v), const [('Tugas', Icons.delivery_dining_rounded), ('Riwayat', Icons.history_rounded)]),
        Expanded(child: tab == 0 ? _tugas() : _riwayat()),
      ]);

  Widget _count(Pal pal, String l, int n, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12), margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: pal.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c, fontFeatures: const [FontFeature.tabularFigures()])),
            Text(l, style: TextStyle(fontSize: 11.5, color: pal.muted)),
          ]),
        ),
      );

  Widget _tugas() => ref.watch(kurirP).when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(kurirP)),
        data: (list) {
          final pal = context.pal;
          int c(String s) => list.where((o) => o.status == s).length;
          return RefreshIndicator(
            onRefresh: () async { ref.invalidate(kurirP); await ref.read(kurirP.future); },
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
              Row(children: [
                _count(pal, 'Siap diantar', c('Masuk Jadwal Produksi'), pal.brandText),
                _count(pal, 'Sedang diantar', c('Sedang Diantar'), pal.success),
                _count(pal, 'Tertunda', c('Pengantaran Tertunda'), pal.danger),
              ]),
              const SizedBox(height: 14),
              if (list.isEmpty)
                const Empty('Belum ada pesanan siap antar.', sub: 'Tugas pengantaran muncul setelah pesanan ditandai siap oleh dapur.', icon: Icons.delivery_dining_outlined)
              else
                for (var k = 0; k < list.length; k++)
                  FadeSlideIn(delay: Duration(milliseconds: (k > 5 ? 5 : k) * 40),
                      child: OrderCard(list[k], address: true, phone: 'full', actions: _kurirActs(list[k]))),
            ]),
          );
        },
      );

  List<Widget> _kurirActs(Order o) => [
        if (o.status != 'Sedang Diantar')
          FilledButton.icon(
              onPressed: () => run(context, ref, () => sb.rpc('start_delivery', params: {'p_id': o.id}), ok: 'Pengantaran dimulai'),
              icon: const Icon(Icons.two_wheeler_rounded), label: const Text('Mulai Antar'))
        else ...[
          FilledButton.icon(
              onPressed: () => showModalBottomSheet(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _DeliverSheet(o: o)),
              icon: const Icon(Icons.check_rounded), label: const Text('Pesanan Diterima')),
          OutlinedButton.icon(
              onPressed: () => _issue(context, ref, o),
              icon: const Icon(Icons.report_gmailerrorred_rounded), label: const Text('Laporkan Kendala')),
        ],
        IconButton.outlined(tooltip: 'Telepon', icon: const Icon(Icons.call_rounded), onPressed: () => _open(Uri.parse('tel:${o.wa}'))),
        IconButton.outlined(tooltip: 'Peta', icon: const Icon(Icons.map_rounded),
            onPressed: () => _open(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(o.alamat)}'))),
      ];

  Widget _riwayat() => ref.watch(kurirRiwayatP).when(
        loading: () => const SkeletonList(count: 5),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(kurirRiwayatP)),
        data: (rows) {
          final pal = context.pal;
          return RefreshIndicator(
            onRefresh: () async { ref.invalidate(kurirRiwayatP); await ref.read(kurirRiwayatP.future); },
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
              Text('${rows.length} pengantaran terakhir', style: TextStyle(color: pal.muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              if (rows.isEmpty)
                const Empty('Belum ada riwayat pengantaran.', sub: 'Pesanan yang sudah selesai diantar akan tercatat di sini.', icon: Icons.history_rounded)
              else
                for (var k = 0; k < rows.length; k++)
                  FadeSlideIn(delay: Duration(milliseconds: (k > 6 ? 6 : k) * 35),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${rows[k]['kode']} · ${rows[k]['nama']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.place_outlined, size: 14, color: pal.muted)),
                                const SizedBox(width: 5),
                                Expanded(child: Text('${rows[k]['alamat']}', style: TextStyle(fontSize: 12.5, color: pal.muted))),
                              ]),
                              const SizedBox(height: 5),
                              Row(children: [
                                Icon(Icons.check_circle_rounded, size: 14, color: pal.success), const SizedBox(width: 5),
                                Expanded(child: Text('Diterima oleh ${rows[k]['diterima_oleh']} · ${DateFormat('d MMM HH:mm', 'id_ID').format(DateTime.parse('${rows[k]['diterima_at']}').toLocal())}',
                                    style: TextStyle(fontSize: 12.5, color: pal.success, fontWeight: FontWeight.w600))),
                              ]),
                            ]),
                          ),
                          if (rows[k]['bukti_antar_url'] != null)
                            IconButton(tooltip: 'Lihat foto', icon: const Icon(Icons.photo_outlined), onPressed: () => _showFoto(context, '${rows[k]['bukti_antar_url']}')),
                        ]),
                      )),
            ]),
          );
        },
      );

  Future<void> _issue(BuildContext context, WidgetRef ref, Order o) async {
    final c = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Laporkan Kendala'),
        content: TextField(controller: c, maxLines: 3, decoration: const InputDecoration(hintText: 'mis. Ban bocor, jalan ditutup')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Kirim')),
        ],
      ),
    );
    if (go == true && context.mounted) {
      await run(context, ref, () => sb.rpc('report_issue', params: {'p_id': o.id, 'p_alasan': c.text}), ok: 'Kendala dilaporkan, pelanggan diberi tahu');
    }
  }
}

class _DeliverSheet extends ConsumerStatefulWidget {
  const _DeliverSheet({required this.o});
  final Order o;
  @override
  ConsumerState<_DeliverSheet> createState() => _DeliverState();
}

class _DeliverState extends ConsumerState<_DeliverSheet> {
  final penerima = TextEditingController();
  XFile? foto;
  bool busy = false;

  Future<void> pick(ImageSource s) async {
    try {
      final x = await ImagePicker().pickImage(source: s, imageQuality: 70, maxWidth: 1600);
      if (x != null) setState(() => foto = x);
    } catch (_) {
      if (mounted) toast(context, 'Tidak dapat membuka ${s == ImageSource.camera ? 'kamera' : 'galeri'}.', err: true);
    }
  }

  Future<void> submit() async {
    if (penerima.text.trim().isEmpty) {
      toast(context, 'Nama penerima wajib diisi.', err: true);
      return;
    }
    setState(() => busy = true);
    try {
      String? path;
      if (foto != null) {
        final bytes = await foto!.readAsBytes();
        path = '${sb.auth.currentUser!.id}/${widget.o.id}.jpg';
        await sb.storage.from('bukti-antar').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      }
      await sb.rpc('complete_delivery', params: {'p_id': widget.o.id, 'p_penerima': penerima.text.trim(), 'p_foto': path});
      refreshAll(ref);
      if (mounted) {
        Navigator.pop(context);
        toast(context, 'Pesanan selesai.');
      }
    } catch (e) {
      if (mounted) toast(context, errMsg(e), err: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Selesaikan ${widget.o.kode}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          TextField(controller: penerima, textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama penerima', prefixIcon: Icon(Icons.person_outline))),
          const SizedBox(height: 12),
          Text('Foto bukti (opsional, disarankan)', style: TextStyle(color: context.pal.muted, fontSize: 12.5)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: () => pick(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Kamera'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(onPressed: () => pick(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Galeri'))),
          ]),
          if (foto != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('✓ Foto dipilih: ${foto!.name}', style: TextStyle(color: context.pal.success, fontWeight: FontWeight.w600))),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Menyimpan…' : 'Selesaikan Pengantaran'))),
        ])),
      );
}
