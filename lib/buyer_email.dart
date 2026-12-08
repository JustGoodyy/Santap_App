import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';

final buyerEmailStatusP =
    FutureProvider.autoDispose.family<String, String>((ref, userId) async {
  final result = await sb.rpc('buyer_email_status');
  if (!['pending', 'verified', 'not_required'].contains(result) ||
      sb.auth.currentUser?.id != userId) {
    throw StateError('Status email belum dapat diperiksa.');
  }
  return result as String;
});

Future<void> openEmailSettings(BuildContext context) => Navigator.of(context)
    .push<void>(MaterialPageRoute(builder: (_) => const BuyerEmailSettings()));

class BuyerEmailSettings extends ConsumerStatefulWidget {
  const BuyerEmailSettings({super.key});

  @override
  ConsumerState<BuyerEmailSettings> createState() => _BuyerEmailSettingsState();
}

class _BuyerEmailSettingsState extends ConsumerState<BuyerEmailSettings> {
  final proof = TextEditingController();
  bool busy = false;
  bool sent = false;
  String? feedback;

  @override
  void dispose() {
    proof.dispose();
    super.dispose();
  }

  Future<void> request(String action) async {
    final user = sb.auth.currentUser;
    if (busy || user == null) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      final response = await sb.functions.invoke('buyer-email', body: {
        'action': action,
        if (action == 'confirm') 'proof': proof.text.trim(),
      });
      if (!mounted || sb.auth.currentUser?.id != user.id) return;
      if (action == 'send') {
        sent = true;
      } else {
        proof.clear();
      }
      feedback = response.data['message'] as String;
      ref.invalidate(buyerEmailStatusP(user.id));
    } on FunctionException catch (e) {
      feedback = e.details is Map ? e.details['message'] as String? : null;
      feedback ??= 'Verifikasi belum berhasil. Coba lagi.';
    } catch (_) {
      feedback = 'Layanan verifikasi belum bisa dihubungi. Periksa koneksimu.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = sb.auth.currentUser;
    return Scaffold(
        appBar: AppBar(title: const Text('Verifikasi email')),
        body: user == null
            ? const Center(child: Text('Masuk kembali ke Santap.'))
            : ref.watch(buyerEmailStatusP(user.id)).when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => ErrorBox(e,
                      onRetry: () =>
                          ref.invalidate(buyerEmailStatusP(user.id))),
                  data: (status) =>
                      ListView(padding: const EdgeInsets.all(20), children: [
                    Text(user.email ?? '',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (status == 'verified')
                      const Text(
                          'Email terverifikasi. Kamu bisa memesan di semua toko Santap.')
                    else if (status == 'not_required')
                      const Text('Akun ini sudah bisa memesan.')
                    else ...[
                      const Text(
                          'Verifikasi alamat ini sekali sebelum membuat pesanan pertama.'),
                      const SizedBox(height: 16),
                      if (sent) ...[
                        TextField(
                            controller: proof,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                                labelText: 'Kode dari email'),
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode]),
                        const SizedBox(height: 12),
                        FilledButton(
                            onPressed: busy ? null : () => request('confirm'),
                            child: const Text('Verifikasi email')),
                        TextButton(
                            onPressed: busy ? null : () => request('send'),
                            child: const Text('Kirim ulang email')),
                      ] else ...[
                        FilledButton(
                            onPressed: busy ? null : () => request('send'),
                            child: const Text('Kirim email verifikasi')),
                        TextButton(
                            onPressed:
                                busy ? null : () => setState(() => sent = true),
                            child: const Text('Saya sudah punya kode')),
                      ],
                      if (busy) const LinearProgressIndicator(),
                      if (feedback != null)
                        Semantics(liveRegion: true, child: Text(feedback!)),
                    ],
                  ]),
                ));
  }
}
