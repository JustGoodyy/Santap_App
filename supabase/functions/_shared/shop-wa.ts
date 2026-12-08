import { createClient } from "npm:@supabase/supabase-js@2";

export const legacyShop = "00000000-0000-4000-8000-000000000001";
export const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const url = Deno.env.get("SUPABASE_URL")!;
export const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
export const db = createClient(url, serviceKey);
export const phone = (n: string) => n.replace(/[\s()+-]/g, "").replace(/^0/, "62");

const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info, x-region, x-santap-shop, x-supabase-api-version",
  "Cache-Control": "no-store",
};
export const reply = (data: object, status = 200) => Response.json(data, { status, headers });
export async function admin(req: Request, shop: string): Promise<string | null> {
  if (!uuid.test(shop)) return null;
  const bearer = req.headers.get("authorization") ?? "";
  if (!bearer.startsWith("Bearer ")) return null;
  const { data, error } = await db.auth.getUser(bearer.slice(7));
  if (error || !data.user) return null;
  const caller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: bearer, "x-santap-shop": shop } },
  });
  const role = await caller.rpc("my_role");
  return !role.error && role.data === "Admin" ? data.user.id : null;
}
