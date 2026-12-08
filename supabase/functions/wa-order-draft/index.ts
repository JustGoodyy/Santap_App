import { admin, db, reply, uuid } from "../_shared/shop-wa.ts";
import { tokenize } from "./order-tokens.ts";

const string = { type: "STRING" };
const strings = { type: "ARRAY", items: string };
const schema = {
  type: "OBJECT",
  properties: {
    date: string, time: string, notes: strings, questions: strings,
    items: {type: "ARRAY", items: {type: "OBJECT", properties: {
      menu_id: {type: "INTEGER"}, qty: {type: "INTEGER"},
    }, required: ["menu_id", "qty"]}},
  }, required: ["date", "time", "items", "notes", "questions"],
};

Deno.serve(async req => {
  if (req.method === "OPTIONS") return reply({});
  if (req.method !== "POST") return reply({error:"Gunakan POST."},405);
  const shop = req.headers.get("x-santap-shop") ?? "";
  try {
    if (!uuid.test(shop) || !await admin(req,shop)) return reply({error:"Hanya admin toko yang dapat membuat draf."},403);
    const body = await req.json().catch(() => null);
    const text = body?.text;
    if (typeof text !== "string" || !text.trim() || text.length > 2000)
      return reply({error:"Isi ringkasan pesanan maksimal 2.000 karakter."},400);
    const key = Deno.env.get("GEMINI_API_KEY");
    if (!key) return reply({error:"GEMINI_API_KEY belum dipasang di Supabase Santap."},503);
    const {data: catalog,error} = await db.from("menus").select("id,nama,kode").eq("shop_id",shop).eq("aktif",true);
    if (error) throw error;
    if (!catalog?.length) return reply({error:"Tambahkan menu aktif di toko terlebih dahulu."},400);
    const masked = tokenize(text,catalog);
    if (!masked.menuIds.length) return reply({error:"Nama menu belum cocok. Gunakan nama atau kode menu aktif dari toko."},400);
    const model = Deno.env.get("GEMINI_MODEL") || "gemini-3.1-flash-lite";
    const response = await fetch("https://generativelanguage.googleapis.com/v1beta/models/"+encodeURIComponent(model)+":generateContent", {
      method:"POST", headers:{"x-goog-api-key":key,"Content-Type":"application/json"},
      signal:AbortSignal.timeout(25000),
      body:JSON.stringify({
        systemInstruction:{parts:[{text:"Ekstrak pesanan katering dari token anonim. M1 dst adalah referensi menu: gunakan indeksnya sebagai menu_id. N1 dst adalah REFERENSI kuantitas: qty harus INDEKS N, bukan nilai atau penjumlahan. Contoh N2 kotak M1 menghasilkan menu_id 1 qty 2. Jumlah subkelompok dalam catatan bukan tambahan porsi. D1 dan T1 adalah referensi tanggal dan waktu: salin persis ke date/time, atau string kosong jika ambigu. Simpan referensi N dan M di notes/questions. […] adalah data dihilangkan. Jangan tebak info hilang. Kembalikan pertanyaan dalam bahasa Indonesia."}]},
        contents:[{role:"user",parts:[{text:JSON.stringify(masked.tokens)}]}],
        generationConfig:{responseMimeType:"application/json",responseSchema:schema,temperature:0},
      }),
    });
    if (response.status === 429) return reply({error:"Kuota Gemini tercapai. Coba lagi nanti atau isi pesanan manual."},429);
    if (!response.ok) return reply({error:"Gemini belum dapat memproses draf. Periksa model dan API key."},502);
    const candidate = (await response.json()).candidates?.[0];
    if (candidate?.finishReason !== "STOP") throw Error("incomplete");
    const d = JSON.parse(candidate.content.parts.filter((p:{thought?:boolean})=>!p.thought).map((p:{text?:string})=>p.text??"").join(""));
    const list = (v:unknown) => Array.isArray(v) && v.every(s=>typeof s==="string");
    if (!Array.isArray(d.items) || !list(d.notes) || !list(d.questions) || typeof d.date!=="string" || typeof d.time!=="string") throw Error("format");
    const items = d.items.flatMap((i:{menu_id:number;qty:number}) => {
      if (!i || !Number.isInteger(i.menu_id) || !Number.isInteger(i.qty)) return [];
      const menu_id=masked.menuIds[i.menu_id-1],qty=masked.numbers[i.qty-1];
      return menu_id && qty ? [{menu_id,qty}] : [];
    });
    if (items.length !== d.items.length) d.questions.push("Periksa kembali menu dan jumlah yang belum cocok dengan katalog.");
    const restore = (s:string) => s.replace(/\b([NM])(\d+)\b/g, (_,kind,index) =>
      String(kind==="N" ? masked.numbers[+index-1] ?? "?" : catalog.find(m=>m.id===masked.menuIds[+index-1])?.nama ?? "?"));
    if (masked.omitted) d.questions.push("Sebagian kata tidak dikirim ke Gemini. Periksa kembali detail pada pesan asli.");
    return reply({date:/^D\d+$/.test(d.date)?masked.dates[+d.date.slice(1)-1]??"":"",
      time:/^T\d+$/.test(d.time)?masked.times[+d.time.slice(1)-1]??"":"",
      items,notes:d.notes.map(restore),questions:d.questions.map(restore)});
  } catch {
    return reply({error:"Draf belum bisa dibuat. Coba lagi atau isi pesanan manual."},502);
  }
});
