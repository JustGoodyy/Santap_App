import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core.dart';

final revisionHistoryP = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) async => await sb
        .from('order_revisions')
        .select(
            'id,state,before_items,after_items,before_total,after_total,read_at')
        .eq('order_id', id)
        .order('created_at', ascending: false));
final unreadRevisionsP = FutureProvider.autoDispose<Set<String>>((ref) async {
  final rows = (await sb.rpc('kitchen_order_revisions') as List).cast<Map>();
  return rows.map((row) => row['order_id'] as String).toSet();
});
final kitchenHistoryP = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) async {
  final rows = await sb.rpc('kitchen_order_revisions', params: {'p_order': id});
  return (rows as List).cast<Map<String, dynamic>>();
});

List<String> revisionChanges(List before, List after) {
  final old = {for (final i in before) i['menu_id']: i};
  final next = {for (final i in after) i['menu_id']: i};
  final changes = <String>[];
  for (final id in {...old.keys, ...next.keys}) {
    final a = old[id]?['qty'] as int? ?? 0, b = next[id]?['qty'] as int? ?? 0;
    if (a != b) {
      changes.add(
          '${next[id]?['menu_nama'] ?? old[id]['menu_nama']}: $a → $b porsi (${b > a ? '+' : ''}${b - a})');
    }
  }
  return changes;
}

Widget revisionButton(BuildContext context, Order order, String role,
        {bool unread = false}) =>
    OutlinedButton.icon(
        onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => RevisionScreen(order: order, role: role))),
        icon: Icon(unread
            ? Icons.mark_email_unread_outlined
            : Icons.edit_note_outlined),
        label: Text(unread ? 'Revisi baru dari pelanggan' : 'Revisi pesanan'));

class RevisionScreen extends ConsumerStatefulWidget {
  const RevisionScreen({super.key, required this.order, required this.role});
  final Order order;
  final String role;
  @override
  ConsumerState<RevisionScreen> createState() => _RevisionState();
}

