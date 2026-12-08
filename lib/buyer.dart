import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'buyer_email.dart';
import 'google_login.dart';
import 'checkout_store.dart';
import 'shop_session.dart';
import 'shops.dart' show ShopPicker;
import 'order_revisions.dart';
import 'screens_admin.dart' show showOrderDetail, PaymentInfo;

// ======================= food icons for menu items =======================
const _foodIcons = ['🍚', '🍱', '🍛', '🍗', '🥗', '🍜', '🥘', '🍲', '🥩', '🍝'];
String _foodIcon(int idx) => _foodIcons[idx % _foodIcons.length];

// ======================= DAFTAR AKUN =======================
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegState();
}

class _RegState extends State<RegisterScreen> {
  final nama = TextEditingController(), email = TextEditingController(), wa = TextEditingController();
  final business = TextEditingController();
  final pw = TextEditingController(), pw2 = TextEditingController();
  bool busy = false, hide = true, owner = false;
  String? err, info;

  @override
  void dispose() {
    for (final field in [nama, business, email, wa, pw, pw2]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final e = email.text.trim().toLowerCase();
    final phone = wa.text.replaceAll(RegExp(r'[\s-]'), '');
    String? bad;
    if (nama.text.trim().isEmpty) {
      bad = owner ? 'Isi nama lengkap pemilik.' : 'Isi nama lengkap.';
    } else if (owner && business.text.trim().isEmpty) {
      bad = 'Isi nama usaha katering.';
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      bad = 'Email tidak valid.';
    } else if (e.endsWith('@katering.app') || e.endsWith('.staf.katering.app')) {
      bad = 'Gunakan alamat email pribadi atau usaha. Alamat ini khusus staf internal.';
    } else if (!RegExp(r'^(\+?62|0)8\d{7,12}$').hasMatch(phone)) {
      bad = 'Nomor WhatsApp tidak valid.';
    } else if (pw.text.length < 8) {
      bad = 'Password minimal 8 karakter.';
    } else if (pw.text != pw2.text) {
      bad = 'Konfirmasi password tidak sama.';
    }
    if (bad != null) {
      setState(() => err = bad);
      return;
    }
    setState(() { busy = true; err = null; info = null; });
    try {
      final r = await sb.auth.signUp(email: e, password: pw.text, data: {
        'nama': nama.text.trim(), 'wa': phone, 'account_type': owner ? 'owner' : 'customer',
        if (owner) 'business_name': business.text.trim(),
      });
      if (r.session != null) {
        if (mounted) Navigator.pop(context);
      } else {
        info = 'Periksa email $e untuk konfirmasi, lalu masuk ke Santap.';
      }
    } on AuthException catch (ex) {
      err = ex.message.toLowerCase().contains('already') ? 'Email sudah terdaftar.' : ex.message;
    } catch (_) {
      err = 'Tidak dapat terhubung. Periksa koneksi Anda.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar Akun', style: TextStyle(fontWeight: FontWeight.w800)), backgroundColor: pal.bg),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Daftar sebagai', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Pelanggan'), icon: Icon(Icons.person_outline)),
            ButtonSegment(value: true, label: Text('Pemilik katering'), icon: Icon(Icons.storefront_outlined)),
          ],
          selected: {owner},
          onSelectionChanged: busy ? null : (value) => setState(() {
            owner = value.single; err = null; info = null;
          }),
        ),
        const SizedBox(height: 8),
        Text(owner ? 'Kelola menu, pesanan, dan staf di toko sendiri.' : 'Pesan katering dan pantau pesananmu.',
            style: TextStyle(color: pal.muted)),
        const SizedBox(height: 20),
        TextField(controller: nama, textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: owner ? 'Nama lengkap pemilik' : 'Nama lengkap', prefixIcon: const Icon(Icons.person_outline))),
        if (owner) ...[
          const SizedBox(height: 12),
          TextField(controller: business, maxLength: 100, textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nama usaha katering', counterText: '', prefixIcon: Icon(Icons.storefront_outlined))),
        ],
        const SizedBox(height: 12),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, autocorrect: false,
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline))),
        const SizedBox(height: 12),
        TextField(controller: wa, keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: owner ? 'Nomor WhatsApp usaha' : 'Nomor WhatsApp', hintText: '08xxxxxxxxxx', prefixIcon: const Icon(Icons.chat_outlined))),
        const SizedBox(height: 12),
        TextField(
          controller: pw, obscureText: hide,
          decoration: InputDecoration(labelText: 'Password (min. 8 karakter)', prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => hide = !hide))),
        ),
        const SizedBox(height: 12),
        TextField(controller: pw2, obscureText: hide, decoration: const InputDecoration(labelText: 'Ulangi password', prefixIcon: Icon(Icons.lock_outline))),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: pal.dangerSoft, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(Icons.error_outline_rounded, size: 18, color: pal.danger), const SizedBox(width: 8),
                Expanded(child: Text(err!, style: TextStyle(color: pal.danger, fontWeight: FontWeight.w600, fontSize: 13))),
              ]),
            )),
        if (info != null) Padding(padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: pal.successSoft, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(Icons.check_circle_outline_rounded, size: 18, color: pal.success), const SizedBox(width: 8),
                Expanded(child: Text(info!, style: TextStyle(color: pal.success, fontWeight: FontWeight.w600, fontSize: 13))),
              ]),
            )),
        const SizedBox(height: 20),
        SizedBox(height: 50, child: FilledButton(
          onPressed: busy ? null : submit,
          child: busy
              ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: pal.onBrand))
              : Text(owner ? 'Daftar sebagai pemilik' : 'Daftar sebagai pelanggan'),
        )),
        const SizedBox(height: 24),
      ]))),
    );
  }
}

