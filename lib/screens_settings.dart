import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'shop_session.dart';
import 'shop_staff.dart';
import 'whatsapp_settings.dart';

class AdminSettings extends ConsumerStatefulWidget {
  const AdminSettings({super.key});
  @override
  ConsumerState<AdminSettings> createState() => _AdminSettingsState();
}

class _AdminSettingsState extends ConsumerState<AdminSettings> {
  final bankNama = TextEditingController(), bankRek = TextEditingController(), bankAn = TextEditingController();
  final kapasitas = TextEditingController(), minPorsi = TextEditingController(), leadTime = TextEditingController();
  final batasBatal = TextEditingController(), jamMulai = TextEditingController(), jamSelesai = TextEditingController();
  final batasBayar = TextEditingController();
  final batasRevisi = TextEditingController();
  bool filled = false, busy = false, ingatkan = true, autoBatal = false;
  List<String> errors = [];

  static const defaults = {
    'kapasitas_harian': '500', 'min_porsi': '50', 'lead_time_hari': '7', 'batas_batal_hari': '4',
    'jam_antar_mulai': '6', 'jam_antar_selesai': '18', 'batas_bayar_hari': '5', 'batas_revisi_hari': '2',
  };

  void _fill(Map<String, String> m) {
    if (filled) return;
    filled = true;
    bankNama.text = m['bank_nama'] ?? '';
    bankRek.text = m['bank_rekening'] ?? '';
    bankAn.text = m['bank_atas_nama'] ?? '';
    kapasitas.text = m['kapasitas_harian'] ?? defaults['kapasitas_harian']!;
    minPorsi.text = m['min_porsi'] ?? defaults['min_porsi']!;
    leadTime.text = m['lead_time_hari'] ?? defaults['lead_time_hari']!;
    batasBatal.text = m['batas_batal_hari'] ?? defaults['batas_batal_hari']!;
    batasRevisi.text = m['batas_revisi_hari'] ?? defaults['batas_revisi_hari']!;
    jamMulai.text = m['jam_antar_mulai'] ?? defaults['jam_antar_mulai']!;
    jamSelesai.text = m['jam_antar_selesai'] ?? defaults['jam_antar_selesai']!;
    batasBayar.text = m['batas_bayar_hari'] ?? defaults['batas_bayar_hari']!;
    ingatkan = (m['ingatkan_bayar'] ?? 'true') != 'false';
    autoBatal = (m['auto_batal_belum_lunas'] ?? 'false') == 'true';
  }

  void _resetDefaults() => setState(() {
        kapasitas.text = defaults['kapasitas_harian']!;
        minPorsi.text = defaults['min_porsi']!;
        leadTime.text = defaults['lead_time_hari']!;
        batasBatal.text = defaults['batas_batal_hari']!;
        batasRevisi.text = defaults['batas_revisi_hari']!;
        jamMulai.text = defaults['jam_antar_mulai']!;
        jamSelesai.text = defaults['jam_antar_selesai']!;
        batasBayar.text = defaults['batas_bayar_hari']!;
        ingatkan = true;
        autoBatal = false;
        errors = [];
      });

