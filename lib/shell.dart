import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'config.dart';
import 'google_login.dart';
import 'buyer.dart';
import 'checkout_store.dart';
import 'dashboard.dart';
import 'workspace_layout.dart';
import 'analytics.dart';
import 'screens_admin.dart';
import 'screens_ops.dart';
import 'screens_settings.dart';
import 'shop_session.dart';
import 'shops.dart';
import 'order_revisions.dart' show unreadRevisionsP;

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final u = TextEditingController(), p = TextEditingController();
  bool busy = false, hide = true;
  String? err;
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat(reverse: true);
  }

  @override
  void dispose() { _anim.dispose(); u.dispose(); p.dispose(); super.dispose(); }

  Future<void> submit({bool google = false}) async {
    if (busy) return;
    setState(() { busy = true; err = null; });
    try {
      if (google) {
        if (!await openGoogleLogin()) err = 'Browser untuk login Google belum bisa dibuka.';
      } else {
        await sb.auth.signInWithPassword(email: loginEmail(u.text), password: p.text);
      }
    } on AuthRetryableFetchException {
      err = 'Layanan login belum bisa dihubungi. Coba lagi setelah tersambung.';
    } on AuthException catch (e) {
      err = switch (e.code) {
        'google_disabled' => 'Login Google belum diaktifkan untuk Santap. Kamu masih bisa masuk dengan email dan password.',
        'invalid_credentials' => 'Username atau password salah.',
        'email_not_confirmed' => 'Konfirmasi email akunmu sebelum masuk.',
        'over_request_rate_limit' => 'Terlalu banyak percobaan. Tunggu sebentar sebelum masuk lagi.',
        _ => 'Layanan login belum bisa memproses permintaan. Coba lagi.',
      };
    } on TimeoutException {
      err = 'Waktu login Google habis. Coba lagi.';
    } catch (_) {
      err = 'Tidak dapat terhubung. Periksa koneksi Anda.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final local = const {'localhost', '127.0.0.1', '::1'}.contains(Uri.parse(supabaseUrl).host);
    return Scaffold(
      body: AnimatedBuilder(
        animation: _anim,
        builder: (_, __) => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color.lerp(pal.grad[0], pal.gradAlt[0], _anim.value)!,
                Color.lerp(pal.grad[1], pal.gradAlt[1], _anim.value)!,
                Color.lerp(pal.grad[2], pal.gradAlt[2], _anim.value)!,
              ],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
          ),
          child: Stack(children: [
            // decorative floating shapes
            Positioned(top: -60, right: -40, child: _shape(200, .10)),
            Positioned(bottom: 120, left: -70, child: _shape(220, .08)),
            Positioned(top: 160, right: 40, child: _shape(80, .06)),
            Positioned(bottom: 260, left: 30, child: _shape(50, .12)),
            // leaf decoration
            Positioned(top: 80, left: -10, child: _leaf(.06)),
            Positioned(bottom: 50, right: 20, child: _leaf(.08)),
            SafeArea(
              child: Stack(children: [
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      // Logo
                      Container(
                        width: 80, height: 80,
                        decoration: BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .15), blurRadius: 30, offset: const Offset(0, 10))],
                        ),
                        child: const Center(child: Text('🍱', style: TextStyle(fontSize: 40))),
                      ),
                      const SizedBox(height: 14),
                      const Text('Santap', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.5)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
                        child: const Text('Katering untuk acara keluarga, kantor, dan komunitas', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      const SizedBox(height: 28),
                      Container(
                        constraints: const BoxConstraints(maxWidth: 420),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: pal.surface,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .12), blurRadius: 40, offset: const Offset(0, 16))],
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Masuk', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(local ? 'Versi uji lokal' : 'Versi online', style: TextStyle(color: pal.muted, fontSize: 13)),
                          const SizedBox(height: 20),
                          TextField(controller: u, autocorrect: false, textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: 'Username atau email',
                                prefixIcon: Icon(Icons.person_outline, color: pal.brand.withValues(alpha: .8)),
                              )),
                          const SizedBox(height: 14),
                          TextField(
                            controller: p, obscureText: hide, onSubmitted: (_) => submit(),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: Icon(Icons.lock_outline, color: pal.brand.withValues(alpha: .8)),
                              suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off : Icons.visibility, color: pal.muted),
                                  onPressed: () => setState(() => hide = !hide)),
                            ),
                          ),
                          if (err != null) Padding(padding: const EdgeInsets.only(top: 12),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(color: pal.dangerSoft, borderRadius: BorderRadius.circular(12)),
                                child: Row(children: [
                                  Icon(Icons.error_outline_rounded, size: 18, color: pal.danger),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(err!, style: TextStyle(color: pal.danger, fontWeight: FontWeight.w600, fontSize: 13))),
                                ]),
                              )),
                          const SizedBox(height: 20),
                          SizedBox(width: double.infinity, height: 50,
                              child: FilledButton(
                                onPressed: busy ? null : submit,
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: busy
                                    ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: pal.onBrand))
                                    : const Text('Masuk', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                              )),
                          const SizedBox(height: 10),
                          SizedBox(width: double.infinity, child: OutlinedButton(
                            onPressed: busy ? null : () => submit(google: true),
                            child: const Text('Lanjutkan dengan Google'),
                          )),
                          Center(child: TextButton(
                            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                            child: RichText(text: TextSpan(
                              style: TextStyle(color: pal.muted, fontSize: 13),
                              children: [
                                const TextSpan(text: 'Belum punya akun? '),
                                TextSpan(text: 'Daftar', style: TextStyle(color: pal.brand, fontWeight: FontWeight.w700)),
                              ],
                            )),
                          )),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const Positioned(top: 4, right: 4, child: ThemeMenu()),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _shape(double s, double o) =>
      Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: o)));

  Widget _leaf(double o) => Transform.rotate(
    angle: 0.5,
    child: Icon(Icons.eco_rounded, size: 50, color: Colors.white.withValues(alpha: o)),
  );
}

