import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'core.dart';
import 'google_login_web.dart' if (dart.library.io) 'google_login_native.dart'
    as platform;

Future<bool> openGoogleLogin() async {
  final response = await http.get(Uri.parse('$supabaseUrl/auth/v1/settings'),
      headers: {
        'apikey': supabasePublishableKey
      }).timeout(const Duration(seconds: 12));
  if (response.statusCode == 200 &&
      jsonDecode(response.body)['external']?['google'] == false) {
    throw const AuthException('Login Google belum diaktifkan untuk Santap.',
        code: 'google_disabled');
  }
  return platform.openLogin(sb.auth);
}

bool isGoogleBuyer(User? user) =>
    user?.appMetadata['provider'] == 'google' ||
    (user?.appMetadata['providers'] as List?)?.contains('google') == true;
