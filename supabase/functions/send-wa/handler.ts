import { admin, db, legacyShop, reply, uuid } from "../_shared/shop-wa.ts";

export async function send(req: Request) {
  if (req.method === "OPTIONS") return reply({});
  if (req.method !== "POST") return reply({ error: "Gunakan POST." }, 405);
  const body = await req.json().catch(() => ({}));
  let shop = String(body?.shop ?? req.headers.get("x-santap-shop") ?? legacyShop);
  let messageId: number | undefined;
  if (body?.ticket) {
    if (!uuid.test(String(body.ticket))) return reply({ error: "Tiket tidak valid." }, 403);
    const { data, error } = await db.rpc("wa_take_dispatch", { p_ticket: body.ticket }).maybeSingle();
    if (error) return reply({ error: "Dispatcher belum tersedia." }, 503);
    if (!data) return reply({ error: "Tiket tidak berlaku." }, 403);
    const job = data as { id: number; shop_id: string };
    shop = job.shop_id;
    messageId = job.id;
  } else if (!await admin(req, shop)) return reply({ error: "Akses admin toko diperlukan." }, 403);
  const sender = await db.rpc("shop_wa_sender", { p_shop: shop });
  if (sender.error) return reply({ error: "Konfigurasi tidak tersedia." }, 503);
  const token = sender.data?.token ??
    (sender.data?.legacy && shop === legacyShop ? Deno.env.get("FONNTE_TOKEN") : null);
  if (!token) return reply({ error: "Hubungkan perangkat Fonnte toko ini terlebih dahulu." }, 409);
  const since = new Date(Date.now() - 3 * 864e5).toISOString();
  let query = db.from("wa_outbox").select("id").eq("shop_id", shop).in("status", ["pending", "failed"]);
  if (sender.data?.since) query = query.gte("created_at", sender.data.since);
  if (messageId !== undefined) query = query.eq("id", messageId);
  const { data: ids, error: readError } = await query.gte("created_at", since).order("id").limit(20);
  if (readError) return reply({ error: "Antrean belum bisa dibaca." }, 503);
  if (!ids?.length) return reply({ ok: true, sent: 0, failed: 0 });
  const { data: rows, error: claimError } = await db.from("wa_outbox").update({ status: "sending" }).eq(
    "shop_id",
    shop,
  )
    .in("id", ids.map((r) => r.id)).in("status", ["pending", "failed"]).select("id,to_number,body,order_id");
  if (claimError) return reply({ error: "Antrean belum bisa diproses." }, 503);

  let sent = 0, failed = 0;
  for (const r of rows ?? []) {
    try {
      const form = new FormData();
      form.append("target", r.to_number.replace(/^\+/, ""));
      let message = r.body;
      if (r.order_id) {
        const { data: link, error } = await db.rpc("wa_proof_invite", {
          p_order: r.order_id,
          p_wa: r.to_number,
        });
        if (error) throw error;
        if (link) {
          const base = Deno.env.get("SANTAP_WEB_URL");
          if (base && URL.canParse(base) && new URL(base).protocol === "https:") {
            const url = new URL(base);
            url.hash = "/bukti/" + link;
            message += "\n\nUnggah bukti transfer melalui tautan pribadi ini:\n" + url.href +
              "\nUntuk meminta tautan baru, kirim BUKTI diikuti kode pesanan.";
          } else {
            message = message.replace(", lalu unggah bukti transfer melalui tautan pesanan", "");
            message += "\n\nKirim foto bukti transfer ke admin melalui chat ini.";
          }
        }
      }
      form.append("message", message);
      form.append("countryCode", "62");
      const res = await fetch("https://api.fonnte.com/send", {
        method: "POST",
        headers: { Authorization: token },
        body: form,
        redirect: "error",
        signal: AbortSignal.timeout(15000),
      });
      const out = await res.json().catch(() => ({}));
      if (res.ok && out.status) {
        await db.from("wa_outbox").update({ status: "sent", error: null, sent_at: new Date().toISOString() })
          .eq("id", r.id);
        sent++;
      } else {
        await db.from("wa_outbox").update({
          status: "failed",
          error: "Fonnte menolak pengiriman. Periksa perangkat dan kuota.",
        }).eq("id", r.id);
        failed++;
      }
    } catch {
      await db.from("wa_outbox").update({
        status: "failed",
        error: "Pengiriman belum terkonfirmasi. Periksa perangkat sebelum mengirim ulang.",
      }).eq("id", r.id);
      failed++;
    }
  }
  return reply({ ok: true, sent, failed });
}