// ======================= KATALOG MENU =======================
class BuyerCatalog extends ConsumerWidget {
  const BuyerCatalog({super.key, required this.onOrder, required this.onChangeShop});
  final VoidCallback onOrder, onChangeShop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesP);
    return ref.watch(menusP).when(
          loading: () => const SkeletonList(count: 5),
          error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(menusP)),
          data: (ms) => RefreshIndicator(
            onRefresh: () async { ref.invalidate(menusP); await ref.read(menusP.future); },
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
              if (ms.isEmpty)
                Empty('Toko ini belum memiliki menu aktif.', icon: Icons.restaurant_menu_rounded,
                    action: OutlinedButton(onPressed: onChangeShop, child: const Text('Ganti toko'))),
              FadeSlideIn(child: _TermsCard(rules: rules)),
              if (ms.isNotEmpty) ...[
                const SizedBox(height: 14),
                FadeSlideIn(delay: const Duration(milliseconds: 60),
                  child: SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: onOrder,
                      icon: const Icon(Icons.shopping_bag_rounded),
                      label: const Text('Pesan Sekarang', style: TextStyle(fontSize: 15)),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  )),
                SectionTitle('Menu kami', icon: Icons.restaurant_menu_rounded,
                  trailing: Text('${ms.length} menu', style: TextStyle(color: context.pal.muted, fontSize: 12.5))),
                for (var k = 0; k < ms.length; k++)
                  FadeSlideIn(delay: Duration(milliseconds: 80 + (k > 6 ? 6 : k) * 45), child: _MenuCard(m: ms[k], idx: k)),
              ],
            ]),
          ),
        );
  }
}

class _TermsCard extends StatefulWidget {
  const _TermsCard({required this.rules});
  final Rules rules;
  @override
  State<_TermsCard> createState() => _TermsCardState();
}

