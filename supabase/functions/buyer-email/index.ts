import { createClient } from "npm:@supabase/supabase-js@2.95.3";

const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const options = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };
const server = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, options);
const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-region, x-santap-shop, x-supabase-api-version",
  "Cache-Control": "no-store",
};
const reply = (status: number, message: string) => Response.json({ message }, { status, headers });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers });
  if (req.method !== "POST") return reply(405, "Gunakan POST.");
  const bearer = req.headers.get("Authorization") ?? "";
  if (!bearer.startsWith("Bearer ")) return reply(401, "Masuk kembali ke Santap.");
  try {
    const { data: { user }, error } = await server.auth.getUser(bearer.slice(7));
    if (error || !user?.email) return reply(401, "Masuk kembali ke Santap.");
    const caller = createClient(url, anon, { ...options, global: { headers: { Authorization: bearer } } });
    const status = await caller.rpc("buyer_email_status");
    if (status.error) return reply(503, "Status email belum dapat diperiksa.");
    if (status.data === "verified") return reply(200, "Email sudah terverifikasi.");
    if (status.data !== "pending") return reply(403, "Akun ini tidak memerlukan verifikasi tambahan.");
    const body = await req.json().catch(() => null);
    const verifier = createClient(url, anon, options);
    if (body?.action === "send") {
      const sent = await verifier.auth.signInWithOtp({ email: user.email, options: { shouldCreateUser: false } });
      if (sent.error?.status === 429) return reply(429, "Tunggu sebentar sebelum mengirim ulang.");
      if (sent.error) return reply(503, "Email belum terkirim. Coba lagi nanti.");
      return reply(200, "Periksa kotak masuk atau folder spam.");
    }
    if (body?.action !== "confirm" || typeof body.proof !== "string" || !/^\d{6,10}$/.test(body.proof))
      return reply(400, "Masukkan kode angka dari email Santap.");
    const verified = await verifier.auth.verifyOtp({ email: user.email, token: body.proof, type: "email" });
    if (verified.error || verified.data.user?.id !== user.id || verified.data.user.email !== user.email)
      return reply(400, "Kode tidak cocok atau sudah kedaluwarsa. Periksa kode atau minta email baru.");
    const result = await server.rpc("confirm_buyer_email", { p_user: user.id, p_email: user.email });
    if (verified.data.session) await verifier.auth.signOut({ scope: "local" });
    if (result.error || !result.data) return reply(409, "Periksa alamat email akun dan kirim ulang.");
    return reply(200, "Email terverifikasi. Kamu sudah bisa memesan.");
  } catch {
    return reply(503, "Verifikasi belum tersedia. Coba lagi nanti.");
  }
});
