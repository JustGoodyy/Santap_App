import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'shop_session.dart';

final staffRosterP = FutureProvider.autoDispose((ref) => sb
    .from('shop_staff')
    .select('role,profiles!inner(nama,username)')
    .eq('shop_id', shopSession.active.id)
    .inFilter('role', ['Produksi', 'Kurir']).order('user_id'));

String _roleName(String role) => role == 'Produksi' ? 'Dapur' : 'Kurir';

class StaffSettingsLink extends StatelessWidget {
  const StaffSettingsLink({super.key});
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.groups_outlined),
        title: const Text('Staf toko'),
        subtitle: const Text('Akun dapur dan kurir'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const ShopStaffScreen())),
      );
}

class ShopStaffScreen extends ConsumerWidget {
  const ShopStaffScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roster = ref.watch(staffRosterP);
    return Scaffold(
      appBar: AppBar(title: const Text('Staf toko')),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: RefreshIndicator(
            onRefresh: () => ref.refresh(staffRosterP.future),
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Text(shopSession.active.name,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: const Text('Tambah staf'),
                      onPressed: () async {
                        final login = await Navigator.push<String>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const RegisterStaffScreen()));
                        if (!context.mounted) return;
                        ref.invalidate(staffRosterP);
                        if (login != null) {
                          toast(context, 'Akun $login berhasil dibuat.');
                        }
                      }),
                  const SizedBox(height: 12),
                  roster.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => ErrorBox(e,
                        onRetry: () => ref.invalidate(staffRosterP)),
                    data: (staff) {
                      if (staff.isEmpty) {
                        return const Empty('Belum ada staf dapur atau kurir.',
                            icon: Icons.groups_outlined);
                      }
                      final ordered = [
                        ...staff
                      ]..sort((a, b) => (a['profiles']['nama'] as String)
                          .toLowerCase()
                          .compareTo(
                              (b['profiles']['nama'] as String).toLowerCase()));
                      return Column(children: [
                        for (final member in ordered) _StaffRow(member: member),
                      ]);
                    },
                  ),
                  if (shopSession.active.id != legacyShopId)
                    const _InviteStaff(),
                ])),
      ))),
    );
  }
}

class _StaffRow extends StatelessWidget {
  const _StaffRow({required this.member});
  final Map<String, dynamic> member;
  @override
  Widget build(BuildContext context) {
    final profile = member['profiles'] as Map;
    final username = profile['username'] as String;
    final role = _roleName(member['role'] as String);
    final managed = username.contains('/');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(member['role'] == 'Produksi'
          ? Icons.soup_kitchen_outlined
          : Icons.delivery_dining_outlined),
      title: Text(profile['nama'] as String),
      subtitle: Text(managed ? '$role · $username' : role),
      trailing: managed
          ? IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: 'Salin ID login',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: username));
                if (context.mounted) toast(context, 'ID login disalin.');
              })
          : null,
    );
  }
}

class RegisterStaffScreen extends StatefulWidget {
  const RegisterStaffScreen({super.key});
  @override
  State<RegisterStaffScreen> createState() => _RegisterStaffScreenState();
}

class _RegisterStaffScreenState extends State<RegisterStaffScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      username = TextEditingController(),
      password = TextEditingController();
  String role = 'Produksi';
  String? error;
  bool busy = false, hidden = true;

  @override
  void dispose() {
    name.dispose();
    username.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await sb.functions.invoke('shop-staff', headers: {
        'x-santap-shop': shopSession.active.id
      }, body: {
        'name': name.text.trim(),
        'username': username.text.trim().toLowerCase(),
        'role': role,
        'password': password.text
      });
      if (mounted) Navigator.pop(context, result.data['login'] as String);
    } on FunctionException catch (e) {
      final message = e.details is Map ? e.details['error']?.toString() : null;
      if (mounted) {
        setState(
            () => error = message ?? 'Layanan staf tidak dapat dihubungi.');
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            error = 'Periksa koneksi dan daftar staf sebelum mencoba kembali.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tambah staf')),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
              key: form,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Text(shopSession.active.name,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 16),
                TextFormField(
                    controller: name,
                    enabled: !busy,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Nama staf'),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty || v!.trim().length > 100
                            ? 'Isi nama staf, maksimal 100 karakter.'
                            : null),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration: const InputDecoration(labelText: 'Peran'),
                    items: [
                      for (final value in ['Produksi', 'Kurir'])
                        DropdownMenuItem(
                            value: value, child: Text(_roleName(value)))
                    ],
                    onChanged: busy ? null : (v) => setState(() => role = v!)),
                const SizedBox(height: 14),
                TextFormField(
                    controller: username,
                    enabled: !busy,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                        labelText: 'Username staf',
                        hintText: 'mis. rina',
                        helperText: username.text.trim().isEmpty
                            ? 'Contoh ID login: ${shopSession.active.slug}/rina'
                            : 'ID login: ${shopSession.active.slug}/${username.text.trim().toLowerCase()}',
                        helperMaxLines: 3),
                    validator: (v) => RegExp(r'^[a-z0-9][a-z0-9_-]{2,19}$')
                            .hasMatch((v ?? '').trim().toLowerCase())
                        ? null
                        : 'Gunakan 3–20 huruf atau angka, boleh disertai _ atau -.'),
                const SizedBox(height: 14),
                TextFormField(
                    controller: password,
                    enabled: !busy,
                    obscureText: hidden,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                        labelText: 'Password staf',
                        helperText: 'Minimal 8 karakter.',
                        suffixIcon: IconButton(
                            tooltip: hidden
                                ? 'Tampilkan password'
                                : 'Sembunyikan password',
                            icon: Icon(hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => hidden = !hidden))),
                    validator: (v) => (v ?? '').length < 8
                        ? 'Password minimal 8 karakter.'
                        : utf8.encode(v!).length > 72
                            ? 'Password terlalu panjang.'
                            : null),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(error!,
                          style: TextStyle(color: context.pal.danger))),
                const SizedBox(height: 20),
                FilledButton(
                    onPressed: busy ? null : save,
                    child: Text(busy ? 'Mendaftarkan…' : 'Daftarkan staf')),
              ])),
        ))),
      );
}

class _InviteStaff extends StatefulWidget {
  const _InviteStaff();
  @override
  State<_InviteStaff> createState() => _InviteStaffState();
}

class _InviteStaffState extends State<_InviteStaff> {
  String? token, error;
  bool busy = false;
  Future<void> invite(String role) async {
    setState(() {
      busy = true;
      token = null;
      error = null;
    });
    try {
      final value = await sb.rpc('invite_shop_staff', params: {'p_role': role});
      if (mounted) setState(() => token = value as String);
    } catch (e) {
      if (mounted) setState(() => error = errMsg(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Undang staf lewat kode'),
        children: [
          for (final role in ['Produksi', 'Kurir'])
            TextButton(
                onPressed: busy ? null : () => invite(role),
                child: Text('Buat undangan ${_roleName(role)}')),
          if (token != null)
            ListTile(
                title: SelectableText(token!),
                subtitle: const Text('Berlaku 7 hari untuk satu akun.'),
                trailing: IconButton(
                    tooltip: 'Salin kode',
                    icon: const Icon(Icons.copy),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: token!)))),
          if (error != null)
            Text(error!, style: TextStyle(color: context.pal.danger)),
        ],
      );
}
