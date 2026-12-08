import 'package:flutter_test/flutter_test.dart';
import 'package:katering_app/checkout_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('draf dipulihkan per akun dan perubahan terakhir disimpan', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = CheckoutStore(prefs, 'a');
    final draft = {
      'nama': 'Ani', 'alamat': 'Jl. Padi', 'date': '2027-05-01', 'hour': 11, 'minute': 30,
      'items': [{'id': 2, 'qty': '60'}], 'notes': ['Sambal terpisah'],
    };
    await Future.wait([store.edit({'nama': 'A'}), store.edit(draft)]);
    expect(CheckoutStore(prefs, 'a').draft, draft);
    expect(CheckoutStore(prefs, 'b').draft, isNull);
  });

  test('setelah respons hilang, kirim ulang menggunakan isi dan nomor semula', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = CheckoutStore(prefs, 'a');
    await store.edit({'nama': 'Ani'});
    final first = await store.prepare({'p_nama': 'Ani'});
    final restored = CheckoutStore(prefs, 'a');
    await restored.edit({'nama': 'Budi'});
    expect(await restored.prepare({'p_nama': 'Budi'}), first);
    final receipt = {'kode': 'ORD-1', 'total': 100, 'tgl': '2027-05-01'};
    await restored.confirm(first['p_request_id'], receipt);
    final done = CheckoutStore(prefs, 'a');
    expect(done.receipt, receipt);
    expect(done.pending, isNull);
    expect(done.draft, isNull);
    await done.acknowledge();
    expect(CheckoutStore(prefs, 'a').receipt, isNull);
    expect((await done.prepare({'p_nama': 'Ani'}))['p_request_id'], isNot(first['p_request_id']));
  });

  test('penolakan aturan membuka draf untuk diperbaiki', () async {
    final store = CheckoutStore(await SharedPreferences.getInstance(), 'a');
    await store.edit({'nama': 'Ani'});
    final req = await store.prepare({'p_nama': 'Ani'});
    await store.reject(req['p_request_id']);
    expect(store.draft, {'nama': 'Ani'});
    expect(store.pending, isNull);
  });
}