class _TermsCardState extends State<_TermsCard> {
  bool open = true;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [pal.brand.withValues(alpha: .08), pal.brand.withValues(alpha: .03)]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.brand.withValues(alpha: .15)),
      ),
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => open = !open),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: pal.brand.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.info_outline_rounded, color: pal.brand, size: 18),
              ),
              const SizedBox(width: 10),
              const Expanded(child: Text('Ketentuan pemesanan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5))),
              AnimatedRotation(
                turns: open ? .5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.expand_more_rounded, color: pal.muted),
              ),
            ]),
          ),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 220),
          crossFadeState: open ? CrossFadeState.showFirst : CrossFadeState.showSecond,
          firstChild: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final t in [
                ('Minimal ${widget.rules.minPorsi} porsi per pesanan', Icons.restaurant_rounded),
                ('Pesan minimal ${widget.rules.leadTime} hari sebelum acara (H-${widget.rules.leadTime})', Icons.event_rounded),
                ('Pembayaran lunas di awal, paling lambat H-${widget.rules.batasBayar}', Icons.payments_rounded),
                ('Pembatalan hanya sampai H-${widget.rules.batasBatal}', Icons.cancel_outlined),
                ('Perubahan menu dan porsi sampai H-${widget.rules.batasRevisi}, sebelum produksi dimulai', Icons.edit_note_rounded),
              ])
                Padding(padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(t.$2, size: 14, color: pal.brand), const SizedBox(width: 8),
                      Expanded(child: Text(t.$1, style: const TextStyle(fontSize: 13, height: 1.35))),
                    ])),
            ]),
          ),
          secondChild: const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.m, required this.idx});
  final Map<String, dynamic> m;
  final int idx;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final colors = [
      [const Color(0xFFE29A6C), const Color(0xFFBC5A2E)],
      [const Color(0xFFD0764A), const Color(0xFF9C4520)],
      [const Color(0xFFE8A87C), const Color(0xFFB4532A)],
      [const Color(0xFFF0B98E), const Color(0xFFC96A3B)],
    ];
    final grad = colors[idx % colors.length];
    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pal.surface, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.line),
        boxShadow: [BoxShadow(color: (pal.dark ? Colors.black : kPri).withValues(alpha: pal.dark ? .18 : .04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        Container(
          width: 54, height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            boxShadow: [BoxShadow(color: grad[0].withValues(alpha: .3), blurRadius: 8, offset: const Offset(0, 3))],
          ),
          child: ClipRRect(borderRadius: BorderRadius.circular(15), child: _photo(context, grad)),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text('${m['nama']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: pal.brand.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
            child: Text(rp(m['harga'] as num), style: TextStyle(fontWeight: FontWeight.w800, color: pal.brandText, fontSize: 14)),
          ),
          const SizedBox(height: 4),
          Text('per porsi', style: TextStyle(fontSize: 11, color: pal.muted)),
        ]),
      ]),
    );
  }

  Widget _photo(BuildContext context, List<Color> grad) {
    final pal = context.pal;
    final url = m['foto_url'] as String?;
    final fallback = Container(
      width: 54, height: 54,
      decoration: BoxDecoration(gradient: LinearGradient(colors: grad, begin: Alignment.topLeft, end: Alignment.bottomRight)),
      alignment: Alignment.center,
      child: Text(_foodIcon(idx), style: const TextStyle(fontSize: 28)),
    );
    if (url == null || url.isEmpty) return fallback;
    return Image.network(url, width: 54, height: 54, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (_, child, prog) => prog == null ? child : Container(width: 54, height: 54, color: pal.soft));
  }
}

// ======================= FORM PESAN =======================
class _BItem {
  _BItem(this.menuId, [int q = 50]) : qty = TextEditingController(text: '$q');
  int menuId;
  final TextEditingController qty;
}

