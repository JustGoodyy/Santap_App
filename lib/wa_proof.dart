import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';

class WaProofScreen extends StatefulWidget {
  const WaProofScreen({super.key, required this.token});
  final String token;
  @override
  State<WaProofScreen> createState() => _WaProofState();
}

class _WaProofState extends State<WaProofScreen> {
  String state = 'loading', code = '';
  String? message;
  num total = 0;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<Map<String, dynamic>> _request([Uint8List? bytes]) async {
    final response = await sb.functions.invoke('wa-proof', headers: {
      'x-proof-token': widget.token,
      if (bytes != null) 'Content-Type': 'application/octet-stream',
    }, body: bytes);
    return Map<String, dynamic>.from(response.data as Map);
  }

  void _show(Map<String, dynamic> data) {
    if (!mounted) return;
    setState(() {
      state = data['state'];
      code = data['kode'] ?? '';
      total = data['total'] ?? 0;
      message = null;
    });
  }

  Future<void> _check() async {
    setState(() { busy = true; message = null; });
    try {
      _show(await _request());
    } catch (_) {
      if (mounted) setState(() => message = 'Status bukti belum dapat dimuat.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _upload() async {
    setState(() { busy = true; message = null; });
    try {
      final photo = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1800, imageQuality: 85);
      if (photo == null) return;
      if (await photo.length() > 4 * 1024 * 1024) {
        if (mounted) setState(() => message = 'Pilih foto berukuran paling besar 4 MB.');
        return;
      }
      final data = await _request(await photo.readAsBytes());
      _show(data['state'] == 'refresh' ? await _request() : data);
    } on FunctionException catch (e) {
      if (mounted) setState(() => message = e.details is Map ? e.details['error'] : 'Unggahan belum terkonfirmasi.');
    } catch (_) {
      if (mounted) setState(() => message = 'Unggahan belum terkonfirmasi. Periksa status sebelum mencoba lagi.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Santap · Bukti transfer'), automaticallyImplyLeading: false),
    body: SafeArea(child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
        if (code.isNotEmpty) Text('Pesanan $code', style: Theme.of(context).textTheme.titleLarge),
        if (code.isNotEmpty) Text('Total ${rp(total)}'),
        const SizedBox(height: 16),
        Text(switch (state) {
          'open' => 'Pilih foto bukti transfer dalam format JPG atau PNG, maksimal 4 MB.',
          'received' => 'Bukti diterima, menunggu verifikasi admin.',
          'closed' => 'Unggah bukti untuk pesanan ini sudah ditutup. Kirim CEK di WhatsApp untuk melihat status.',
          'invalid' => 'Tautan tidak berlaku. Kirim BUKTI diikuti kode pesanan ke WhatsApp Santap untuk meminta tautan baru.',
          _ => 'Memeriksa pesanan…',
        }),
        if (message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(message!)),
        const SizedBox(height: 16),
        if (busy) const LinearProgressIndicator()
        else ...[
          if (state == 'open') FilledButton(onPressed: _upload, child: const Text('Pilih dan unggah foto')),
          if (message != null) TextButton(onPressed: _check, child: const Text('Periksa kembali status')),
        ],
      ]),
    ))),
  );
}
