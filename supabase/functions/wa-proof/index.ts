import { createClient } from 'npm:@supabase/supabase-js@2';

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
const maxBytes = 4 * 1024 * 1024;
const headers = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, apikey, x-client-info, content-type, x-proof-token, x-region, x-supabase-api-version',
  'Cache-Control': 'no-store',
};
const result = (data: object, status = 200) => Response.json(data, { status, headers });

async function readImage(req: Request): Promise<Uint8Array | null> {
  if (!req.body || Number(req.headers.get('content-length')) > maxBytes) return null;
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let count = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    count += value.length;
    if (count > maxBytes) { await reader.cancel(); return null; }
    chunks.push(value);
  }
  const bytes = new Uint8Array(count);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
  return bytes;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'POST') return result({ error: 'Metode tidak tersedia.' }, 405);
  const token = req.headers.get('x-proof-token') ?? '';
  if (!/^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i.test(token)) return result({ state: 'invalid' });
  try {
    const { data: order, error } = await db.rpc('wa_proof_receipt', { p_token: token }).maybeSingle();
    if (error) throw error;
    if (!order) return result({ state: 'invalid' });
    const row = order as { id: string; kode: string; total: number; received: boolean; awaiting: boolean };
    const info = { kode: row.kode, total: row.total };
    if (!row.awaiting) return result({ ...info, state: 'closed' });
    if (row.received) return result({ ...info, state: 'received' });
    if (req.headers.get('content-type')?.split(';')[0] !== 'application/octet-stream') {
      return result({ ...info, state: 'open' });
    }
    const bytes = await readImage(req);
    if (!bytes?.length) return result({ error: 'Ukuran foto maksimum 4 MB.' }, 413);
    const jpeg = bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
    const png = [137, 80, 78, 71, 13, 10, 26, 10].every((n, i) => bytes[i] === n);
    if (!jpeg && !png) return result({ error: 'Pilih foto JPG atau PNG.' }, 415);
    const ext = jpeg ? 'jpg' : 'png';
    const path = `whatsapp/${row.id}/${crypto.randomUUID()}.${ext}`;
    const storage = db.storage.from('bukti-bayar');
    const upload = await storage.upload(path, bytes, { contentType: jpeg ? 'image/jpeg' : 'image/png' });
    if (upload.error) throw upload.error;
    const attached = await db.rpc('wa_attach_proof', { p_token: token, p_path: path });
    if (attached.error) throw attached.error;
    if (!attached.data) {
      await storage.remove([path]);
      return result({ state: 'refresh' });
    }
    return result({ ...info, state: 'received' });
  } catch {
    return result({ error: 'Layanan belum tersedia. Periksa kembali pesanan Anda.' }, 503);
  }
});
