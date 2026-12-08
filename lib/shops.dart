import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core.dart';
import 'buyer_email.dart';
import 'google_login.dart';
import 'shop_session.dart';
import 'shop_staff.dart';

final shopDirectoryP = FutureProvider.autoDispose<List<Shop>>((ref) async {
  final rows = await sb
      .from('catering_shops')
      .select('id,name,slug')
      .order('name')
      .order('slug');
  return rows.map(Shop.fromMap).toList();
});

class BuyerShopDirectory extends ConsumerStatefulWidget {
  const BuyerShopDirectory({super.key, required this.user});
  final String user;

  @override
  ConsumerState<BuyerShopDirectory> createState() => _BuyerShopDirectoryState();
}

class _BuyerShopDirectoryState extends ConsumerState<BuyerShopDirectory> {
  String? opening;

  Future<void> open(Shop shop) async {
    if (opening != null) return;
    if (shopSession.account == widget.user &&
        shopSession.active.id == shop.id) {
      await Navigator.maybePop(context);
      return;
    }
    setState(() => opening = shop.id);
    try {
      await shopSession.select(widget.user, shop);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), err: true);
    } finally {
      if (mounted) setState(() => opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      appBar: AppBar(title: const Text('Pilih toko katering'), actions: [
        if (isGoogleBuyer(sb.auth.currentUser))
          IconButton(tooltip: 'Pengaturan email', icon: const Icon(Icons.manage_accounts_outlined),
              onPressed: () => openEmailSettings(context)),
        if (!Navigator.canPop(context))
          IconButton(
              tooltip: 'Keluar',
              icon: const Icon(Icons.logout_rounded),
              onPressed: () async {
                if (await confirmDlg(context, 'Keluar dari akun ini?',
                    title: 'Keluar')) {
                  await sb.auth.signOut();
                }
              }),
      ]),
      body: SafeArea(
          child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ref.watch(shopDirectoryP).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    ErrorBox(e, onRetry: () => ref.invalidate(shopDirectoryP)),
                data: (shops) => RefreshIndicator(
                  onRefresh: () => ref.refresh(shopDirectoryP.future),
                  child: ListView(
                      padding: const EdgeInsets.all(16),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (shops.isEmpty)
                          const Empty('Belum ada toko katering',
                              icon: Icons.storefront_outlined)
                        else ...[
                          Text(
                              'Pilih toko untuk melihat menu dan ketentuan pemesanannya.',
                              style: Theme.of(context).textTheme.bodyMedium),
                          const SizedBox(height: 16),
                          for (final shop in shops)
                            ListTile(
                              leading: Icon(Icons.storefront_outlined,
                                  color: pal.brandText),
                              title: Text(shop.name),
                              subtitle: Text(shop.slug),
                              trailing: opening == shop.id
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.chevron_right),
                              onTap: opening == null ? () => open(shop) : null,
                            ),
                        ],
                      ]),
                ),
              ),
        ),
      )),
    );
  }
}

final shopMembershipsP = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) async => await sb
        .from('shop_staff')
        .select('role,catering_shops(id,name,slug)')
        .eq('user_id', sb.auth.currentUser!.id));

class ShopPicker extends ConsumerStatefulWidget {
  const ShopPicker({super.key, required this.isAdmin});
  final bool isAdmin;
  @override
  ConsumerState<ShopPicker> createState() => _ShopPickerState();
}

class _ShopPickerState extends ConsumerState<ShopPicker> {
  final slug = TextEditingController(),
      newSlug = TextEditingController(),
      name = TextEditingController(),
      token = TextEditingController();
  String get user => sb.auth.currentUser!.id;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    slug.dispose();
    newSlug.dispose();
    name.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> act(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) setState(() => error = errMsg(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> select(Shop shop) async {
    if (shop.id == shopSession.active.id) {
      Navigator.pop(context);
      return;
    }
    await shopSession.select(user, shop);
  }

  @override
  Widget build(BuildContext context) {
    final current = shopSession.active;
    return Scaffold(
        appBar: AppBar(title: const Text('Toko katering')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(current.name),
              subtitle: Text('Alamat toko: ${current.slug}'),
              trailing: IconButton(
                  tooltip: 'Salin alamat toko',
                  icon: const Icon(Icons.link),
                  onPressed: () async {
                    await Clipboard.setData(
                        ClipboardData(text: shopSession.shareText()));
                    if (context.mounted) toast(context, 'Alamat toko disalin.');
                  })),
          ref.watch(shopMembershipsP).when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) =>
                  ErrorBox(e, onRetry: () => ref.invalidate(shopMembershipsP)),
              data: (rows) {
                return Column(children: [
                  for (final row in rows)
                    if (row['catering_shops'] is Map &&
                        row['catering_shops']['id'] != current.id)
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(row['catering_shops']['name']),
                          subtitle: Text(row['role']),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: busy
                              ? null
                              : () => act(() =>
                                  select(Shop.fromMap(row['catering_shops']))))
                ]);
              }),
          const SectionTitle('Buka toko', icon: Icons.storefront_outlined),
          TextField(
              controller: slug,
              autocorrect: false,
              decoration: const InputDecoration(
                  labelText: 'Alamat singkat toko',
                  hintText: 'mis. dapur-ayu')),
          TextButton(
              onPressed: busy
                  ? null
                  : () => act(() async => select(await shopSession.lookup(
                      'slug', slug.text.trim().toLowerCase()))),
              child: const Text('Kunjungi toko')),
          const Divider(),
          ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Daftarkan usaha katering'),
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nama usaha')),
                const SizedBox(height: 8),
                TextField(
                    controller: newSlug,
                    autocorrect: false,
                    decoration: const InputDecoration(
                        labelText: 'Alamat singkat untuk pelanggan',
                        hintText: 'mis. dapur-ayu')),
                const SizedBox(height: 8),
                FilledButton(
                    onPressed: busy
                        ? null
                        : () => act(() async {
                              final address = newSlug.text.trim().toLowerCase();
                              if (name.text.trim().isEmpty ||
                                  !RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$')
                                      .hasMatch(address) ||
                                  address.length < 3) {
                                throw const FormatException(
                                    'Isi nama usaha dan alamat singkat toko di atas (minimal 3 karakter).');
                              }
                              final id = await sb.rpc('open_shop', params: {
                                'p_name': name.text.trim(),
                                'p_slug': address
                              });
                              await select(await shopSession.lookup('id', id));
                            }),
                    child: const Text('Buat toko')),
              ]),
          ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Gabung sebagai staf'),
              children: [
                TextField(
                    controller: token,
                    decoration: const InputDecoration(
                        labelText: 'Kode undangan dari pemilik')),
                TextButton(
                    onPressed: busy
                        ? null
                        : () => act(() async {
                              final id = await sb.rpc('accept_shop_invite',
                                  params: {'p_token': token.text.trim()});
                              await shopSession.select(
                                  user, await shopSession.lookup('id', id));
                            }),
                    child: const Text('Terima undangan')),
              ]),
          if (widget.isAdmin) const StaffSettingsLink(),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(error!, style: TextStyle(color: context.pal.danger)),
        ]));
  }
}
