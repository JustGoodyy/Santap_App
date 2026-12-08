import { createClient } from 'npm:@supabase/supabase-js@2';
import {legacyShop, phone, uuid} from '../_shared/shop-wa.ts';

// Webhook pesan masuk Fonnte: pelanggan memesan lewat WhatsApp dengan format tertentu.
// Hanya pesan berawalan PESAN / MENU / CEK / BATAL / BANTUAN yang dibalas; pesan lain
// diabaikan agar nomor yang sama tetap bisa dipakai untuk obrolan biasa.
const url = Deno.env.get('SUPABASE_URL')!;
const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const directory = createClient(url, serviceKey);

const HELP = `Cara memesan lewat WhatsApp. Kirim pesan dengan format:

PESAN
Nama: Budi
Tanggal: 25-11-2026
Jam: 10:00
Alamat: Jl. Kaliurang km 7, Sleman
Menu: AYAM 60, SNACK 20
Catatan: tanpa MSG

Perintah lain: MENU (daftar menu), CEK ORD-0001 (status pesanan), BUKTI ORD-0001 (tautan bukti transfer), BATAL ORD-0001 (batalkan).`;

const WELCOME = `Halo! Terima kasih telah menghubungi Santap 🍱
Kami melayani pesanan acara keluarga, kantor, kampus, dan komunitas.

Untuk memesan, kirim BANTUAN (contoh format lengkap).
Kirim MENU untuk daftar menu & harga.
Kirim CEK untuk status pesanan Anda.

Pertanyaan lain akan dibalas tim kami pada jam operasional. Selamat berbelanja!`;

const pad = (n: number) => String(n).padStart(2, '0');
const rp = (n: number) => 'Rp' + Number(n).toLocaleString('id-ID');
const ok = (note: string) => new Response(JSON.stringify({ ok: true, note }), { headers: { 'Content-Type': 'application/json' } });
const norm = (s: string) => {
  const d = s.replace(/\D/g, '');
  return d.startsWith('0') ? '62' + d.slice(1) : d;
};

function fmtDate(y: number, mo: number, d: number): string | null {
  const dt = new Date(Date.UTC(y, mo - 1, d));
  if (dt.getUTCFullYear() !== y || dt.getUTCMonth() !== mo - 1 || dt.getUTCDate() !== d) return null;
  return `${y}-${pad(mo)}-${pad(d)}`;
}

function parseDate(s: string): string | null {
  const t = s.trim();
  let m = t.match(/^(\d{1,2})[-\/.](\d{1,2})[-\/.](\d{4})$/);
  if (m) return fmtDate(+m[3], +m[2], +m[1]);
  m = t.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
  if (m) return fmtDate(+m[1], +m[2], +m[3]);
  return null;
}

function parseTime(s: string): string | null {
  const m = s.trim().match(/^(\d{1,2})[:.](\d{2})$/);
  if (!m || +m[1] > 23 || +m[2] > 59) return null;
  return `${pad(+m[1])}:${m[2]}:00`;
}

function parseFields(text: string): Record<string, string> {
  const f: Record<string, string> = {};
  let cur = '';
  for (const raw of text.split('\n').slice(1)) {
    const line = raw.trim();
    if (!line) continue;
    const m = line.match(/^(nama|tanggal|jam|alamat|menu|catatan)\s*[:=]\s*(.*)$/i);
    if (m) { cur = m[1].toLowerCase(); f[cur] = m[2].trim(); }
    else if (cur) f[cur] += '\n' + line;
  }
  return f;
}