typedef _Tab = ({String t, IconData i, IconData a, Widget w});

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> {
  int idx = 0;
  Timer? timer;
  RealtimeChannel? ch;

  @override
  void initState() {
    super.initState();
    // Admin: realtime tabel orders. Produksi/Kurir: refresh berkala (data lewat RPC).
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) { refreshAll(ref); ref.invalidate(unreadRevisionsP); }
    });
    ch = sb.channel('orders-live-${shopSession.active.id}')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'orders',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'shop_id', value:shopSession.active.id),
            callback: (_) { if (mounted) refreshAll(ref); })
        .subscribe();
  }

  @override
  void dispose() {
    timer?.cancel();
    if (ch != null) sb.removeChannel(ch!);
    super.dispose();
  }

  void openOrders(String filter) {
    ref.read(orderFilterP.notifier).state = filter;
    setState(() => idx = 1);
  }

  void chooseBuyerShop() {
    final user = sb.auth.currentUser!.id;
    Navigator.push(context, MaterialPageRoute(builder: (_) => BuyerShopDirectory(user: user)));
  }

  Future<void> openBuyerForm() async {
    final user = sb.auth.currentUser!.id;
    final store = await ref.read(checkoutStoreP(checkoutAccountKey(user,shopSession.active.id)).future);
    if (store.receipt != null) await store.acknowledge();
    if (mounted && sb.auth.currentUser?.id == user) setState(() => idx = 1);
  }

  @override
  Widget build(BuildContext context) {
    final prof = ref.watch(profileP);
    return prof.when(
      loading: () => const Scaffold(body: SkeletonList(count: 6)),
      error: (e, _) => Scaffold(body: ErrorBox(e, onRetry: () => ref.invalidate(profileP))),
      data: (me) {
        final pal = context.pal;
        final role = me['role'] as String;
        final nama = (me['username'] ?? '') as String;
        final List<_Tab> tabs = switch (role) {
          'Admin' => [
              (t: 'Dashboard', i: Icons.space_dashboard_outlined, a: Icons.space_dashboard, w: DashboardScreen(onOpenOrders: openOrders)),
              (t: 'Pesanan', i: Icons.receipt_long_outlined, a: Icons.receipt_long, w: const AdminOrders()),
              (t: 'Kapasitas', i: Icons.calendar_month_outlined, a: Icons.calendar_month, w: const CapacityCalendar()),
              (t: 'Menu', i: Icons.restaurant_menu_outlined, a: Icons.restaurant_menu, w: const MenuAdmin()),
              (t: 'WhatsApp', i: Icons.chat_outlined, a: Icons.chat, w: const WaLog()),
            ],
          'Buyer' => [
              (t: 'Menu', i: Icons.restaurant_menu_outlined, a: Icons.restaurant_menu, w: BuyerCatalog(onOrder: openBuyerForm, onChangeShop: chooseBuyerShop)),
              (t: 'Pesan', i: Icons.shopping_bag_outlined, a: Icons.shopping_bag, w: BuyerOrderForm(onDone: () => setState(() => idx = 2))),
              (t: 'Riwayat', i: Icons.history_outlined, a: Icons.history, w: BuyerHistory(onReorder: openBuyerForm, onOrder: openBuyerForm)),
              (t: 'Akun', i: Icons.person_outline, a: Icons.person, w: const BuyerAccount()),
            ],
          'Produksi' => [(t: 'Dapur', i: Icons.soup_kitchen_outlined, a: Icons.soup_kitchen, w: const ProduksiScreen())],
          _ => [(t: 'Pengantaran', i: Icons.delivery_dining_outlined, a: Icons.delivery_dining, w: const KurirScreen())],
        };
        final layout = context.dependOnInheritedWidgetOfExactType<WorkspaceLayout>();
        if (layout != null && MediaQuery.sizeOf(context).width >= 850) {
          if (role == 'Admin') {
            tabs.addAll([
              (t:'Produksi', i:Icons.soup_kitchen_outlined,a:Icons.soup_kitchen,w:const RekapView()),
              (t:'Analitik', i:Icons.analytics_outlined,a:Icons.analytics,w:const AnalyticsScreen()),
            ]);
          }
          if (idx >= tabs.length) idx = 0;
          final content = role == 'Buyer' && tabs[idx].w is! BuyerAccount
              ? ref.watch(settingsP).when(data: (_) => tabs[idx].w, loading: () => const SkeletonList(), error: (e,_) => ErrorBox(e,onRetry:()=>ref.invalidate(settingsP)))
              : tabs[idx].w;
          return layout.builder(context,tabs,idx,(i)=>setState(()=>idx=i),content,[
            if (role=='Admin' && idx==1) FilledButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const CreateOrderScreen())),icon:const Icon(Icons.add),label:const Text('Pesanan baru')),
            if (shopSession.managedStaffShop==null) IconButton(tooltip:'Pilih toko',icon:const Icon(Icons.storefront_outlined),onPressed:role=='Buyer'?chooseBuyerShop:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ShopPicker(isAdmin:role=='Admin')))),
            if (role=='Admin') IconButton(tooltip:'Pengaturan',icon:const Icon(Icons.settings_outlined),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const AdminSettings()))),
            const ThemeMenu(),
            IconButton(tooltip:'Keluar',icon:const Icon(Icons.logout),onPressed:() async {if(await confirmDlg(context,'Keluar dari akun ini?',title:'Keluar')) await sb.auth.signOut();}),
          ],role);
        }
        if (idx >= tabs.length) idx = 0;
        return Scaffold(
          body: Column(children: [
            // ===== custom header =====
            Container(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: pal.grad, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                boxShadow: [BoxShadow(color: pal.brand.withValues(alpha: .18), blurRadius: 16, offset: const Offset(0, 5))],
              ),
              child: SafeArea(
                bottom: false,
                child: Row(children: [
                  UserAvatar(name: nama, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Halo, $nama 👋', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 17.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('${shopSession.active.name} · $role', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  if (shopSession.managedStaffShop == null) IconButton(tooltip: role == 'Buyer' ? 'Ganti toko' : 'Pilih atau kelola toko',
                    icon: const Icon(Icons.storefront_outlined, color: Colors.white),
                    onPressed: role == 'Buyer' ? chooseBuyerShop : () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => ShopPicker(isAdmin: role == 'Admin')))),
                  if (role == 'Admin')
                    IconButton(
                      tooltip: 'Pengaturan',
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                        child: const Icon(Icons.settings_rounded, color: Colors.white, size: 20),
                      ),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSettings())),
                    ),
                  const ThemeMenu(),
                  IconButton(
                    tooltip: 'Keluar',
                    icon: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.logout_rounded, color: Colors.white, size: 20),
                    ),
                    onPressed: () async { if (await confirmDlg(context, 'Keluar dari akun ini?', title: 'Keluar')) await sb.auth.signOut(); },
                  ),
                ]),
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: Tween(begin: const Offset(0, .015), end: Offset.zero).animate(anim), child: child),
                ),
                child: KeyedSubtree(key: ValueKey(idx), child: role == 'Buyer' && tabs[idx].w is! BuyerAccount
                    ? ref.watch(settingsP).when(
                        data: (_) => tabs[idx].w,
                        loading: () => const SkeletonList(count: 3),
                        error: (e, _) => ErrorBox(e, onRetry: () => ref.invalidate(settingsP)))
                    : tabs[idx].w),
              ),
            ),
          ]),
          floatingActionButton: role == 'Admin' && idx == 1
              ? FloatingActionButton.extended(
                  backgroundColor: kPri, foregroundColor: Colors.white,
                  elevation: 4,
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateOrderScreen())),
                  icon: const Icon(Icons.add_rounded), label: const Text('Pesanan Baru'))
              : null,
          bottomNavigationBar: tabs.length < 2
              ? null
              : _CustomBottomNav(
                  selectedIndex: idx,
                  onTap: (i) => setState(() => idx = i),
                  items: [for (final t in tabs) (icon: t.i, activeIcon: t.a, label: t.t)],
                ),
        );
      },
    );
  }
}

// ===== custom floating bottom nav =====
class _CustomBottomNav extends StatelessWidget {
  const _CustomBottomNav({required this.selectedIndex, required this.onTap, required this.items});
  final int selectedIndex;
  final ValueChanged<int> onTap;
  final List<({IconData icon, IconData activeIcon, String label})> items;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: pal.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: pal.line.withValues(alpha: .6)),
          boxShadow: [
            BoxShadow(color: (pal.dark ? Colors.black : kPri).withValues(alpha: pal.dark ? .3 : .08), blurRadius: 24, offset: const Offset(0, -4)),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < items.length; i++)
              _NavItem(
                icon: items[i].icon,
                activeIcon: items[i].activeIcon,
                label: items[i].label,
                selected: selectedIndex == i,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap(i);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.activeIcon, required this.label, required this.selected, required this.onTap});
  final IconData icon, activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final sel = pal.brandText;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? pal.brand.withValues(alpha: pal.dark ? .16 : .1) : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                selected ? activeIcon : icon,
                key: ValueKey(selected),
                color: selected ? sel : pal.muted,
                size: 22,
              ),
            ),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(
              fontSize: 10.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? sel : pal.muted,
            ), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }
}
