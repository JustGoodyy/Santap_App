import { createClient } from 'npm:@supabase/supabase-js@2';

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
const ROLES = ['Admin', 'Buyer', 'Produksi', 'Kurir'];
const headers = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info, x-santap-shop, x-region, x-supabase-api-version',
};
const fail = (error: string) => Response.json({ ok: false, error }, { headers });
const ok = () => Response.json({ ok: true }, { headers });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers });
  if (req.method !== 'POST') return new Response(null, { status: 405, headers });
  const jwt = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
  if (!jwt) return fail('Masuk terlebih dahulu.');
  const { data: { user } } = await db.auth.getUser(jwt);
  if (!user) return fail('Tidak terautentikasi.');
  const { data: me } = await db.from('profiles').select('role,aktif').eq('id', user.id).single();
  if (!me || me.role !== 'Admin' || me.aktif === false) return fail('Hanya Admin aktif yang boleh mengelola pengguna.');

  let body: Record<string, any> = {};
  try { body = await req.json(); } catch { return fail('Body tidak valid.'); }
  const action = String(body.action ?? '');
  // Username accounts are issued by the legacy shop. Registered customers
  // own their credentials, including when they join or start another shop.
  if (['update','set_aktif','reset_password'].includes(action)) {
    const { data: target, error } = await db.auth.admin.getUserById(String(body.id ?? ''));
    if (error || !target?.user?.email?.toLowerCase().endsWith('@katering.app')) {
      return fail('Pengelolaan akun ini hanya berlaku untuk akun staf internal toko Santap.');
    }
  }

  const adminCount = async (excludeId?: string) => {
    let q = db.from('profiles').select('id', { count: 'exact', head: true }).eq('role', 'Admin').eq('aktif', true);
    if (excludeId) q = q.neq('id', excludeId);
    const { count } = await q;
    return count ?? 0;
  };

  try {
    if (action === 'create') {
      const username = String(body.username ?? '').trim().toLowerCase();
      const nama = String(body.nama ?? '').trim();
      const password = String(body.password ?? '');
      const role = String(body.role ?? '');
      if (!/^[a-z0-9._-]{3,20}$/.test(username)) return fail('Username 3-20 karakter: huruf kecil, angka, . _ -');
      if (!nama) return fail('Nama wajib diisi.');
      if (password.length < 8) return fail('Password minimal 8 karakter.');
      if (!ROLES.includes(role)) return fail('Role tidak valid.');
      const { data, error } = await db.auth.admin.createUser({
        email: `${username}@katering.app`,
        password,
        email_confirm: true,
        user_metadata: { nama },
      });
      if (error) return fail(error.message);
      const { error: pe } = await db.from('profiles').upsert({
        id: data.user.id, username, nama, role, aktif: true,
      }, { onConflict: 'id' });
      if (pe) return fail(pe.message);
      return ok();
    }

    if (action === 'update') {
      const id = String(body.id ?? '');
      const nama = String(body.nama ?? '').trim();
      const role = String(body.role ?? '');
      if (!nama) return fail('Nama wajib diisi.');
      if (!ROLES.includes(role)) return fail('Role tidak valid.');
      const { data: target } = await db.from('profiles').select('role,aktif').eq('id', id).single();
      if (!target) return fail('Pengguna tidak ditemukan.');
      if (target.role === 'Admin' && role !== 'Admin' && target.aktif !== false && (await adminCount(id)) === 0) {
        return fail('Tidak boleh menurunkan Admin aktif terakhir.');
      }
      if (id === user.id && role !== 'Admin') return fail('Tidak boleh menurunkan role diri sendiri.');
      const { error } = await db.from('profiles').update({ nama, role }).eq('id', id);
      if (error) return fail(error.message);
      return ok();
    }

    if (action === 'set_aktif') {
      const id = String(body.id ?? '');
      const aktif = Boolean(body.aktif);
      if (id === user.id && !aktif) return fail('Tidak boleh menonaktifkan diri sendiri.');
      const { data: target } = await db.from('profiles').select('role,aktif').eq('id', id).single();
      if (!target) return fail('Pengguna tidak ditemukan.');
      if (!aktif && target.role === 'Admin' && target.aktif !== false && (await adminCount(id)) === 0) {
        return fail('Tidak boleh menonaktifkan Admin aktif terakhir.');
      }
      const { error } = await db.from('profiles').update({ aktif }).eq('id', id);
      if (error) return fail(error.message);
      const { error: be } = await db.auth.admin.updateUserById(id, { ban_duration: aktif ? 'none' : '876000h' });
      if (be) return fail(be.message);
      return ok();
    }

    if (action === 'reset_password') {
      const id = String(body.id ?? '');
      const password = String(body.password ?? '');
      if (password.length < 8) return fail('Password minimal 8 karakter.');
      const { error } = await db.auth.admin.updateUserById(id, { password });
      if (error) return fail(error.message);
      return ok();
    }

    return fail('Aksi tidak dikenal.');
  } catch (e) {
    return fail(String(e).slice(0, 200));
  }
});
