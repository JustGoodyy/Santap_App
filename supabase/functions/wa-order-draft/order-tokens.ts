// Only literals from this vocabulary and generated references may leave the shop.
const vocabulary = new Set(("pesan mau minta tolong butuh untuk sebanyak tambah total masing setiap " +
  "porsi kotak box paket buah pcs nasi dan dengan atau dari sisanya semua sama yang " +
  "tanggal tgl hari jam pukul pagi siang sore malam antar kirim sampai " +
  "tanpa tidak jangan pedas sambal dipisah pisah terpisah ekstra sedikit banyak " +
  "gula garam saus sendok telur ayam ikan kuah satu dua tiga empat lima enam tujuh delapan sembilan sepuluh").split(" "));
const months = "januari februari maret april mei juni juli agustus september oktober november desember".split(" ");
const pad = (n:number) => String(n).padStart(2,"0");
type Menu = {id:number; nama:string; kode:string};

export function tokenize(text:string, catalog:Menu[]) {
  const tokens:string[] = [], numbers:number[] = [], dates:string[] = [], times:string[] = [];
  const menuIds:number[] = [];
  let omitted = false;
  const words = (s:string) => s.toLowerCase().match(/[\p{L}\d]+|[:./-]/gu) ?? [];
  const input = words(text);
  const aliases = catalog.flatMap(m=>[m.nama,m.kode].map(s=>({id:m.id, parts:words(s)})))
    .filter(a=>a.parts.length).sort((a,b)=>b.parts.length-a.parts.length);
  for (let i=0;i<input.length;i++) {
    const w=input[i];
    const matches=aliases.filter(a=>a.parts.every((v,j)=>v===input[i+j]));
    if (matches.length) {
      const best=matches[0];
      const ambiguous=matches.some(a=>a.parts.length===best.parts.length && a.id!==best.id);
      if (ambiguous) { tokens.push("MENU_AMBIGU"); omitted=true; }
      else {
        if (!menuIds.includes(best.id)) menuIds.push(best.id);
        tokens.push("M"+(menuIds.indexOf(best.id)+1));
      }
      i+=best.parts.length-1; continue;
    }
    if (/^\d+$/.test(w)) {
      let day=0,month=0,year=0,end=i;
      if (months.includes(input[i+1]) && /^\d{4}$/.test(input[i+2])) {
        day=+w;month=months.indexOf(input[i+1])+1;year=+input[i+2];end=i+2;
      } else if (["-","/"].includes(input[i+1]) && input[i+1]===input[i+3] && /^\d+$/.test(input[i+2]) && /^\d+$/.test(input[i+4])) {
        const iso=w.length===4;
        year=+(iso?w:input[i+4]); month=+input[i+2]; day=+(iso?input[i+4]:w);end=i+4;
      }
      if (end>i) {
        const d=new Date(Date.UTC(year,month-1,day));
        if (year>=2000 && year<=2100 && d.getUTCMonth()===month-1 && d.getUTCDate()===day)
          tokens.push("D"+dates.push(year+"-"+pad(month)+"-"+pad(day)));
        else omitted=true;
        i=end;continue;
      }
      if ([":","."].includes(input[i+1]) && /^\d{2}$/.test(input[i+2]) || ["jam","pukul"].includes(input[i-1])) {
        let hour=+w,minute=0;
        if ([":","."].includes(input[i+1]) && /^\d{2}$/.test(input[i+2])) {minute=+input[i+2];i+=2;}
        const period=input[i+1];
        if (["siang","sore","malam"].includes(period) && hour<12) hour+=12;
        if (period==="siang" && +w>=10) hour=+w;
        if (hour<24 && minute<60) tokens.push("T"+times.push(pad(hour)+":"+pad(minute)));
        else omitted=true;
        continue;
      }
      if (+w>0 && +w<=99999) tokens.push("N"+numbers.push(+w));
      else omitted=true;
    } else if (vocabulary.has(w)) tokens.push(w);
    else if (!["-","/",":","."].includes(w)) {
      omitted=true;
      if (tokens.at(-1)!=="[…]") tokens.push("[…]");
    }
  }
  return {tokens,numbers,dates,times,menuIds,omitted};
}