class BuyerOrderForm extends ConsumerStatefulWidget {
  const BuyerOrderForm({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  ConsumerState<BuyerOrderForm> createState() => _BFormState();
}

class _BFormState extends ConsumerState<BuyerOrderForm> {
  late CheckoutStore store;
  CheckoutStore? observedStore;
  final nama = TextEditingController(), wa = TextEditingController(), alamat = TextEditingController();
  final notes = <TextEditingController>[];
  List<_BItem>? items;
  DateTime? tgl;
  TimeOfDay? jam;
  int? sisa;
  bool busy = false, ready = false;
  List<String> errors = [];
  Map<int, int> price = {};

  String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  void _init(List<Map<String, dynamic>> ms, Map<String, dynamic> p) {
    if (ready) return;
    ready = true;
    final re = ref.read(reorderP);
    final draft = re == null ? store.draft : null;
    nama.text = re?.nama ?? draft?['nama'] ?? p['nama'] ?? '';
    wa.text = re?.wa ?? draft?['wa'] ?? p['wa'] ?? '';
    alamat.text = re?.alamat ?? draft?['alamat'] ?? p['alamat'] ?? '';
    final ids = ms.map((m) => m['id'] as int).toSet();
    items = [];
    if (re != null) {
      for (var k = 0; k < re.menuIds.length && k < re.items.length; k++) {
        if (ids.contains(re.menuIds[k])) items!.add(_BItem(re.menuIds[k], re.items[k].$2));
      }
      for (final n in re.notes) { notes.add(TextEditingController(text: n)); }
      Future.microtask(() => ref.read(reorderP.notifier).state = null);
    } else if (draft != null) {
      for (final row in draft['items'] as List) {
        final item = _BItem(row['id']);
        item.qty.text = row['qty'];
        items!.add(item);
      }
      for (final n in draft['notes'] as List) {
        notes.add(TextEditingController(text: n));
      }
      final date = DateTime.tryParse(draft['date'] ?? '');
      if (date != null) {
        tgl = date;
        _availability(date);
      }
      if (draft['hour'] != null) jam = TimeOfDay(hour: draft['hour'], minute: draft['minute']);
    }
    if (items!.isEmpty) items!.add(_BItem(ms.first['id'] as int));
    if (notes.isEmpty) notes.add(TextEditingController());
    if (re != null) _saveDraft();
  }

  Future<void> _saveDraft() async {
    try {
      await store.edit({
        'nama': nama.text, 'wa': wa.text, 'alamat': alamat.text,
        'items': [for (final item in items!) {'id': item.menuId, 'qty': item.qty.text}],
        'notes': [for (final n in notes) n.text],
        'date': tgl == null ? null : iso(tgl!), 'hour': jam?.hour, 'minute': jam?.minute,
      });
    } catch (_) {
      if (mounted) toast(context, 'Draf belum tersimpan di perangkat.', err: true);
    }
  }

  void _change(VoidCallback edit) {
    setState(edit);
    _saveDraft();
  }

  @override
  void dispose() {
    observedStore?.removeListener(_checkoutChanged);
    for (final c in [nama, wa, alamat, ...notes, for (final i in items ?? <_BItem>[]) i.qty]) {
      c.dispose();
    }
    super.dispose();
  }

  void _checkoutChanged() {
    if (mounted) setState(() {});
  }

  Future<void> pickDate() async {
    final first = ref.read(rulesP).minTanggal();
    final last = first.add(const Duration(days: 365));
    final date = tgl;
    final initial = date != null && !date.isBefore(first) && !date.isAfter(last) ? date : first;
    final d = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
    if (d == null || !mounted) return;
    _change(() { tgl = d; sisa = null; });
    await _availability(d);
  }

  Future<void> _availability(DateTime d) async {
    try {
      final r = await sb.rpc('buyer_availability', params: {'p_from': iso(d), 'p_to': iso(d)}) as List;
      if (mounted && tgl == d) setState(() => sisa = (r.first['sisa'] as num).toInt());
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
    if (mounted) _change(() => jam = t);
  }

  Future<void> submit() async {
    final rules = ref.read(rulesP);
    final porsi = items!.fold<int>(0, (s, i) => s + (int.tryParse(i.qty.text) ?? 0));
    final errs = <String>[];
    if (nama.text.trim().isEmpty) errs.add('Nama penerima wajib diisi.');
    if (!RegExp(r'^(\+?62|0)8\d{7,12}$').hasMatch(wa.text.replaceAll(RegExp(r'[\s-]'), ''))) errs.add('Nomor WhatsApp tidak valid (contoh: 081234567890).');
    if (alamat.text.trim().isEmpty) errs.add('Alamat pengantaran wajib diisi.');
    if (tgl == null || tgl!.isBefore(rules.minTanggal())) errs.add('Pilih tanggal acara (minimal H-${rules.leadTime}).');
    if (items!.any((i) => !price.containsKey(i.menuId))) errs.add('Ganti atau hapus menu yang sudah tidak tersedia.');
    if (items!.any((i) => (int.tryParse(i.qty.text) ?? 0) <= 0)) errs.add('Isi jumlah porsi untuk setiap menu.');
    if (jam == null) errs.add('Pilih jam pengantaran (${rules.jamLabel}).');
    if (porsi < rules.minPorsi) errs.add('Minimal ${rules.minPorsi} porsi per pesanan (saat ini $porsi porsi).');
    if (sisa != null && porsi > sisa!) errs.add('Porsi melebihi sisa kapasitas tanggal itu ($sisa porsi).');
    if (errs.isNotEmpty) {
      setState(() => errors = errs);
      return;
    }
    await _send({
      'p_nama': nama.text, 'p_wa': wa.text, 'p_tgl': iso(tgl!),
      'p_jam': '${_hm(jam!)}:00', 'p_alamat': alamat.text,
      'p_items': [for (final i in items!) {'menu_id': i.menuId, 'qty': int.tryParse(i.qty.text) ?? 0}],
      'p_notes': [for (final n in notes) n.text],
    });
  }

  Future<void> _send(Map<String, dynamic> payload) async {
    if (busy || store.receipt != null) return;
    final account = sb.auth.currentUser!.id;
    final shopId = shopSession.active.id;
    setState(() { busy = true; errors = []; });
    try {
      final request = await store.prepare(payload);
      if (!mounted || sb.auth.currentUser?.id != account || shopSession.active.id != shopId) return;
      final result = await sb.rpc('buyer_create_order_once', params: request);
      await store.confirm(request['p_request_id'], Map<String, dynamic>.from(result as Map));
      if (mounted) refreshAll(ref);
    } on PostgrestException catch (e) {
      final id = store.pending?['p_request_id'];
      if (id != null && e.code == 'P0001') {
        await store.reject(id);
        if (mounted) setState(() => errors = [errMsg(e)]);
      } else if (mounted) {
        toast(context, errMsg(e), err: true);
      }
    } catch (_) {
      if (mounted) toast(context, 'Konfirmasi belum selesai. Periksa kembali pesanan ini.', err: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final userId = sb.auth.currentUser!.id;
    final checkoutKey = checkoutAccountKey(userId, shopSession.active.id);
    final storage = ref.watch(checkoutStoreP(checkoutKey));
    if (storage.hasError) return ErrorBox(storage.error!, onRetry: () => ref.invalidate(checkoutStoreP(checkoutKey)));
    if (!storage.hasValue) return const SkeletonList(count: 2);
    store = storage.requireValue;
    if (!identical(observedStore, store)) {
      observedStore?.removeListener(_checkoutChanged);
      observedStore = store..addListener(_checkoutChanged);
    }
    final saved = store.receipt;
    if (saved != null) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        SectionTitle('Pesanan ${saved['kode']} tercatat', icon: Icons.check_circle_outline),
        Text('Total ${rp(saved['total'] as num)}'),
        const SizedBox(height: 12),
        PaymentInfo(total: (saved['total'] as num).toInt(), tgl: DateTime.parse(saved['tgl'])),
        const SizedBox(height: 16),
        FilledButton(onPressed: busy ? null : () async {
          setState(() => busy = true);
          try {
            await store.acknowledge();
            if (mounted) widget.onDone();
          } finally {
            if (mounted) setState(() => busy = false);
          }
        }, child: const Text('Lihat riwayat pesanan')),
      ]);
    }
    final verification = ref.watch(buyerEmailStatusP(userId));
    if (verification.hasError) return ErrorBox(verification.error!, onRetry: () => ref.invalidate(buyerEmailStatusP(userId)));
    if (!verification.hasValue) return const SkeletonList(count: 1);
    if (verification.requireValue == 'pending') {
      return ListView(padding: const EdgeInsets.all(16), children: [
        const SectionTitle('Verifikasi email sebelum memesan', icon: Icons.mail_outline),
        const Text('Setelah email terverifikasi, kamu bisa melanjutkan pesanan di toko ini.'),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => openEmailSettings(context), child: const Text('Buka pengaturan email')),
      ]);
    }
    if (store.pending != null || busy) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        const SectionTitle('Konfirmasi pesanan', icon: Icons.receipt_long_outlined),
        Text(busy ? 'Menyimpan pesanan…' : 'Konfirmasi terakhir belum diterima. Periksa kembali dengan nomor permintaan yang sama.'),
        const SizedBox(height: 12),
        if (busy) const LinearProgressIndicator()
        else FilledButton(onPressed: () => _send(store.pending!), child: const Text('Periksa kembali pesanan')),
      ]);
    }
    final prof = ref.watch(profileP);
    return prof.when(
      loading: () => const SkeletonList(count: 4),
      error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(profileP)),
      data: (p) => ref.watch(menusP).when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(menusP)),
          data: (ms) {
          if (ms.isEmpty) {
            return const Center(child: Empty('Belum ada menu tersedia.', sub: 'Admin perlu menambahkan menu terlebih dahulu sebelum Anda bisa memesan.', icon: Icons.restaurant_menu_rounded));
          }
          _init(ms, p);
          final rules = ref.watch(rulesP);
          price = {for (final m in ms) m['id'] as int: (m['harga'] as num).toInt()};
          final porsi = items!.fold<int>(0, (s, i) => s + (int.tryParse(i.qty.text) ?? 0));
          final total = items!.fold<int>(0, (s, i) => s + (int.tryParse(i.qty.text) ?? 0) * (price[i.menuId] ?? 0));
          final over = sisa != null && porsi > sisa!;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            const SectionTitle('Data penerima', icon: Icons.person_outline),
            TextField(controller: nama, onChanged: (_) => _saveDraft(), textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nama penerima di lokasi acara')),
            const SizedBox(height: 10),
            TextField(controller: wa, onChanged: (_) => _saveDraft(), keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Nomor WhatsApp', hintText: '08xxxxxxxxxx')),
            const SizedBox(height: 10),
            TextField(controller: alamat, onChanged: (_) => _saveDraft(), maxLines: 2, decoration: const InputDecoration(labelText: 'Alamat pengantaran', hintText: 'Alamat lengkap, termasuk gedung atau ruangan bila ada')),
            const SectionTitle('Acara', icon: Icons.event_rounded),
            Row(children: [
              Expanded(child: PickerField(icon: Icons.event_rounded, label: 'Tanggal acara', value: tgl == null ? null : fmtDate(tgl!), hint: 'Min. H-${rules.leadTime}', onTap: pickDate)),
              const SizedBox(width: 10),
              Expanded(child: PickerField(icon: Icons.schedule_rounded, label: 'Jam antar', value: jam == null ? null : _hm(jam!), hint: rules.jamLabel, onTap: pickTime)),
            ]),
            if (tgl != null && sisa != null) ...[
              const SizedBox(height: 10),
              AnimatedBar(value: ((rules.kapasitas - sisa!) / rules.kapasitas).clamp(0, 1).toDouble(), color: sisa! < rules.minPorsi ? pal.danger : pal.brand),
              const SizedBox(height: 6),
              Text(sisa! < rules.minPorsi ? 'Tanggal ini hampir penuh (sisa $sisa porsi). Coba tanggal lain.' : 'Sisa kapasitas tanggal ini: $sisa porsi',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: (sisa! < rules.minPorsi || over) ? pal.danger : pal.muted)),
            ],
            SectionTitle('Menu & porsi', sub: 'Minimal ${rules.minPorsi} porsi per pesanan', icon: Icons.restaurant_menu_rounded),
            for (var k = 0; k < items!.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: items![k].menuId, isExpanded: true,
                      items: [
                        if (!price.containsKey(items![k].menuId))
                          DropdownMenuItem(value: items![k].menuId, enabled: false, child: const Text('Menu tidak tersedia')),
                        for (final m in ms) DropdownMenuItem(value: m['id'] as int, child: Text('${m['nama']} · ${rp(m['harga'] as num)}', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => _change(() => items![k].menuId = v!),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(width: 128, child: QtyField(controller: items![k].qty, onChanged: () => _change(() {}))),
                  if (items!.length > 1) IconButton(tooltip: 'Hapus menu', onPressed: () => _change(() => items!.removeAt(k).qty.dispose()), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
            if (porsi > 0 && porsi < rules.minPorsi) Padding(padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, size: 14, color: pal.warning), const SizedBox(width: 6),
                  Expanded(child: Text('Kurang ${rules.minPorsi - porsi} porsi lagi untuk memenuhi minimum.', style: TextStyle(fontSize: 12.5, color: pal.warning, fontWeight: FontWeight.w600))),
                ])),
            Align(alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => _change(() => items!.add(_BItem(ms.first['id'] as int, 10))), icon: const Icon(Icons.add_rounded), label: const Text('Tambah menu'))),
            const SectionTitle('Catatan khusus', sub: 'Opsional — alergi, pantangan, atau permintaan lain', icon: Icons.note_alt_outlined),
            for (var k = 0; k < notes.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: TextField(controller: notes[k], onChanged: (_) => _saveDraft(), decoration: const InputDecoration(hintText: 'mis. Tanpa MSG, ayam diganti cumi'))),
                  if (notes.length > 1) IconButton(tooltip: 'Hapus catatan', onPressed: () => _change(() => notes.removeAt(k).dispose()), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
            Align(alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: () => _change(() => notes.add(TextEditingController())), icon: const Icon(Icons.add_rounded), label: const Text('Tambah catatan'))),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [pal.brand.withValues(alpha: .08), pal.brand.withValues(alpha: .03)]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: pal.brand.withValues(alpha: .15)),
              ),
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
                  : const Text('Buat Pesanan', style: TextStyle(fontSize: 15)),
            )),
          ]);
        },
      ),
    );
  }
}

