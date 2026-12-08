import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'core.dart';
import 'shell.dart';
import 'wa_proof.dart';
import 'shop_session.dart';
import 'shops.dart';
import 'workspace_layout.dart';

Future<void> main() => startSantap();

Future<void> startSantap({Widget Function(Widget)? layout}) async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublishableKey);
  runApp(ListenableBuilder(listenable: shopSession, builder: (_, __) =>
    ProviderScope(key: ValueKey(shopSession.generation), child: layout?.call(const App()) ?? const App())));
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final pal = dark ? kDark : kLight;
  final brand = pal.brand;
  final scheme = ColorScheme.fromSeed(seedColor: kPri, brightness: b).copyWith(
    primary: brand,
    surface: pal.surface,
    error: pal.danger,
  );
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: pal.line));
  final base = ThemeData(brightness: b);
  final text = GoogleFonts.plusJakartaSansTextTheme(base.textTheme);
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: pal.bg,
    splashColor: brand.withValues(alpha: .08),
    highlightColor: brand.withValues(alpha: .06),
    textTheme: text.copyWith(
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 20),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 14.5, height: 1.4),
      bodySmall: text.bodySmall?.copyWith(fontSize: 12.5, color: pal.muted),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: pal.surface, border: border, enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: brand, width: 1.6)),
      errorBorder: border.copyWith(borderSide: BorderSide(color: pal.danger)),
      focusedErrorBorder: border.copyWith(borderSide: BorderSide(color: pal.danger, width: 1.6)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: TextStyle(color: pal.muted),
      floatingLabelStyle: TextStyle(color: brand, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: pal.muted),
      prefixIconColor: pal.muted,
      suffixIconColor: pal.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: brand, foregroundColor: pal.onBrand,
        disabledBackgroundColor: pal.line, disabledForegroundColor: pal.muted,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: brand,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: BorderSide(color: pal.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: brand,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: pal.muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: pal.surface, indicatorColor: pal.soft),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: pal.bg,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: pal.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: pal.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: pal.ink),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: pal.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: pal.ink),
    ),
    chipTheme: ChipThemeData(
      selectedColor: pal.soft,
      backgroundColor: pal.surface,
      side: BorderSide(color: pal.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.muted),
      secondaryLabelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.brandText),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        side: BorderSide(color: pal.line),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentTextStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: Colors.white),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: brand, linearTrackColor: pal.line),
    dividerTheme: DividerThemeData(color: pal.line, thickness: 1),
  );
}

class App extends ConsumerWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        title: 'Santap',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ref.watch(themeP),
        home: const AuthGate(),
        onGenerateRoute: (settings) {
          if (settings.name == '/masuk' && context.dependOnInheritedWidgetOfExactType<WorkspaceLayout>()?.landing != null) {
            return MaterialPageRoute(settings: settings, builder: (_) => const AuthGate(login: true));
          }
          final path = Uri.tryParse(settings.name ?? '')?.pathSegments;
          if (path == null || path.length != 2 || path.first != 'bukti') return null;
          return MaterialPageRoute(settings: settings, builder: (_) => WaProofScreen(token: path.last));
        },
      );
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.login = false});
  final bool login;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final authChanges = sb.auth.onAuthStateChange.map((state) {
    if (state.event == AuthChangeEvent.signedOut) shopSession.endSession();
    return state;
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: authChanges,
        builder: (_, __) {
          final user = sb.auth.currentUser?.id;
          if (user == null) {
            final landing = context.dependOnInheritedWidgetOfExactType<WorkspaceLayout>()?.landing;
            if (landing == null || Uri.base.queryParameters.containsKey('toko')) return const LoginScreen();
            if (!widget.login) return landing(context);
            return Stack(children: [
              const LoginScreen(),
              Positioned(top: 8, left: 8, child: SafeArea(child: IconButton.filledTonal(
                tooltip: 'Kembali ke beranda', icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pushReplacementNamed(context, '/'),
              ))),
            ]);
          }
          if (shopSession.account == user) return const Shell();
          return _OpenShop(key: ValueKey(user), user: user);
        },
      );
}

class _OpenShop extends StatefulWidget {
  const _OpenShop({super.key, required this.user});
  final String user;
  @override
  State<_OpenShop> createState() => _OpenShopState();
}

class _OpenShopState extends State<_OpenShop> {
  late Future<void> pending = shopSession.restore(widget.user);
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(future: pending, builder: (_, result) {
    if (result.connectionState != ConnectionState.done) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!result.hasError) return BuyerShopDirectory(user: widget.user);
    return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(
        result.error is PostgrestException && (result.error as PostgrestException).code == 'PGRST205'
            ? 'Akun berhasil masuk. Data toko belum tersedia di server ini.'
            : errMsg(result.error!), textAlign: TextAlign.center)),
      TextButton(onPressed: () => setState(() => pending = shopSession.restore(widget.user)), child: const Text('Coba lagi')),
      if (shopSession.managedStaffShop == null)
        TextButton(onPressed: () => setState(() => pending = Future<void>.value()), child: const Text('Pilih toko lain')),
      TextButton(onPressed: () => sb.auth.signOut(), child: const Text('Kembali ke login')),
    ])));
  });
}