async function handleOrder(db: typeof directory, shopId: string, sender: string, text: string): Promise<string> {
  const f = parseFields(text);
  const errs: string[] = [];
  const nama = (f.nama ?? '').trim();
  if (!nama) errs.push('Baris Nama belum ada.');
  else if (nama.length > 80) errs.push('Nama terlalu panjang (maks. 80 karakter).');
  const tgl = f.tanggal ? parseDate(f.tanggal) : null;
  if (!tgl) errs.push('Baris Tanggal tidak terbaca. Contoh: 25-11-2026');
  const jam = f.jam ? parseTime(f.jam) : null;
  if (!jam) errs.push('Baris Jam tidak terbaca. Contoh: 10:00');
  const alamat = (f.alamat ?? '').replace(/\n/g, ', ').trim();
  if (!alamat) errs.push('Baris Alamat belum ada.');
  else if (alamat.length > 300) errs.push('Alamat terlalu panjang (maks. 300 karakter).');

  const { data: menus } = await db.from('menus').select('id,kode').eq('shop_id', shopId).eq('aktif', true);
  const byKode = new Map((menus ?? []).map((m) => [String(m.kode).toUpperCase(), m.id]));
  const items: { menu_id: number; qty: number }[] = [];
  if (!f.menu) errs.push('Baris Menu belum ada. Contoh: AYAM 60, SNACK 20');
  else {
    for (const part of f.menu.split(/[,;\n]+/).map((s) => s.trim()).filter(Boolean)) {
      const m = part.match(/^([A-Za-z0-9]{2,12})\s*(?:x|\u00d7)?\s*(\d{1,4})$/i);
      if (!m) { errs.push(`Menu "${part}" tidak terbaca. Contoh: AYAM 60`); continue; }
      const id = byKode.get(m[1].toUpperCase());
      if (id == null) { errs.push(`Kode menu "${m[1]}" tidak dikenal / nonaktif.`); continue; }
      items.push({ menu_id: id, qty: +m[2] });
    }
  }
  const notes = (f.catatan ?? '').split(/[;\n]+/).map((s) => s.trim()).filter(Boolean).slice(0, 5).map((s) => s.slice(0, 200));

  if (errs.length) return `Pesanan belum bisa diproses:\n- ${errs.join('\n- ')}\n\nKirim BANTUAN untuk contoh format.`;

  const { data, error } = await db.rpc('wa_place_order', {
    p_wa: norm(sender), p_nama: nama, p_alamat: alamat, p_tgl: tgl, p_jam: jam, p_items: items, p_notes: notes,
  });
  if (error) return `Pesanan ditolak: ${error.message}\n\nKirim BANTUAN untuk contoh format.`;
  const { data: ord } = await db.from('orders').select('kode').eq('shop_id', shopId).eq('id', data).single();
  // Sukses: pesan tagihan dikirim otomatis dari antrean (trigger database).
  return `OK:${ord?.kode ?? data}`;
}

