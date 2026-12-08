import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'core.dart';
import 'shop_session.dart';

class WhatsAppSettings extends StatefulWidget {
  const WhatsAppSettings({super.key});

  @override
  State<WhatsAppSettings> createState() => _WhatsAppSettingsState();
}

class _WhatsAppSettingsState extends State<WhatsAppSettings> {
  final number = TextEditingController();
  final token = TextEditingController();
  late Future<Map> settings = load();
  bool busy = false;
  String? error;

  Future<Map> load() async {
    final config = await sb.rpc('shop_wa_status') as Map;
    if (mounted) number.text = config['number'] as String? ?? '';
    return config;
  }

  void refreshSettings() {
    final next = load();
    setState(() {
      settings = next;
    });
  }

  @override
  void dispose() {
    number.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> save({bool disconnect = false}) async {
    if (busy) return;
    if (disconnect &&
        !await confirmDlg(context,
            'Hentikan pengiriman dan penerimaan WhatsApp untuk toko ini?',
            title: 'Putuskan WhatsApp')) {
      return;
    }
    if (!mounted) return;
    if (!disconnect &&
        (!RegExp(r'^\+?\d{8,15}$')
                .hasMatch(number.text.replaceAll(RegExp(r'[\s()-]'), '')) ||
            token.text.trim().isEmpty)) {
      setState(() => error = 'Isi nomor WhatsApp dan token perangkat Fonnte.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (disconnect) {
        await sb.rpc('shop_wa_disconnect');
      } else {
        await sb.functions.invoke('wa-connect', body: {
          'shop': shopSession.active.id,
          'number': number.text.trim(),
          'token': token.text.trim()
        });
      }
      if (!mounted) return;
      token.clear();
      refreshSettings();
      toast(
          context,
          disconnect
              ? 'WhatsApp toko diputuskan.'
              : 'Perangkat Fonnte tersambung.');
    } on FunctionException catch (e) {
      if (mounted) {
        setState(() => error = e.details is Map
            ? e.details['error']?.toString() ?? 'Perangkat belum tersambung.'
            : 'Layanan WhatsApp belum bisa dihubungi.');
      }
    } catch (e) {
      if (mounted) setState(() => error = errMsg(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final endpoint = Uri.parse(supabaseUrl);
    return Scaffold(
        appBar: AppBar(title: const Text('WhatsApp toko')),
        body: FutureBuilder<Map>(
            future: settings,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ErrorBox(snapshot.error!, onRetry: refreshSettings);
              }
              if (!snapshot.hasData) return const SkeletonList(count: 2);
              final saved = snapshot.data!['number'] as String?;
              final hook = snapshot.data!['hook'] as String?;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Text(shopSession.active.name,
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(saved == null
                    ? 'Hubungkan perangkat Fonnte untuk mengirim notifikasi dari nomor usaha ini.'
                    : 'Nomor pengirim terdaftar: +$saved'),
                const SizedBox(height: 20),
                TextField(
                    controller: number,
                    enabled: !busy,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Nomor WhatsApp perangkat',
                        hintText: '6281234567890')),
                const SizedBox(height: 12),
                TextField(
                    controller: token,
                    enabled: !busy,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                        labelText: 'Token perangkat Fonnte')),
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error!,
                          style: TextStyle(color: context.pal.danger))),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: busy ? null : () => save(),
                    child: Text(busy ? 'Memproses…' : 'Verifikasi dan simpan')),
                if (hook != null) ...[
                  const SizedBox(height: 20),
                  if (endpoint.scheme == 'https') ...[
                    const Text(
                        'Tempel alamat webhook ini di pengaturan perangkat Fonnte agar pesan masuk diteruskan ke toko.'),
                    OutlinedButton.icon(
                        icon: const Icon(Icons.copy),
                        label: const Text('Salin webhook toko'),
                        onPressed: () async {
                          final uri = endpoint
                              .resolve('/functions/v1/wa-inbound')
                              .replace(queryParameters: {'hook': hook});
                          await Clipboard.setData(
                              ClipboardData(text: uri.toString()));
                          if (context.mounted) {
                            toast(context, 'Alamat webhook disalin.');
                          }
                        }),
                  ] else
                    const Text(
                        'Pesan masuk dari Fonnte memerlukan alamat webhook HTTPS publik.'),
                  TextButton(
                      onPressed: busy ? null : () => save(disconnect: true),
                      child: const Text('Putuskan perangkat')),
                ],
              ]);
            }));
  }
}

Widget whatsAppSettingsLink(BuildContext context) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.chat_outlined),
      title: const Text('WhatsApp toko'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => const WhatsAppSettings())),
    );
