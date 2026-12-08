import 'package:supabase_flutter/supabase_flutter.dart';

Future<bool> openLogin(GoTrueClient auth) {
  final current = Uri.base;
  final shop = current.queryParameters['toko'];
  final redirect = Uri.parse(current.origin).replace(
      path: current.path,
      queryParameters: shop == null ? null : {'toko': shop});
  return auth.signInWithOAuth(OAuthProvider.google,
      redirectTo: redirect.toString());
}
