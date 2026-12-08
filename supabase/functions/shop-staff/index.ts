import { admin, db, reply, uuid } from "../_shared/shop-wa.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return reply({});
  if (req.method !== "POST") return reply({ error: "Gunakan POST." }, 405);
  const shop = req.headers.get("x-santap-shop") ?? "";
  if (!uuid.test(shop)) return reply({ error: "Pilih toko terlebih dahulu." }, 400);
  try {
    const actor = await admin(req, shop);
    if (!actor) return reply({ error: "Hanya admin toko ini yang dapat mendaftarkan staf." }, 403);
    const body = await req.json().catch(() => null);
    const name = typeof body?.name === "string" ? body.name.trim() : "";
    const username = typeof body?.username === "string" ? body.username.trim().toLowerCase() : "";
    const password = body?.password;
    const role = body?.role;
    if (!name || name.length > 100 || !/^[a-z0-9][a-z0-9_-]{2,19}$/.test(username) ||
        typeof password !== "string" || password.length < 8 || new TextEncoder().encode(password).length > 72 ||
        !["Produksi", "Kurir"].includes(role)) {
      return reply({ error: "Periksa nama, username, peran, dan password staf." }, 400);
    }
    const { data: store, error: lookupError } = await db.from("catering_shops")
      .select("slug").eq("id", shop).single();
    if (lookupError || !store) return reply({ error: "Toko tidak dapat dimuat." }, 503);
    const { error } = await db.auth.admin.createUser({
      email: `${username}@${store.slug}.staf.katering.app`,
      password, email_confirm: true,
      user_metadata: { nama: name },
      app_metadata: { santap_staff: { shop, role, created_by: actor } },
    });
    if (error) {
      if (error.code === "email_exists" || error.code === "user_already_exists") {
        return reply({ error: "Username sudah terdaftar di toko ini." }, 409);
      }
      if (error.code === "weak_password") return reply({ error: "Pilih password yang lebih kuat." }, 400);
      return reply({ error: "Akun belum dapat dibuat. Muat ulang daftar staf lalu coba lagi." }, 503);
    }
    return reply({ login: `${store.slug}/${username}` }, 201);
  } catch {
    return reply({ error: "Layanan staf tidak dapat dihubungi." }, 503);
  }
});
