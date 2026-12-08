// Provider requests and database calls are intercepted. No WhatsApp messages leave this test.
Deno.test("owner verification, per-shop sends and incoming webhook routing", async () => {
  const shop = "71000000-0000-4000-8000-000000000001";
  const hook = "72000000-0000-4000-8000-000000000001";
  const original = globalThis.fetch;
  const expect = (value: unknown, label: string) => {
    if (!value) throw Error(label);
  };
  const calls: { path: string; method: string; shop: string | null; body: Record<string, unknown> }[] = [];
  const tokens: string[] = [];
  let deviceNumber = "628111111111", second = false;
  const shopB = "71000000-0000-4000-8000-000000000002";
  const env = {
    SUPABASE_URL: "http://unit.test",
    SUPABASE_SERVICE_ROLE_KEY: "test-service-key",
    SUPABASE_ANON_KEY: "test-public-key",
  };
  const oldEnv = Object.fromEntries(Object.keys(env).map((key) => [key, Deno.env.get(key)]));
  for (const [key, value] of Object.entries(env)) Deno.env.set(key, value);
  try {
    globalThis.fetch = async (input, init) => {
      const req = new Request(input, init), url = new URL(req.url), p = url.pathname;
      if (url.hostname === "api.fonnte.com") {
        tokens.push(req.headers.get("authorization") ?? "");
        return Response.json(
          p === "/device"
            ? { status: true, device: deviceNumber, device_status: "connect" }
            : { status: true },
        );
      }
      if (url.hostname !== "unit.test") throw Error("Unmocked host");
      const raw = await req.text(), body = raw ? JSON.parse(raw) : {};
      calls.push({ path: p, method: req.method, shop: url.searchParams.get("shop_id"), body });
      let result: unknown;
      if (p === "/auth/v1/user") result = { id: shop, aud: "authenticated", email: "demo@example.test" };
      else if (p.endsWith("/rpc/my_role")) result = "Admin";
      else if (p.endsWith("/rpc/shop_wa_connect")) result = null;
      else if (p.endsWith("/rpc/shop_wa_sender")) {
        result = { token: body.p_shop === shop ? "fixture-a" : "fixture-b" };
      } else if (p.endsWith("/rpc/shop_wa_receiver")) {
        result = body.p_hook === hook && body.p_number === "628111111111" ? shop : null;
      } else if (p.endsWith("/catering_shops")) result = [{ id: shop, name: "Shop A", slug: "shop-a" }];
      else if (p.endsWith("/wa_outbox")) {
        result = req.method === "GET"
          ? [{ id: 1 }]
          : req.method === "PATCH" && body.status === "sending"
          ? [{ id: 1, to_number: "628000000000", body: "test" }]
          : null;
      } else if (p.endsWith("/wa_inbox")) result = null;
      else if (p.endsWith("/menus")) result = [{ kode: "AYAM", nama: "Ayam", harga: 10000 }];
      else throw Error("Unmocked path " + p);
      return Response.json(result);
    };
    const { connect } = await import("../functions/wa-connect/handler.ts");
    const { send } = await import("../functions/send-wa/handler.ts");
    const { inbound } = await import("../functions/wa-inbound/handler.ts");
    const post = (body: unknown, suffix = "") =>
      new Request("http://unit.test/edge" + suffix, {
        method: "POST",
        headers: { Authorization: "Bearer test", "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
    expect(
      (await connect(post({ shop, number: "08111111111", token: "fixture-a" }))).ok,
      "verified device should save",
    );
    deviceNumber = "628999999999";
    expect(
      (await connect(post({ shop, number: "08111111111", token: "fixture-a" }))).status === 400,
      "mismatch must fail",
    );
    expect(
      calls.filter((c) => c.path.endsWith("/shop_wa_connect")).length === 1,
      "only verified token saved",
    );
    for (const current of [shop, shopB]) {
      expect((await send(post({ shop: current }))).ok, "send should succeed");
      expect(tokens.at(-1) === (second ? "fixture-b" : "fixture-a"), "wrong sender token");
      expect(
        calls.some((c) =>
          c.path.endsWith("/wa_outbox") && c.method === "PATCH" && c.shop === "eq." + current &&
          c.body.status === "sending"
        ),
        "unscoped claim",
      );
      second = true;
    }
    const incoming = { sender: "628000000000", device: "628111111111", message: "MENU", inboxid: "fixture" };
    expect(
      (await inbound(post({ ...incoming, device: "628111111112" }, "?hook=" + hook))).status === 403,
      "reject wrong device",
    );
    await inbound(post({ ...incoming, message: "MENU @shop-b" }, "?hook=" + hook));
    expect(!calls.some((c) => c.path.endsWith("/wa_inbox")), "tag cannot redirect across shops");
    const accepted = await inbound(post(incoming, "?hook=" + hook));
    expect(
      accepted.ok &&
        calls.some((c) => c.path.endsWith("/wa_outbox") && c.method === "POST" && c.body.shop_id === shop),
      "reply scoped to receiving device",
    );
  } finally {
    globalThis.fetch = original;
    for (const [key, value] of Object.entries(oldEnv)) {
      if (value === undefined) Deno.env.delete(key);
      else Deno.env.set(key, value);
    }
  }
});
