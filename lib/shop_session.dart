import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const legacyShopId = '00000000-0000-4000-8000-000000000001';
const legacyShop = Shop(legacyShopId, 'Santap', 'santap');

String loginEmail(String input) {
  final id = input.trim().toLowerCase();
  final staff =
      RegExp(r'^([a-z0-9]+(?:-[a-z0-9]+)*)/([a-z0-9][a-z0-9_-]{2,19})$')
          .firstMatch(id);
  if (staff != null) return '${staff[2]}@${staff[1]}.staf.katering.app';
  return id.contains('@') ? id : '$id@katering.app';
}

class Shop {
  const Shop(this.id, this.name, this.slug);
  final String id, name, slug;
  factory Shop.fromMap(Map row) =>
      Shop(row['id'] as String, row['name'] as String, row['slug'] as String);
}

String checkoutAccountKey(String user, String shop) =>
    shop == legacyShopId ? user : '$user.$shop';

class ShopSession extends ChangeNotifier {
  Shop active = legacyShop;
  String? account;
  int generation = 0;
  bool _openedLink = false;

  String? get managedStaffShop {
    final details =
        Supabase.instance.client.auth.currentUser?.appMetadata['santap_staff'];
    return details is Map ? details['shop'] as String? : null;
  }

  Future<Shop> lookup(String field, String value) async {
    final row = await Supabase.instance.client
        .from('catering_shops')
        .select('id,name,slug')
        .eq(field, value)
        .maybeSingle();
    if (row == null) {
      throw StateError('Toko tidak ditemukan. Periksa alamat toko.');
    }
    return Shop.fromMap(row);
  }

  Future<void> restore(String user) async {
    final version = generation;
    final assigned = managedStaffShop;
    if (assigned != null) {
      final shop = await lookup('id', assigned);
      if (generation == version) await select(user, shop);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('santap.shop.$user');
    final newOwner = saved == null &&
        Supabase.instance.client.auth.currentUser
                ?.userMetadata?['account_type'] ==
            'owner';
    final incoming =
        _openedLink || newOwner ? null : Uri.base.queryParameters['toko'];
    Shop? selected;
    if (incoming != null && incoming.isNotEmpty) {
      selected = await lookup('slug', incoming);
    } else {
      final rows = await Supabase.instance.client
          .from('shop_staff')
          .select('role,catering_shops(id,name,slug)')
          .eq('user_id', user)
          .order('shop_id');
      final shops = [
        for (final role in ['Admin', 'Produksi', 'Kurir'])
          for (final row in rows)
            if (row['role'] == role && row['catering_shops'] is Map)
              Shop.fromMap(row['catering_shops']),
      ];
      if (shops.isEmpty) return;
      selected = shops.firstWhere((shop) => shop.slug == saved,
          orElse: () => shops.first);
    }
    if (version == generation) await select(user, selected);
  }

  Future<void> select(String user, Shop selected) async {
    final version = generation;
    final prefs = await SharedPreferences.getInstance();
    final client = Supabase.instance.client;
    if (client.auth.currentUser?.id != user || version != generation) return;
    if (managedStaffShop != null && managedStaffShop != selected.id) {
      throw StateError('Akun staf ini terikat ke toko asalnya.');
    }
    await prefs.setString('santap.shop.$user', selected.slug);
    if (client.auth.currentUser?.id != user || version != generation) return;
    client.headers = {...client.headers, 'x-santap-shop': selected.id};
    active = selected;
    account = user;
    _openedLink = true;
    generation++;
    notifyListeners();
  }

  void endSession() {
    final hadShop = account != null;
    final client = Supabase.instance.client;
    final headers = {...client.headers}..remove('x-santap-shop');
    client.headers = headers;
    active = legacyShop;
    account = null;
    generation++;
    if (hadShop) notifyListeners();
  }

  String shareText() {
    const configured = String.fromEnvironment('SANTAP_WEB_URL');
    final base = kIsWeb ? Uri.base : Uri.tryParse(configured);
    if (base == null ||
        !base.hasAuthority ||
        !['https', 'http'].contains(base.scheme)) {
      return active.slug;
    }
    return base
        .replace(queryParameters: {'toko': active.slug})
        .removeFragment()
        .toString();
  }
}

final shopSession = ShopSession();
