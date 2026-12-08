import { admin, db, phone, reply, url } from "../_shared/shop-wa.ts";

export async function connect(req: Request) {
  if (req.method === "OPTIONS") return reply({});
  if (req.method !== "POST") return reply({ error: "Gunakan POST." }, 405);
  const body = await req.json().catch(() => null);
  const shop = String(body?.shop ?? "");
  const user = await admin(req, shop);
  if (!user) return reply({ error: "Masuk sebagai admin toko ini." }, 403);
  const number = phone(String(body?.number ?? ""));
  const token = String(body?.token ?? "").trim();
  if (!/^[1-9]\d{7,14}$/.test(number) || !token || token.length > 512 || /\s/.test(token)) {
    return reply({ error: "Isi nomor perangkat dan token perangkat Fonnte yang valid." }, 400);
  }
  let device;
  try {
    const res = await fetch("https://api.fonnte.com/device", {
      method: "POST",
      headers: { Authorization: token },
      redirect: "error",
      signal: AbortSignal.timeout(10000),
    });
    if (res.status >= 500 || res.status === 429) {
      return reply({ error: "Fonnte sedang tidak tersedia. Coba lagi." }, 503);
    }
    device = await res.json();
    if (!res.ok || device.status !== true) return reply({ error: "Token perangkat ditolak Fonnte." }, 400);
  } catch {
    return reply({ error: "Gagal memeriksa perangkat ke Fonnte. Coba lagi." }, 503);
  }
  if (phone(String(device.device ?? "")) !== number) {
    return reply({ error: "Nomor berbeda dari nomor perangkat pada token Fonnte." }, 400);
  }
  if (device.device_status !== "connect") {
    return reply({ error: "Sambungkan perangkat WhatsApp di Fonnte terlebih dahulu." }, 400);
  }
  const endpoint = Deno.env.get("WA_DISPATCH_URL") ?? url + "/functions/v1/send-wa";
  const { error } = await db.rpc("shop_wa_connect", {
    p_shop: shop,
    p_user: user,
    p_number: number,
    p_token: token,
    p_endpoint: endpoint,
  });
  if (error) {
    return reply({
      error: error.code === "23505" ? "Nomor sudah terhubung ke toko lain." : "Pengaturan belum tersimpan.",
    }, error.code === "23505" ? 409 : 400);
  }
  return reply({ ok: true });
}