class _RevisionState extends ConsumerState<RevisionScreen> {
  bool busy = false;
  String? error;
  Future<void> apply(String rpcName, Map<String, dynamic> params) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await sb.rpc(rpcName, params: params);
      if (!mounted) return;
      ref.invalidate(revisionHistoryP(widget.order.id));
      ref.invalidate(kitchenHistoryP(widget.order.id));
      ref.invalidate(unreadRevisionsP);
      refreshAll(ref);
    } catch (e) {
      if (mounted) setState(() => error = errMsg(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(List existing) async {
    final menus = await ref.read(menusP.future);
    if (!mounted) return;
    final items = await showDialog<List<Map<String, int>>>(
        context: context,
        builder: (_) => _QuantityDialog(menus: menus, existing: existing));
    if (items != null && mounted) {
      await apply('request_order_revision',
          {'p_id': widget.order.id, 'p_items': items});
    }
  }

  Future<void> decide(Map r, bool approve) async {
    final difference = (r['after_total'] - r['before_total']) as int;
    final settlement = approve &&
        difference != 0 &&
        widget.order.status == 'Pesanan Dikonfirmasi';
    final prompt = settlement
        ? 'Apakah ${difference > 0 ? 'tambahan pembayaran' : 'pengembalian dana'} sebesar ${rp(difference.abs())} sudah diselesaikan dengan pelanggan?'
        : approve
            ? 'Gunakan rincian baru untuk pesanan dan rekap dapur?'
            : 'Tolak permintaan revisi ini?';
    if (await confirmDlg(context, prompt,
            title: approve ? 'Setujui revisi' : 'Tolak revisi') &&
        mounted) {
      await apply('decide_order_revision', {
        'p_revision': r['id'],
        'p_approve': approve,
        'p_settled': settlement
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final provider = widget.role == 'Produksi'
        ? kitchenHistoryP(order.id)
        : revisionHistoryP(order.id);
    final history = ref.watch(provider);
    return Scaffold(
        appBar: AppBar(title: Text('Revisi ${order.kode}')),
        body: history.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) =>
                ErrorBox(e, onRetry: () => ref.invalidate(provider)),
            data: (rows) {
              final approved = rows.where((r) => r['state'] == 'approved');
              final current = approved.isNotEmpty
                  ? approved.first['after_items'] as List
                  : [
                      for (var i = 0;
                          i < order.menuIds.length && i < order.items.length;
                          i++)
                        {
                          'menu_id': order.menuIds[i],
                          'menu_nama': order.items[i].$1,
                          'qty': order.items[i].$2
                        }
                    ];
              final canRequest = widget.role != 'Produksi' &&
                  ['Menunggu Pembayaran', 'Pesanan Dikonfirmasi']
                      .contains(order.status) &&
                  daysTo(order.tgl) >= ref.watch(rulesP).batasRevisi &&
                  !rows.any((r) => r['state'] == 'pending');
              return RefreshIndicator(
                  onRefresh: () => ref.refresh(provider.future),
                  child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (canRequest)
                          FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      try {
                                        await edit(current);
                                      } catch (e) {
                                        if (mounted) {
                                          setState(() => error = errMsg(e));
                                        }
                                      }
                                    },
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text(
                                  'Ajukan perubahan porsi atau menu')),
                        if (rows.isEmpty)
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text('Belum ada permintaan revisi.')),
                        if (error != null)
                          Text(error!,
                              style: TextStyle(color: context.pal.danger)),
                        for (final r in rows)
                          Card(
                              child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            switch (r['state']) {
                                              'pending' =>
                                                'Menunggu persetujuan',
                                              'approved' => 'Revisi disetujui',
                                              _ => 'Revisi ditolak'
                                            },
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium),
                                        for (final line in revisionChanges(
                                            r['before_items'],
                                            r['after_items']))
                                          Text(line),
                                        if (widget.role != 'Produksi')
                                          Text(
                                              'Total ${rp(r['before_total'])} → ${rp(r['after_total'])}'),
                                        if (r['state'] == 'pending' &&
                                            widget.role == 'Admin')
                                          Wrap(spacing: 8, children: [
                                            FilledButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => decide(r, true),
                                                child: const Text('Setujui')),
                                            TextButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => decide(r, false),
                                                child: const Text('Tolak'))
                                          ]),
                                        if (r['state'] == 'approved' &&
                                            r['read_at'] != null)
                                          const Text('Sudah dibaca dapur'),
                                        if (r['state'] == 'approved' &&
                                            r['read_at'] == null)
                                          if (widget.role == 'Produksi' ||
                                              widget.role == 'Admin')
                                            TextButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => apply(
                                                            'acknowledge_order_revision',
                                                            {
                                                              'p_revision':
                                                                  r['id']
                                                            }),
                                                child: const Text(
                                                    'Tandai dibaca dapur'))
                                          else
                                            const Text('Menunggu dibaca dapur'),
                                      ]))),
                      ]));
            }));
  }
}

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({required this.menus, required this.existing});
  final List<Map<String, dynamic>> menus;
  final List existing;
  @override
  State<_QuantityDialog> createState() => _QuantityState();
}

class _QuantityState extends State<_QuantityDialog> {
  late final names = <int, String>{
    for (final m in widget.menus) m['id']: m['nama'],
    for (final i in widget.existing) i['menu_id']: i['menu_nama']
  };
  late final qty = {
    for (final id in names.keys)
      id: TextEditingController(
          text:
              '${widget.existing.where((i) => i['menu_id'] == id).fold<int>(0, (sum, i) => sum + (i['qty'] as int))}')
  };
  @override
  void dispose() {
    for (final c in qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Jumlah akhir per menu'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final e in qty.entries)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                      controller: e.value,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                          labelText: names[e.key], suffixText: 'porsi')))
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Batal')),
            FilledButton(
                onPressed: () => Navigator.pop(context, [
                      for (final e in qty.entries)
                        if ((int.tryParse(e.value.text) ?? 0) > 0)
                          {'menu_id': e.key, 'qty': int.parse(e.value.text)}
                    ]),
                child: const Text('Ajukan revisi'))
          ]);
}