export async function inbound(req: Request) {
  if (req.method !== 'POST') return new Response('method', {status:405});
  let body: Record<string, unknown> = {};
  try {
    const ct = req.headers.get('content-type') ?? '';
    body = ct.includes('json') ? await req.json() : Object.fromEntries((await req.formData()).entries());
  } catch { return new Response('bad request', { status: 400 }); }

  const sender = String(body.sender ?? '').replace(/\D/g, '');
  const text = String(body.message ?? '').trim();
  if (!sender || !text || body.member) return ok('diabaikan');

  const inboxid = String(body.inboxid ?? `${sender}:${body.timestamp ?? text.slice(0, 40)}`);
  const words = text.split('\n')[0].trim().split(/\s+/);
  const tag = words.find((word) => word.startsWith('@'));
  const first = words.filter((word) => word !== tag).map((word) => word.toUpperCase());
  const params=new URL(req.url).searchParams;
  let shopId=legacyShop;
  const hook=params.get('hook');
  if (hook!==null) {
    if (!uuid.test(hook)) return new Response('forbidden',{status:403});
    const match=await directory.rpc('shop_wa_receiver',{p_hook:hook,p_number:phone(String(body.device ?? ''))});
    if (match.error) return new Response('unavailable',{status:503});
    if (!match.data) return new Response('forbidden',{status:403});
    shopId=match.data;
  } else {
    const {data:sec}=await directory.from('app_secrets').select('value').eq('key','wa_webhook_secret').maybeSingle();
    if (!sec?.value || params.get('key')!==sec.value) return new Response('forbidden',{status:403});
    const cfg=await directory.rpc('shop_wa_sender',{p_shop:legacyShop});
    if (cfg.error || !cfg.data?.legacy) return new Response('forbidden',{status:403});
  }
  const {data:shop,error:shopError}=await directory.from('catering_shops').select('id,name,slug').eq('id',shopId).maybeSingle();
  if (shopError) return new Response('Toko belum tersedia', {status:503});
  if (!shop) return ok('alamat toko tidak dikenal');
  const db = createClient(url, serviceKey, {global:{headers:{'x-santap-shop':shop.id}}});
  if (tag && tag.slice(1).toLowerCase() !== shop.slug) return ok('alamat toko berbeda dari nomor perangkat');
  async function reply(target: string, message: string, orderId?: string) {
    const { error } = await db.from('wa_outbox').insert({shop_id:shop!.id, to_number:target,
      body: shop!.name + '\n' + message, order_id:orderId});
    if (error) throw error;
  }
  const cmd = first[0];
  const known = ['PESAN', 'MENU', 'CEK', 'BUKTI', 'BATAL', 'BANTUAN', 'FORMAT', 'HELP'];
  const intent = known.includes(cmd) ? cmd : 'obrolan';

  const ins = await db.from('wa_inbox').insert({ shop_id:shop.id, inboxid, sender, message: text.slice(0, 2000), intent });
  if (ins.error) return ok(ins.error.code === '23505' ? 'duplikat' : 'gagal catat');

  let result = 'ok';
  try {
    if (cmd === 'PESAN') {
      const r = await handleOrder(db, shop.id, sender, text);
      if (r.startsWith('OK:')) result = 'dipesan ' + r.slice(3);
      else { result = 'ditolak'; await reply(sender, r); }
    } else if (cmd === 'MENU') {
      const { data } = await db.from('menus').select('kode,nama,harga').eq('shop_id',shop.id).eq('aktif', true).order('id');
      const lines = (data ?? []).map((m) => `${m.kode} - ${m.nama} - ${rp(m.harga)}/porsi`);
      await reply(sender, `Daftar menu (kode - nama - harga):\n${lines.join('\n')}\n\nKirim BANTUAN untuk format pemesanan.`);
    } else if (cmd === 'CEK') {
      const kode = first[1] ?? '';
      const { data } = await db.rpc('wa_order_status', { p_wa: norm(sender), p_kode: kode || null });
      const rows = (data ?? []) as { kode: string; status: string; tgl: string; jam: string; porsi: number; total: number }[];
      await reply(sender, rows.length
        ? rows.map((o) => `${o.kode}: ${o.status}\nAcara ${o.tgl} ${String(o.jam).slice(0, 5)}, ${o.porsi} porsi, total ${rp(o.total)}.`).join('\n\n')
        : 'Pesanan tidak ditemukan untuk nomor ini. Contoh: CEK ORD-0001');
    } else if (cmd === 'BUKTI') {
      const { data: order, error } = await db.from('orders').select('id,kode,wa,status,bukti_url')
        .eq('shop_id',shop.id).eq('kode', first[1] ?? '').eq('sumber', 'whatsapp').or('is_simulated.is.null,is_simulated.eq.false').maybeSingle();
      if (error) throw error;
      if (!order || norm(order.wa) !== norm(sender)) {
        await reply(sender, 'Pesanan WhatsApp tidak ditemukan untuk nomor ini. Contoh: BUKTI ORD-0001.');
      } else if (order.status !== 'Menunggu Pembayaran') {
        await reply(sender, `Status ${order.kode}: ${order.status}. Unggah bukti sudah ditutup.`);
      } else if (order.bukti_url) {
        await reply(sender, `Bukti untuk ${order.kode} sudah diterima, menunggu verifikasi admin.`);
      } else {
        await reply(sender, `Bukti transfer untuk ${order.kode}.`, order.id);
      }
    } else if (cmd === 'BATAL') {
      const kode = first[1] ?? '';
      if (!kode) await reply(sender, 'Format: BATAL <KODE PESANAN>\nContoh: BATAL ORD-0001');
      else {
        const { error } = await db.rpc('wa_cancel_order', { p_wa: norm(sender), p_kode: kode });
        await reply(sender, error ? `Gagal: ${error.message}` : `Pesanan ${kode} dibatalkan.`);
        if (error) result = 'ditolak';
      }
    } else if (intent === 'obrolan') {
      const todayWib = new Date(Date.now() + 7 * 3600e3).toISOString().slice(0, 10);
      const { data: prev } = await db.from('wa_inbox').select('id')
        .eq('shop_id',shop.id).eq('sender', sender).like('result', 'welcome%')
        .gte('created_at', `${todayWib}T00:00:00+07:00`).limit(1);
      if (prev?.length) {
        result = 'diabaikan (welcome sudah dikirim hari ini)';
      } else {
        await reply(sender, WELCOME);
        result = 'welcome terkirim';
      }
    } else {
      await reply(sender, HELP);
    }
  } catch (e) {
    result = 'error: ' + String(e).slice(0, 120);
  }
  await db.from('wa_inbox').update({ result }).eq('shop_id',shop.id).eq('inboxid', inboxid);
  return ok(result);
}
