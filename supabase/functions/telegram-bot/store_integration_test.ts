// Uji RestStore terhadap Postgres + PostgREST lokal dengan supabase/telegram.sql:
//   tool/sync_test_server.sh start
//   SYNC_TEST_URL=http://localhost:3000 deno test --allow-env --allow-net
// Tanpa SYNC_TEST_URL, test ini dilewati.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { RestStore } from "./lib/store.ts";

const URL_ = Deno.env.get("SYNC_TEST_URL");
const SECRET = Deno.env.get("SYNC_TEST_JWT_SECRET") ??
  "catatku-uji-rahasia-minimal-32-karakter!!";
const A = "00000000-0000-4000-8000-00000000000a";
const B = "00000000-0000-4000-8000-00000000000b";

function b64url(b: Uint8Array | string): string {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : b;
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(
    /\//g,
    "_",
  ).replace(/=+$/, "");
}

async function jwt(claims: Record<string, unknown>): Promise<string> {
  const h = b64url(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const p = b64url(
    JSON.stringify({ ...claims, exp: Math.floor(Date.now() / 1000) + 3600 }),
  );
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(SECRET),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign(
      "HMAC",
      key,
      new TextEncoder().encode(`${h}.${p}`),
    ),
  );
  return `${h}.${p}.${b64url(sig)}`;
}

async function rpcAsUser(fn: string, body: unknown, sub = A) {
  const res = await fetch(`${URL_}/rpc/${fn}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${await jwt({ sub, role: "authenticated" })}`,
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(await res.text());
  const text = await res.text();
  return text ? JSON.parse(text) : null;
}

Deno.test({
  name: "RestStore di server sungguhan",
  ignore: !URL_,
  async fn() {
    const s = new RestStore(
      URL_!,
      "kunci",
      await jwt({ role: "service_role" }),
    );
    // Uji "hapus akun" di Flutter bisa saja sudah menghapus pengguna A.
    await rpcAsUser("test_ensure_user", { uid: A });
    await s.unlink(A);
    const pub = btoa(String.fromCharCode(...new Uint8Array(32).fill(5)));
    const code = await rpcAsUser("telegram_link_code", {
      pubkey: pub,
      tz_offset: 480,
    });
    assertEquals(await s.redeem("SALAH", 42, "x"), null);
    assertEquals(await s.redeem(code, 42, "@uji"), A);
    const l = (await s.linkByChat(42))!;
    assertEquals([l.user_id, l.tg_name, l.inbox_pubkey, l.tz_offset_min], [
      A,
      "@uji",
      pub,
      480,
    ]);
    assert((await s.links()).some((x) => x.chat_id === 42));

    // Kode milik akun lain tidak boleh merebut chat yang sudah terhubung.
    await rpcAsUser("test_ensure_user", { uid: B });
    const lain = await rpcAsUser("telegram_link_code", { pubkey: pub }, B);
    assertEquals(await s.redeem(lain, 42, "@uji"), null);
    assertEquals((await s.linkByChat(42))!.user_id, A);

    const n0 = await s.inboxCount(A);
    await s.addInbox(A, "text", "AQID");
    await s.addInbox(A, "receipt", "BAUG");
    assertEquals(await s.inboxCount(A), n0 + 2);
    // Kiriman ulang Telegram dengan nomor update yang sama diabaikan.
    const upd = Date.now();
    assertEquals(await s.addInbox(A, "text", "AQID", upd), true);
    assertEquals(await s.addInbox(A, "text", "AQID", upd), false);
    assertEquals(await s.inboxCount(A), n0 + 3);
    assertEquals(await s.dropLastInbox(A, new Date(Date.now() - 60000)), true);
    assertEquals(await s.dropLastInbox(A, new Date(Date.now() - 60000)), true);
    assertEquals(await s.inboxCount(A), n0 + 1);
    assertEquals(await s.dropLastInbox(A, new Date(Date.now() + 60000)), false);

    assertEquals(await s.markSent(A, "uji:1"), true);
    assertEquals(await s.markSent(A, "uji:1"), false);
    assertEquals(await s.summary(A), null);
    await s.setBotUsername("CatatkuUjiBot");
    await s.setBotUsername("CatatkuUjiBot");
    await s.cleanup(new Date());
    await s.unlink(A);
    assertEquals(await s.linkByChat(42), null);
  },
});