// ======================= RIWAYAT =======================
Future<void> uploadBukti(BuildContext context, WidgetRef ref, Order o) async {
  try {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 1600);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    final path = '${sb.auth.currentUser!.id}/${o.id}.jpg';
    await sb.storage.from('bukti-bayar').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
    await sb.rpc('buyer_set_bukti', params: {'p_id': o.id, 'p_path': path});
    refreshAll(ref);
    if (context.mounted) toast(context, 'Bukti bayar terkirim. Menunggu verifikasi admin.');
  } catch (e) {
    if (context.mounted) toast(context, errMsg(e), err: true);
  }
}

class BuyerHistory extends ConsumerWidget {
  const BuyerHistory({super.key, required this.onReorder, required this.onOrder});
  final VoidCallback onReorder, onOrder;

  List<Widget> _actions(BuildContext context, WidgetRef ref, Order o, Rules rules) {
    final d = daysTo(o.tgl);
    final a = <Widget>[revisionButton(context,o,'Buyer')];
    if (o.status == 'Menunggu Pembayaran') {
      a.add(FilledButton.icon(
          onPressed: () => uploadBukti(context, ref, o),
          icon: const Icon(Icons.upload_file_rounded), label: Text(o.bukti == null ? 'Unggah Bukti Bayar' : 'Ganti Bukti Bayar')));
    }
    a.add(OutlinedButton.icon(
        onPressed: () { ref.read(reorderP.notifier).state = o; onReorder(); },
        icon: const Icon(Icons.replay_rounded), label: const Text('Pesan ulang')));
    if (!['Selesai', 'Dibatalkan'].contains(o.status)) {
      if (rules.bolehBatal(o.tgl)) {
        a.add(TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: context.pal.danger),
            onPressed: () async {
              if (await confirmDlg(context, 'Batalkan pesanan ${o.kode}? Tindakan ini tidak dapat diurungkan.', title: 'Batalkan pesanan', danger: true) && context.mounted) {
                await run(context, ref, () => sb.rpc('buyer_cancel_order', params: {'p_id': o.id}), ok: 'Pesanan dibatalkan');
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

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(buyerOrdersP).when(
        loading: () => const SkeletonList(count: 4),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(buyerOrdersP)),
        data: (list) {
          final rules = ref.watch(rulesP);
          return RefreshIndicator(
          onRefresh: () async { ref.invalidate(buyerOrdersP); await ref.read(buyerOrdersP.future); },
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
            if (list.isEmpty)
              Empty('Belum ada pesanan.', sub: 'Pesanan yang kamu buat akan muncul di sini beserta statusnya.',
                  icon: Icons.receipt_long_outlined,
                  action: FilledButton.icon(onPressed: onOrder, icon: const Icon(Icons.add_rounded), label: const Text('Buat pesanan pertama')))
            else
              for (var k = 0; k < list.length; k++)
                FadeSlideIn(delay: Duration(milliseconds: (k > 5 ? 5 : k) * 45),
                    child: OrderCard(list[k], showName: false, showMoney: true, address: true,
                        onTap: () => showOrderDetail(context, list[k], buyer: true), actions: _actions(context, ref, list[k], rules))),
          ]),
          );
        },
      );
}

// ======================= AKUN =======================
class BuyerAccount extends ConsumerStatefulWidget {
  const BuyerAccount({super.key});
  @override
  ConsumerState<BuyerAccount> createState() => _AccState();
}

class _AccState extends ConsumerState<BuyerAccount> {
  final nama = TextEditingController(), wa = TextEditingController(), alamat = TextEditingController();
  bool filled = false, busy = false;

  @override
  Widget build(BuildContext context) => ref.watch(profileP).when(
        loading: () => const SkeletonList(count: 3),
        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(profileP)),
        data: (p) {
          if (!filled) {
            filled = true;
            nama.text = (p['nama'] ?? '') as String;
            wa.text = (p['wa'] ?? '') as String;
            alamat.text = (p['alamat'] ?? '') as String;
          }
          final pal = context.pal;
          final username = (p['nama'] ?? p['username'] ?? '') as String;
          return ListView(padding: const EdgeInsets.all(16), children: [
            // profile header
            Center(child: Column(children: [
              const SizedBox(height: 10),
              UserAvatar(name: username, size: 80),
              const SizedBox(height: 14),
              Text(username, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: pal.soft, borderRadius: BorderRadius.circular(10)),
                child: Text(sb.auth.currentUser?.email ?? '', style: TextStyle(color: pal.muted, fontSize: 13)),
              ),
            ])),
            const SizedBox(height: 24),
            if (isGoogleBuyer(sb.auth.currentUser))
              ListTile(leading: const Icon(Icons.mail_outline), title: const Text('Verifikasi email'),
                trailing: const Icon(Icons.chevron_right), onTap: () => openEmailSettings(context)),
            // info fields
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: pal.line)),
              child: Column(children: [
                TextField(controller: nama, decoration: const InputDecoration(labelText: 'Nama', prefixIcon: Icon(Icons.person_outline))),
                const SizedBox(height: 12),
                TextField(controller: wa, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Nomor WhatsApp', prefixIcon: Icon(Icons.chat_outlined))),
                const SizedBox(height: 12),
                TextField(controller: alamat, maxLines: 2, decoration: const InputDecoration(labelText: 'Alamat utama', prefixIcon: Icon(Icons.location_on_outlined))),
              ]),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: busy ? null : () async {
                  setState(() => busy = true);
                  await run(context, ref, () async {
                    await sb.rpc('update_my_profile', params: {'p_nama': nama.text, 'p_wa': wa.text, 'p_alamat': alamat.text});
                    ref.invalidate(profileP);
                  }, ok: 'Profil disimpan');
                  if (mounted) setState(() => busy = false);
                },
                child: Text(busy ? 'Menyimpan…' : 'Simpan'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopPicker(isAdmin: false))),
              child: const Text('Kelola usaha atau gabung sebagai staf'),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () async { if (await confirmDlg(context, 'Keluar dari akun ini?', title: 'Keluar')) await sb.auth.signOut(); },
                icon: const Icon(Icons.logout_rounded), label: const Text('Keluar'),
                style: OutlinedButton.styleFrom(foregroundColor: pal.danger, side: BorderSide(color: pal.danger.withValues(alpha: .5))),
              ),
            ),
          ]);
        },
      );
}