  Future<void> save() async {
    final errs = <String>[];
    int? num(TextEditingController c) => int.tryParse(c.text.trim());
    final kap = num(kapasitas), min = num(minPorsi), lead = num(leadTime), batal = num(batasBatal);
    final jm = num(jamMulai), js = num(jamSelesai), bayar = num(batasBayar);
    final revisi = num(batasRevisi);
    if (revisi == null || revisi < 0) errs.add('Batas revisi harus nol hari atau lebih.');
    if (bankNama.text.trim().isEmpty || bankRek.text.trim().isEmpty || bankAn.text.trim().isEmpty) {
      errs.add('Nama bank, nomor rekening, dan atas nama wajib diisi.');
    }
    if (kap == null || kap < 1) errs.add('Kapasitas harian harus angka lebih dari 0.');
    if (min == null || min < 1) errs.add('Minimal porsi harus angka lebih dari 0.');
    if (lead == null || lead < 1) errs.add('Lead time (H-x) harus angka lebih dari 0.');
    if (batal == null || batal < 1) errs.add('Batas batal (H-x) harus angka lebih dari 0.');
    if (bayar == null || bayar < 1) errs.add('Batas bayar (H-x) harus angka lebih dari 0.');
    if (jm == null || js == null || jm < 0 || jm > 23 || js < 1 || js > 23 || jm >= js) {
      errs.add('Jam antar tidak valid (mulai 0–23, selesai 1–23, mulai < selesai).');
    }
    if (lead != null && bayar != null && batal != null && !(lead > bayar && bayar > batal)) {
      errs.add('Urutan aturan harus: lead time > batas bayar > batas batal (contoh: 7 > 5 > 4).');
    }
    if (errs.isNotEmpty) {
      setState(() => errors = errs);
      return;
    }
    setState(() { busy = true; errors = []; });
    final entries = [
      {'key': 'bank_nama', 'value': bankNama.text.trim()},
      {'key': 'bank_rekening', 'value': bankRek.text.trim()},
      {'key': 'bank_atas_nama', 'value': bankAn.text.trim()},
      {'key': 'kapasitas_harian', 'value': '$kap'},
      {'key': 'min_porsi', 'value': '$min'},
      {'key': 'lead_time_hari', 'value': '$lead'},
      {'key': 'batas_batal_hari', 'value': '$batal'},
      {'key': 'batas_revisi_hari', 'value': '$revisi'},
      {'key': 'jam_antar_mulai', 'value': '$jm'},
      {'key': 'jam_antar_selesai', 'value': '$js'},
      {'key': 'batas_bayar_hari', 'value': '$bayar'},
      {'key': 'ingatkan_bayar', 'value': '$ingatkan'},
      {'key': 'auto_batal_belum_lunas', 'value': '$autoBatal'},
    ];
    try {
      if (shopSession.active.id == legacyShopId) {
        await sb.from('app_settings').upsert(entries, onConflict: 'key');
      } else {
        await sb.from('shop_settings').upsert([for (final row in entries) {...row,'shop_id':shopSession.active.id}], onConflict: 'shop_id,key');
      }
      ref.invalidate(settingsP);
      if (mounted) toast(context, 'Pengaturan disimpan');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), err: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [bankNama, bankRek, bankAn, kapasitas, minPorsi, leadTime, batasBatal, batasRevisi, jamMulai, jamSelesai, batasBayar]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ref.watch(settingsP).when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(settingsP)),
        data: (m) {
          _fill(m);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            const StaffSettingsLink(),
            whatsAppSettingsLink(context),
            const SectionTitle('Rekening bank', sub: 'Dipakai untuk instruksi pembayaran ke pelanggan', icon: Icons.account_balance_rounded),
            _card(pal, Column(children: [
              TextField(controller: bankNama, decoration: const InputDecoration(labelText: 'Nama bank', hintText: 'mis. BCA')),
              const SizedBox(height: 10),
              TextField(controller: bankRek, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Nomor rekening')),
              const SizedBox(height: 10),
              TextField(controller: bankAn, decoration: const InputDecoration(labelText: 'Atas nama')),
            ])),
            const SectionTitle('Aturan pemesanan', sub: 'Berlaku untuk pesanan baru di aplikasi dan WhatsApp', icon: Icons.rule_rounded),
            _card(pal, Column(children: [
              Row(children: [
                Expanded(child: TextField(controller: kapasitas, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kapasitas (porsi/hari)'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: minPorsi, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Min. porsi/pesanan'))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: leadTime, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pesan minimal H-'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: batasBatal, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Batal maksimal H-'))),
              ]),
              const SizedBox(height: 10),
              TextField(controller: batasRevisi, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Batas revisi sebelum acara (hari)')),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: jamMulai, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Jam antar mulai'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: jamSelesai, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Jam antar selesai'))),
              ]),
            ])),
            const SectionTitle('Pembayaran', sub: 'Pengingat dan pembatalan otomatis pesanan belum lunas', icon: Icons.payments_rounded),
            _card(pal, Column(children: [
              TextField(controller: batasBayar, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Batas pembayaran H-', hintText: 'mis. 5 = lunas paling lambat H-5')),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ingatkan pelanggan', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text('Kirim WhatsApp pengingat 2 dan 1 hari sebelum batas bayar', style: TextStyle(fontSize: 12, color: pal.muted)),
                value: ingatkan,
                activeThumbColor: pal.brand,
                onChanged: (v) => setState(() => ingatkan = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Batalkan otomatis jika lewat batas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text('Pesanan belum lunas yang lewat batas bayar dibatalkan otomatis + notifikasi WhatsApp', style: TextStyle(fontSize: 12, color: pal.muted)),
                value: autoBatal,
                activeThumbColor: pal.danger,
                onChanged: (v) => setState(() => autoBatal = v),
              ),
            ])),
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
              onPressed: busy ? null : save,
              child: busy
                  ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: pal.onBrand))
                  : const Text('Simpan Pengaturan', style: TextStyle(fontSize: 15)),
            )),
            const SizedBox(height: 8),
            Center(child: TextButton.icon(onPressed: _resetDefaults, icon: const Icon(Icons.restart_alt_rounded, size: 18), label: const Text('Kembalikan aturan ke default'))),
          ]);
        },
      ),
    );
  }

  Widget _card(Pal pal, Widget child) => Container(
        width: double.infinity, padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.line)),
        child: child,
      );
}
