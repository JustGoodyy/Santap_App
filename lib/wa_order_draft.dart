import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core.dart';
import 'shop_session.dart';

class WaDraftScreen extends StatefulWidget {
  const WaDraftScreen({super.key, this.original = ''});
  final String original;
  @override
  State<WaDraftScreen> createState() => _WaDraftScreenState();
}

class _WaDraftScreenState extends State<WaDraftScreen> {
  late final excerpt = TextEditingController(text:widget.original);
  bool busy = false;
  String? error;

  @override
  void dispose() {
    excerpt.dispose();
    super.dispose();
  }

  Future<void> extract() async {
    if (busy || excerpt.text.trim().isEmpty) return;
    setState(() { busy = true; error = null; });
    try {
      final response = await sb.functions.invoke('wa-order-draft',
        headers: {'x-santap-shop': shopSession.active.id},
        body: {'text': excerpt.text.trim()});
      if (mounted) Navigator.pop(context, {...Map<String,dynamic>.from(response.data as Map), 'source':excerpt.text});
    } on FunctionException catch (e) {
      error = e.details is Map ? e.details['error']?.toString() : null;
      error ??= 'Draf belum bisa dibuat. Coba lagi.';
    } catch (_) {
      error = 'Periksa koneksi dan coba lagi.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Draf dari chat WhatsApp')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      if (widget.original.isNotEmpty) ...[
        const SectionTitle('Pesan asli', icon: Icons.chat_outlined),
        SelectableText(widget.original),
      ],
      const SectionTitle('Bagian pesan untuk Gemini', icon: Icons.edit_note),
      const Text('Masukkan menu, jumlah, tanggal, jam, dan instruksi dapur. Santap menyamarkan detail pesanan sebelum mengirimnya ke Gemini. Isi identitas dan alamat penerima di formulir berikutnya.'),
      const SizedBox(height:12),
      TextField(controller: excerpt, enabled: !busy, minLines:3, maxLines:8, maxLength:2000,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText:'Cuplikan pesanan')),
      if (error != null) Semantics(liveRegion:true, child:Text(error!)),
      FilledButton(onPressed: busy || excerpt.text.trim().isEmpty ? null : extract,
        child:Text(busy ? 'Membaca pesanan…' : 'Kirim ke Gemini')),
    ]),
  );
}
