import test from "node:test";
import assert from "node:assert/strict";
import { tokenize } from "../functions/wa-order-draft/order-tokens.ts";

const menu = [{ id: 91, nama: "Paket Melati", kode: "MLT" }];
test("only operational tokens leave Santap; original quantities and menu stay local", () => {
  const draft = tokenize("Rina pesan 50 Paket Melati untuk 20 Desember 2026 jam 11.30. 10 kotak sambal dipisah. Jalan Mawar 19", menu);
  assert.deepEqual(draft.tokens, ["[…]","pesan","N1","M1","untuk","D1","jam","T1","N2","kotak","sambal","dipisah","[…]","N3"]);
  assert.deepEqual(draft.numbers, [50,10,19]);
  assert.deepEqual(draft.menuIds, [91]);
  assert.deepEqual(draft.dates, ["2026-12-20"]);
  assert.deepEqual(draft.times, ["11:30"]);
  assert.equal(draft.omitted,true);
});
test("ambiguous menu aliases and impossible dates remain unresolved", () => {
  const draft = tokenize("50 MLT tanggal 31-02-2027", [...menu,{id:22,nama:"MLT",kode:"ALT"}]);
  assert.deepEqual(draft.menuIds, []);
  assert.deepEqual(draft.dates, []);
  assert.equal(draft.omitted,true);
});
