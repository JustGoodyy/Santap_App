import 'dart:async';
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<bool> openLogin(GoTrueClient auth) async {
  if (!Platform.isWindows && !Platform.isLinux) {
    return auth.signInWithOAuth(OAuthProvider.google,
        redirectTo: 'id.santap.app://login-callback',
        authScreenLaunchMode: LaunchMode.externalApplication);
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 43827);
  const callback = 'http://127.0.0.1:43827/oauth/callback';
  try {
    final opened = await auth.signInWithOAuth(OAuthProvider.google,
        redirectTo: callback,
        authScreenLaunchMode: LaunchMode.externalApplication);
    if (!opened) return false;
    final done = Completer<bool>();
    server.listen((request) async {
      if (request.method != 'GET' ||
          request.uri.path != '/oauth/callback' ||
          done.isCompleted) {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      final uri = Uri.parse(callback).replace(query: request.uri.query);
      request.response.headers.contentType = ContentType.text;
      request.response.write('Kembali ke aplikasi Santap untuk melanjutkan.');
      await request.response.close();
      if (done.isCompleted) return;
      done.complete(auth.getSessionFromUrl(uri).then((_) => true));
    });
    return await done.future.timeout(const Duration(minutes: 3));
  } finally {
    await server.close(force: true);
  }
}
