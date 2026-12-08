import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

final checkoutStoreP = FutureProvider.family<CheckoutStore, String>((ref, user) async =>
    CheckoutStore(await SharedPreferences.getInstance(), user));

class CheckoutStore extends ChangeNotifier {
  CheckoutStore(this._prefs, String user) : _key = 'santap.checkout.v1.$user' {
    final raw = _prefs.getString(_key);
    if (raw != null) _data = jsonDecode(raw) as Map<String, dynamic>;
  }

  final SharedPreferences _prefs;
  final String _key;
  Map<String, dynamic> _data = {};
  Future<void> _writes = Future.value();

  Map<String, dynamic>? get draft => _data['draft'] as Map<String, dynamic>?;
  Map<String, dynamic>? get pending => _data['pending'] as Map<String, dynamic>?;
  Map<String, dynamic>? get receipt => _data['receipt'] as Map<String, dynamic>?;

  Future<void> _save(Map<String, dynamic> next, {bool notify = true}) {
    _data = next;
    final encoded = jsonEncode(next);
    final write = _writes.then((_) async {
      final ok = next.isEmpty ? await _prefs.remove(_key) : await _prefs.setString(_key, encoded);
      if (!ok) throw StateError('Penyimpanan lokal gagal.');
    });
    _writes = write.catchError((Object _) {});
    if (notify) notifyListeners();
    return write;
  }

  Future<void> edit(Map<String, dynamic> value) {
    if (pending != null || receipt != null) return Future.value();
    return _save({'draft': value}, notify: false);
  }

  Future<Map<String, dynamic>> prepare(Map<String, dynamic> payload) async {
    final request = pending ?? {...payload, 'p_request_id': const Uuid().v4()};
    await _save({..._data, 'pending': request});
    return request;
  }

  Future<void> reject(String requestId) => pending?['p_request_id'] == requestId
      ? _save({'draft': draft}) : Future.value();

  Future<void> confirm(String requestId, Map<String, dynamic> saved) =>
      pending?['p_request_id'] == requestId ? _save({'receipt': saved}) : Future.value();

  Future<void> acknowledge() => _save({});
}
