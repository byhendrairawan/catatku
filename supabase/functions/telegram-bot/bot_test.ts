// deno test --allow-env  (dari folder supabase/functions/telegram-bot)
import {
  assert,
  assertEquals,
  assertMatch,
  assertStringIncludes,
} from "jsr:@std/assert@1";
import {
  command,
  cronFor,
  handleUpdate,
  MAX_CRON_ITEMS,
  MAX_DOWNLOAD,
  MAX_INBOX,
  MAX_PENDING_PHOTO,
  MAX_PHOTO,
} from "./lib/bot.ts";
import { parseQuick, parseQuickMany, toAmount } from "./lib/parse.ts";
import { parseGuess } from "./lib/receipt.ts";
import { b64decode, b64encode, openForTest, seal } from "./lib/seal.ts";
import type { Link, Store } from "./lib/store.ts";
import {
  dailyReport,
  localNow,
  money,
  monthlyReport,
  type Summary,
} from "./lib/summary.ts";
import {
  BotApi,
  COMMANDS,
  ensureCommands,
  type Telegram,
  type TgUpdate,
} from "./lib/telegram.ts";

// ------------------------------------------------------------ alat bantu

const PKCS8_X25519 = Uint8Array.from([
  0x30,
  0x2e,
  0x02,
  0x01,
  0x00,
  0x30,
  0x05,
  0x06,
  0x03,
  0x2b,
  0x65,
  0x6e,
  0x04,
  0x22,
  0x04,
  0x20,
]);

/** Pasangan kunci X25519 dari seed 32 byte (sama seperti di aplikasi). */
export async function keyFromSeed(seed: Uint8Array) {
  const der = new Uint8Array(48);
  der.set(PKCS8_X25519);
  der.set(seed, 16);
  const priv = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "X25519" },
    true,
    ["deriveBits"],
  );
  const jwk = await crypto.subtle.exportKey("jwk", priv);
  const pub = b64encode(
    b64decode(jwk.x!.replace(/-/g, "+").replace(/_/g, "/") + "="),
  );
  return { priv, pub };
}

class MemStore implements Store {
  links_: Link[] = [];
  codes = new Map<string, string>();
  inbox: { user_id: string; kind: string; blob: string; at: Date }[] = [];
  summaries = new Map<string, Summary>();
  sent = new Set<string>();
  username = "";
  now = new Date();

  linkByChat(chatId: number) {
    return Promise.resolve(
      this.links_.find((l) => l.chat_id === chatId) ?? null,
    );
  }
  links() {
    return Promise.resolve(this.links_);
  }
  redeem(code: string, chatId: number, name: string) {
    const uid = this.codes.get(code.toUpperCase());
    if (!uid) return Promise.resolve(null);
    this.codes.delete(code.toUpperCase());
    this.links_ = this.links_.filter((l) =>
      l.chat_id !== chatId && l.user_id !== uid
    );
    this.links_.push(link({ user_id: uid, chat_id: chatId, tg_name: name }));
    return Promise.resolve(uid);
  }
  unlink(userId: string) {
    this.links_ = this.links_.filter((l) => l.user_id !== userId);
    return Promise.resolve();
  }
  updates = new Set<string>();
  addInbox(
    user_id: string,
    kind: "text" | "receipt",
    blob: string,
    updateId?: number,
  ) {
    if (updateId !== undefined) {
      const k = `${user_id}:${updateId}`;
      if (this.updates.has(k)) return Promise.resolve(false);
      this.updates.add(k);
    }
    this.inbox.push({ user_id, kind, blob, at: this.now });
    return Promise.resolve(true);
  }
  inboxCount(userId: string) {
    return Promise.resolve(
      this.inbox.filter((x) => x.user_id === userId).length,
    );
  }
  dropLastInbox(userId: string, since: Date) {
    for (let i = this.inbox.length - 1; i >= 0; i--) {
      const x = this.inbox[i];
      if (x.user_id === userId && x.at >= since) {
        this.inbox.splice(i, 1);
        return Promise.resolve(true);
      }
    }
    return Promise.resolve(false);
  }
  summary(userId: string) {
    return Promise.resolve(this.summaries.get(userId) ?? null);
  }
  markSent(userId: string, key: string) {
    const k = `${userId}|${key}`;
    const fresh = !this.sent.has(k);
    this.sent.add(k);
    return Promise.resolve(fresh);
  }
  setBotUsername(u: string) {
    this.username = u;
    return Promise.resolve();
  }
  cleanup() {
    return Promise.resolve();
  }
}

class FakeTg implements Telegram {
  out: { chat: number; html: string }[] = [];
  photo = new Uint8Array([1, 2, 3, 4]);
  send(chat: number, html: string) {
    this.out.push({ chat, html });
    return Promise.resolve();
  }
  download() {
    return Promise.resolve(this.photo);
  }
  get last() {
    return this.out.at(-1)?.html ?? "";
  }
}

let KEY: Awaited<ReturnType<typeof keyFromSeed>>;

function link(p: Partial<Link>): Link {
  return {
    user_id: "u1",
    chat_id: 100,
    tg_name: "",
    inbox_pubkey: KEY.pub,
    summary_enabled: false,
    daily: true,
    daily_hour: 20,
    weekly: true,
    budget_alert: true,
    bill_alert: true,
    tz_offset_min: 420,
    ...p,
  };
}

let updateSeq = 0;

function msg(
  text: string,
  chat = 100,
  extra: Record<string, unknown> = {},
): TgUpdate {
  return {
    update_id: ++updateSeq,
    message: {
      message_id: 1,
      date: 1765200000,
      chat: { id: chat, type: "private" },
      from: { id: chat, first_name: "Hendra", username: "hendra" },
      text,
      ...extra,
    },
  };
}

function summary(p: Partial<Summary> = {}): Summary {
  return {
    v: 1,
    at: "2026-12-08T05:00:00.000Z",
    today: "2026-12-08",
    cur: "Rp",
    total: 1500000,
    accounts: [{ n: "Tunai", b: 500000 }, { n: "BCA <utama>", b: 1000000 }],
    days: [{ d: "2026-12-08", out: 45000, in: 0, top: [["Makanan", 30000]] }],
    weeks: [
      {
        from: "2026-11-30",
        to: "2026-12-06",
        out: 700000,
        in: 0,
        top: [["Makanan", 300000]],
      },
      { from: "2026-11-23", to: "2026-11-29", out: 500000, in: 0, top: [] },
    ],
    month: {
      label: "Desember 2026",
      out: 900000,
      in: 5000000,
      safe: 120000,
      daysLeft: 23,
      top: [["Makanan", 400000]],
    },
    budgets: [
      {
        id: "b1",
        n: "Makan",
        cap: 1000000,
        spent: 850000,
        from: "2026-12-01",
        to: "2026-12-31",
      },
      {
        id: "b2",
        n: "Hiburan",
        cap: 200000,
        spent: 250000,
        from: "2026-12-01",
        to: "2026-12-31",
      },
      {
        id: "b3",
        n: "Kopi",
        cap: 300000,
        spent: 10000,
        from: "2026-12-01",
        to: "2026-12-31",
      },
    ],
    bills: [
      { id: "r1", n: "Netflix", amt: 54000, d: "2026-12-09", k: "bill" },
      { id: "r2", n: "Kos", amt: 1500000, d: "2026-12-20", k: "bill" },
    ],
    ...p,
  };
}

async function setup() {
  KEY ??= await keyFromSeed(new Uint8Array(32).fill(7));
  const store = new MemStore();
  const tg = new FakeTg();
  return {
    store,
    tg,
    d: { store, tg, now: () => new Date("2026-12-08T13:00:00Z") },
  };
}

// ------------------------------------------------------------ pengurai

Deno.test("nominal: rb, jt, M = miliar, titik ribuan, koma desimal", () => {
  assertEquals(toAmount("25", "rb"), 25000);
  assertEquals(toAmount("1,5", "jt"), 1500000);
  assertEquals(toAmount("1,250", "jt"), 1_250_000);
  assertEquals(toAmount("1.250", "jt"), 1_250_000_000);
  assertEquals(toAmount("5", "m"), 5_000_000_000);
  assertEquals(toAmount("5", "M"), 5_000_000_000);
  assertEquals(toAmount("150.000"), 150000);
  assertEquals(toAmount("2.5", "k"), 2500);
});

Deno.test("catat cepat sama dengan aplikasi", () => {
  const a = parseQuick("makan siang 25rb")!;
  assertEquals([a.kind, a.amount, a.memo, a.category], [
    "expense",
    25000,
    "makan siang",
    "Makanan",
  ]);
  const b = parseQuick("gaji 8jt")!;
  assertEquals([b.kind, b.amount, b.category], ["income", 8000000, "Gaji"]);
  assertEquals(parseQuick("makan 25rb 2 orang")!.amount, 25000);
  assertEquals(parseQuick("servis motor 1jt 500rb")!.amount, 1500000);
  assertEquals(parseQuick("servis motor 1jt 500rb")!.memo, "servis motor");
  assertEquals(parseQuick("kopi 18rb 5rb")!.amount, 18000);
  assertEquals(parseQuick("+150000 jual buku")!.kind, "income");
  assertEquals(parseQuick("halo"), null);
  const many = parseQuickMany("kopi 18rb, parkir 2rb dan roti 1,5rb");
  assertEquals(many.map((q) => q.amount), [18000, 2000, 1500]);
  assertEquals(parseQuickMany("makan siang\n25rb").length, 1);
});

Deno.test("meter, hitungan sebelum koma, dan coffee (v1.89)", () => {
  assertEquals(parseQuick("kain 2m 15rb")!.amount, 15000);
  assertEquals(parseQuick("beli kabel 10m 50rb")!.amount, 50000);
  assertEquals(parseQuick("modal 5m")!.amount, 5_000_000_000);
  assertEquals(parseQuick("1m 500jt rumah")!.amount, 1_500_000_000);
  const one = parseQuickMany("makan 2 orang, 50rb");
  assertEquals(one.map((q) => [q.amount, q.memo]), [[50000, "makan 2 orang"]]);
  assertEquals(
    parseQuickMany("makan 500, parkir 200").map((q) => q.amount),
    [500, 200],
  );
  assertEquals(
    parseQuickMany("kopi 18rb, sama teman")[0].memo,
    "kopi, sama teman",
  );
  assertEquals(parseQuick("coffee 25rb")!.kind, "expense");
  assertEquals(parseQuick("dapat thr 2jt")!.kind, "income");
});

Deno.test("jenis dan catatan sama dengan aplikasi (v1.20)", () => {
  // Kata pengeluaran mengalahkan kata pemasukan, seperti di aplikasi.
  assertEquals(parseQuick("bayar biaya terima paket 15rb")!.kind, "expense");
  assertEquals(parseQuick("terima transfer 50rb")!.kind, "income");
  // Tanda + yang tertinggal tidak masuk catatan.
  assertEquals(parseQuick("jual buku +150000")!.memo, "jual buku");
  assertEquals(parseQuick("+150000 jual buku")!.memo, "jual buku");
  // Kategori pemasukan v1.33 tidak boleh jatuh ke pengeluaran.
  const c = parseQuick("dapat arisan 1jt")!;
  assertEquals([c.kind, c.category], ["income", "Dapat arisan"]);
});

Deno.test("ringkasan harian tidak menyebut angka bulan lalu", () => {
  const old = summary({ today: "2026-11-30" });
  const msg = dailyReport(old, "2026-12-01", 0);
  assert(!msg.includes("Bulan ini keluar"));
  assertStringIncludes(
    dailyReport(summary(), "2026-12-08", 0),
    "Bulan ini keluar",
  );
});

Deno.test("perintah dengan @bot", () => {
  assertEquals(command("/saldo@CatatkuBot"), ["saldo", ""]);
  assertEquals(command("/start ABCD1234"), ["start", "ABCD1234"]);
  assertEquals(command("makan 25rb"), null);
});

Deno.test("hasil baca struk dari Gemini", () => {
  assertEquals(
    parseGuess(
      '{"total": 125500, "merchant": "Indomaret", "date": "2026-12-08"}',
    ),
    {
      total: 125500,
      merchant: "Indomaret",
      date: "2026-12-08",
    },
  );
  assertEquals(
    parseGuess(
      '```json\n{"total":"Rp 25.000","merchant":"","date":"8/12"}\n```',
    )?.total,
    25000,
  );
  assertEquals(
    parseGuess('{"total": null, "merchant": "", "date": null}')?.total,
    null,
  );
  assertEquals(parseGuess("bukan json"), null);
});

Deno.test("format uang dan zona waktu", () => {
  assertEquals(money(1234567), "Rp1.234.567");
  assertEquals(money(-500), "-Rp500");
  const l = localNow(new Date("2026-12-07T17:30:00Z"), 420);
  assertEquals([l.ymd, l.hour, l.weekday], ["2026-12-08", 0, 2]);
});

// ------------------------------------------------------------ enkripsi

Deno.test("kotak masuk terenkripsi dan bisa dibuka pemilik kunci", async () => {
  await setup();
  const blob = await seal('{"t":"text","text":"kopi 18rb"}', KEY.pub);
  assertEquals(b64decode(blob)[0], 1);
  assert(!atob(blob).includes("kopi"));
  assertEquals(
    await openForTest(blob, KEY.priv, KEY.pub),
    '{"t":"text","text":"kopi 18rb"}',
  );
  // Dua kali seal menghasilkan sandi berbeda (kunci sekali pakai).
  assert(blob !== await seal('{"t":"text","text":"kopi 18rb"}', KEY.pub));
});

// ------------------------------------------------------------ pesan

Deno.test("belum terhubung: minta kode; kode salah ditolak; kode benar menautkan", async () => {
  const { store, tg, d } = await setup();
  await handleUpdate(msg("makan 25rb"), d);
  assertStringIncludes(tg.last, "Hubungkan dulu");
  await handleUpdate(msg("/start SALAH123"), d);
  assertStringIncludes(tg.last, "kedaluwarsa");
  store.codes.set("ABCD2345", "u1");
  await handleUpdate(msg("/start abcd2345"), d);
  assertStringIncludes(tg.last, "Terhubung");
  assertEquals(store.links_[0].tg_name, "@hendra");
  assertEquals(store.inbox.length, 0);
});

Deno.test("chat yang sudah terhubung tidak bisa dialihkan dengan kode lain", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  store.codes.set("ABCD2345", "u2");
  await handleUpdate(msg("/start ABCD2345"), d);
  assertStringIncludes(tg.last, "/putus");
  assertEquals(store.links_.map((l) => l.user_id), ["u1"]);
  assert(store.codes.has("ABCD2345"));
  // Setelah diputus, kode bisa dipakai, dan pemilik chat diberi peringatan.
  await handleUpdate(msg("/putus"), d);
  await handleUpdate(msg("/start ABCD2345"), d);
  assertEquals(store.links_.map((l) => l.user_id), ["u2"]);
  assertStringIncludes(tg.last, "Bukan kamu yang membuat kodenya?");
});

Deno.test("foto: batas ukuran unduhan, blob, dan jumlah yang menunggu", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  let downloads = 0;
  const download = tg.download.bind(tg);
  tg.download = () => (downloads++, download());
  const big = {
    text: undefined,
    document: {
      file_id: "f",
      mime_type: "image/png",
      file_size: MAX_DOWNLOAD + 1,
    },
  };
  await handleUpdate(msg("", 100, big), d);
  assertEquals([downloads, store.inbox.length], [0, 0]);
  assertStringIncludes(tg.last, "terlalu besar");

  // Foto terbesar yang masih disimpan harus muat di kolom blob (2.000.000).
  tg.photo = new Uint8Array(MAX_PHOTO);
  const photo = {
    text: undefined,
    photo: [{ file_id: "f", width: 1, height: 1, file_size: MAX_PHOTO }],
  };
  await handleUpdate(msg("", 100, photo), d);
  assert(store.inbox[0].blob.length <= 2_000_000);

  tg.photo = new Uint8Array(4);
  while (store.inbox.length < MAX_PENDING_PHOTO) {
    await store.addInbox("u1", "text", "x");
  }
  await handleUpdate(msg("", 100, photo), d);
  const p = JSON.parse(
    await openForTest(store.inbox.at(-1)!.blob, KEY.priv, KEY.pub),
  );
  assertEquals(p.photo, null);
  assertStringIncludes(tg.last, "fotonya tidak disimpan");
});

Deno.test("jadwal: jumlah tagihan dan anggaran per akun dibatasi", async () => {
  const { store, d } = await setup();
  const l = link({ summary_enabled: true });
  const s = summary();
  const n = MAX_CRON_ITEMS * 3;
  s.bills = Array.from(
    { length: n },
    (_, i) => ({ ...s.bills[0], id: `r${i}`, d: "2026-12-08" }),
  );
  s.budgets = Array.from(
    { length: n },
    (_, i) => ({ ...s.budgets[1], id: `b${i}` }),
  );
  store.summaries.set("u1", s);
  await cronFor(l, new Date("2026-12-08T01:00:00Z"), d); // 08.00 WIB
  const count = (k: string) =>
    [...store.sent].filter((x) => x.includes(k)).length;
  assertEquals(count("bill:"), MAX_CRON_ITEMS);
  assertEquals(count(":100"), MAX_CRON_ITEMS);
});

Deno.test("galat jaringan tidak memuat token bot", async () => {
  const token = "123:RAHASIA";
  const asli = globalThis.fetch;
  globalThis.fetch = (u) => Promise.reject(new TypeError(`gagal (${u})`));
  try {
    await new BotApi(token).send(1, "x");
    throw new Error("seharusnya gagal");
  } catch (e) {
    assertStringIncludes(String(e), "Jaringan Telegram");
    assert(!String(e).includes("RAHASIA"));
  } finally {
    globalThis.fetch = asli;
  }
});

Deno.test("grup diabaikan", async () => {
  const { tg, d } = await setup();
  const u = msg("makan 25rb");
  u.message!.chat.type = "group";
  await handleUpdate(u, d);
  assertEquals(tg.out.length, 0);
});

Deno.test("mencatat lewat chat masuk ke kotak masuk terenkripsi", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  await handleUpdate(msg("makan siang 25rb, parkir 2rb"), d);
  assertEquals(store.inbox.length, 1);
  assertEquals(store.inbox[0].kind, "text");
  const plain = JSON.parse(
    await openForTest(store.inbox[0].blob, KEY.priv, KEY.pub),
  );
  assertEquals(plain.t, "text");
  assertEquals(plain.text, "makan siang 25rb, parkir 2rb");
  assertEquals(plain.at, new Date(1765200000 * 1000).toISOString());
  assertStringIncludes(tg.last, "Rp25.000");
  assertStringIncludes(tg.last, "Rp2.000");
  assertStringIncludes(tg.last, "Selisih: -Rp27.000");

  await handleUpdate(msg("halo bot"), d);
  assertStringIncludes(tg.last, "belum menemukan nominal");
  assertEquals(store.inbox.length, 1);

  await handleUpdate(msg("/batal"), d);
  assertStringIncludes(tg.last, "dibatalkan");
  assertEquals(store.inbox.length, 0);
  await handleUpdate(msg("/batal"), d);
  assertStringIncludes(tg.last, "Tidak ada kiriman");
});

Deno.test("/ubah mengganti kiriman terakhir", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  await handleUpdate(msg("/ubah kopi 20rb"), d);
  assertStringIncludes(tg.last, "Tidak ada kiriman yang bisa diubah");
  await handleUpdate(msg("kopi 2rb"), d);
  await handleUpdate(msg("/ubah"), d);
  assertStringIncludes(tg.last, "Tulis catatan penggantinya");
  await handleUpdate(msg("/ubah kopi"), d);
  assertStringIncludes(tg.last, "belum menemukan nominal");
  assertEquals(store.inbox.length, 1);
  await handleUpdate(msg("/ubah kopi 20rb"), d);
  assertStringIncludes(tg.last, "Diganti dengan");
  assertStringIncludes(tg.last, "Rp20.000");
  assertEquals(store.inbox.length, 1);
  const plain = JSON.parse(
    await openForTest(store.inbox[0].blob, KEY.priv, KEY.pub),
  );
  assertEquals(plain.text, "kopi 20rb");
});

Deno.test("pesan suara dan stiker tetap dijawab", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  await handleUpdate(msg("", 100, { text: undefined, voice: {} }), d);
  assertStringIncludes(tg.last, "pesan suara");
  await handleUpdate(msg("", 100, { text: undefined, sticker: {} }), d);
  assertStringIncludes(tg.last, "teks dan foto struk");
  assertEquals(store.inbox.length, 0);
});

Deno.test("nama memo diloloskan untuk HTML", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  await handleUpdate(msg("<b>kopi</b> 18rb"), d);
  assertStringIncludes(tg.last, "&lt;b&gt;kopi&lt;/b&gt;");
});

Deno.test("kotak masuk penuh menolak kiriman baru", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  for (let i = 0; i < MAX_INBOX; i++) await store.addInbox("u1", "text", "x");
  await handleUpdate(msg("kopi 18rb"), d);
  assertStringIncludes(tg.last, "penuh");
  assertEquals(store.inbox.length, MAX_INBOX);
});

Deno.test("foto struk: keterangan, Gemini, atau dibaca di aplikasi", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  const photo = {
    photo: [{ file_id: "f1", width: 100, height: 100, file_size: 4 }],
    text: undefined,
  };

  await handleUpdate(msg("", 100, { ...photo, caption: "belanja 125rb" }), d);
  let p = JSON.parse(
    await openForTest(store.inbox.at(-1)!.blob, KEY.priv, KEY.pub),
  );
  assertEquals([p.t, p.caption, p.photo], [
    "receipt",
    "belanja 125rb",
    b64encode(tg.photo),
  ]);
  assertStringIncludes(tg.last, "Rp125.000");

  const withAi = {
    ...d,
    readReceipt: () =>
      Promise.resolve({
        total: 54300,
        merchant: "Alfamart",
        date: "2026-12-08",
      }),
  };
  await handleUpdate(msg("", 100, photo), withAi);
  p = JSON.parse(
    await openForTest(store.inbox.at(-1)!.blob, KEY.priv, KEY.pub),
  );
  assertEquals([p.total, p.merchant, p.date], [
    54300,
    "Alfamart",
    "2026-12-08",
  ]);
  assertStringIncludes(tg.last, "Rp54.300");

  await handleUpdate(msg("", 100, photo), d);
  p = JSON.parse(
    await openForTest(store.inbox.at(-1)!.blob, KEY.priv, KEY.pub),
  );
  assertEquals(p.total, null);
  assertStringIncludes(tg.last, "Aplikasi akan membacanya");
  assertEquals(store.inbox.length, 3);
});

Deno.test("perintah cek cepat butuh ringkasan opt-in", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  store.summaries.set("u1", summary());
  await handleUpdate(msg("/saldo"), d);
  assertStringIncludes(tg.last, "butuh ringkasan");

  store.links_[0].summary_enabled = true;
  await handleUpdate(msg("/saldo"), d);
  assertStringIncludes(tg.last, "Rp1.500.000");
  assertStringIncludes(tg.last, "BCA &lt;utama&gt;");
  assertStringIncludes(tg.last, "Data per hari ini 12.00");

  await handleUpdate(msg("/hariini"), d);
  assertStringIncludes(tg.last, "Keluar: Rp45.000");
  await handleUpdate(msg("/budget"), d);
  assertStringIncludes(tg.last, "🟠 Makan: sisa Rp150.000");
  assertStringIncludes(tg.last, "🔴 Hiburan: lewat Rp50.000");
  await handleUpdate(msg("/tagihan"), d);
  assertStringIncludes(tg.last, "besok: Netflix Rp54.000");
  await handleUpdate(msg("/bulanini"), d);
  assertStringIncludes(tg.last, "±Rp120.000/hari");
  // Minggu berjalan belum ada di ringkasan lama.
  await handleUpdate(msg("/mingguini"), d);
  assertStringIncludes(tg.last, "Belum ada data minggu ini");
  store.summaries.set(
    "u1",
    summary({
      weeks: [{
        from: "2026-12-07",
        to: "2026-12-13",
        out: 45000,
        in: 0,
        top: [["Makanan", 30000]],
      }],
    }),
  );
  await handleUpdate(msg("/mingguini"), d);
  assertStringIncludes(tg.last, "Minggu ini");
  assertStringIncludes(tg.last, "Keluar: Rp45.000");

  await store.addInbox("u1", "text", "x");
  await handleUpdate(msg("/hariini"), d);
  assertStringIncludes(tg.last, "1 kiriman dari Telegram belum masuk");

  await handleUpdate(msg("/putus"), d);
  assertEquals(store.links_.length, 0);
});

// ------------------------------------------------------------ jadwal

Deno.test("pengingat: anggaran, tagihan, harian, mingguan, tanpa dobel", async () => {
  const { store, tg, d } = await setup();
  const l = link({ summary_enabled: true });
  store.links_.push(l);
  store.summaries.set("u1", summary());
  // 2026-12-08 08:00 WIB = 01:00 UTC (Selasa)
  const at = (h: number, day = 8) =>
    new Date(Date.UTC(2026, 11, day, h - 7, 5));

  assertEquals(await cronFor(l, at(8), d), 2); // tagihan + anggaran
  assertStringIncludes(tg.out[0].html, "Besok: Netflix");
  assertStringIncludes(tg.out[1].html, "Makan</b> sudah 85%");
  assertStringIncludes(tg.out[1].html, "Hiburan</b> terlampaui");
  assert(!tg.out[1].html.includes("Kopi"));
  assertEquals(await cronFor(l, at(9), d), 0); // tidak dobel

  // Malam: ringkasan harian (Selasa, jadi tanpa mingguan).
  assertEquals(await cronFor(l, at(20), d), 1);
  assertStringIncludes(tg.last, "Ringkasan hari ini");
  assertStringIncludes(tg.last, "Besok jatuh tempo: Netflix");
  assertEquals(await cronFor(l, at(20), d), 0);

  // Jam 03 pagi: tidak ada peringatan anggaran baru.
  store.summaries.get("u1")!.budgets[2].spent = 290000;
  assertEquals(await cronFor(l, at(3, 9), d), 0);
  assertEquals(await cronFor(l, at(10, 9), d), 1);

  // Senin 14 Des jam 20: mingguan + harian.
  const s = summary({
    weeks: [
      {
        from: "2026-12-07",
        to: "2026-12-13",
        out: 350000,
        in: 0,
        top: [["Kopi", 100000]],
      },
      { from: "2026-11-30", to: "2026-12-06", out: 700000, in: 0, top: [] },
    ],
  });
  store.summaries.set("u1", s);
  tg.out = [];
  assertEquals(await cronFor(l, at(20, 14), d), 2);
  assertStringIncludes(tg.out[0].html, "Ringkasan minggu lalu");
  assertStringIncludes(tg.out[0].html, "Turun 50%");
  assertStringIncludes(tg.out[1].html, "Belum ada data dari aplikasi");
});

Deno.test("tanpa ringkasan: hanya ajakan mencatat harian", async () => {
  const { store, tg, d } = await setup();
  const l = link({ summary_enabled: false, daily_hour: 21 });
  store.links_.push(l);
  store.summaries.set("u1", summary());
  assertEquals(await cronFor(l, new Date(Date.UTC(2026, 11, 8, 1)), d), 0);
  assertEquals(await cronFor(l, new Date(Date.UTC(2026, 11, 8, 14)), d), 1);
  assertStringIncludes(tg.last, "Sudah catat");
  const off = link({ user_id: "u2", daily: false, daily_hour: 21 });
  assertEquals(await cronFor(off, new Date(Date.UTC(2026, 11, 8, 14)), d), 0);
  assertMatch(tg.last, /makan malam/);
});

// ------------------------------------------------------------ cocok dengan Dart

/** Turunan kunci yang sama dengan InboxKey.fromVaultKey di aplikasi. */
async function keyFromVault(vaultB64: string) {
  const ikm = await crypto.subtle.importKey(
    "raw",
    b64decode(vaultB64),
    "HKDF",
    false,
    ["deriveBits"],
  );
  const seed = new Uint8Array(
    await crypto.subtle.deriveBits(
      {
        name: "HKDF",
        hash: "SHA-256",
        salt: new Uint8Array(0),
        info: new TextEncoder().encode("catatku-telegram-inbox-key-v1"),
      },
      ikm,
      256,
    ),
  );
  return keyFromSeed(seed);
}

// Vektor uji dari test/telegram_test.dart (kunci brankas 00 01 02 … 1f).
const VAULT = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=";
const DART_PUB = "6wTEbJJS0EGEZLg2UhvtJpVRhjhV6cOVCSyRiqu6dEg=";
const DART_BLOB =
  "AS2pwUarJPuZQwn71AVymOZRTCXZOnjXC+E2anO3jFBvYC6MSyczpr9em4AtBsg6mwZ/ay0HxTEVgZnQEatQI2W2cQ6P/+Mj9jetfLe/N4StVbVFahyOVibsz7g=";

Deno.test("kunci dan sandi kotak masuk cocok dengan aplikasi Dart", async () => {
  const k = await keyFromVault(VAULT);
  assertEquals(k.pub, DART_PUB);
  assertEquals(
    await openForTest(DART_BLOB, k.priv, k.pub),
    '{"t":"text","text":"kopi 18rb"}',
  );
  if (Deno.env.get("PRINT_VECTOR")) {
    console.log(
      "DENOBLOB=" +
        await seal(
          '{"t":"text","text":"makan 25rb","at":"2026-12-08T05:00:00.000Z"}',
          DART_PUB,
        ),
    );
  }
});

Deno.test("nominal campuran dan nomor HP sama dengan aplikasi", () => {
  assertEquals(parseQuick("kopi 3rb5")!.amount, 3500);
  assertEquals(parseQuick("gaji 1jt2")!.amount, 1_200_000);
  assertEquals(parseQuick("makan 2jt500rb")!.amount, 2_500_000);
  // "2jt 500" = 2,5 juta, sama dengan aplikasi dan ucapan.
  assertEquals(parseQuick("motor 2jt 500")!.amount, 2_500_000);
  assertEquals(parseQuick("motor 2jt 500")!.memo, "motor");
  assertEquals(parseQuick("parkir 1rb 500")!.amount, 1_500);
  assertEquals(parseQuick("beras 50rb 500 gram")!.amount, 50_000);
  assertEquals(parseQuick("makan 25rb 2 orang")!.amount, 25_000);
  assertEquals(parseQuick("makan 50.000an")!.amount, 50000);
  assertEquals(parseQuick("makan 50ribuan")!.amount, 50000);
  assertEquals(parseQuick("pulsa 08123456789 50000")!.amount, 50000);
  assertEquals(parseQuick("kain 2m 15rb")!.amount, 15000);
  assertEquals(toAmount("1.2.3"), 0);
  assertEquals(parseQuick(`x ${"9".repeat(400)}`), null);
});

Deno.test("tiket masuk tetap pengeluaran", () => {
  const p = parseQuick("parkir masuk mall 5rb")!;
  assertEquals(p.kind, "expense");
});

Deno.test("kiriman ulang dari Telegram tidak tercatat dua kali", async () => {
  const { store, tg, d } = await setup();
  store.links_.push(link({}));
  const u = msg("kopi 18rb");
  await handleUpdate(u, d);
  const replies = tg.out.length;
  await handleUpdate(u, d);
  assertEquals(store.inbox.length, 1);
  assertEquals(tg.out.length, replies);
  await handleUpdate(msg("kopi 18rb"), d);
  assertEquals(store.inbox.length, 2);
});

Deno.test("laporan bulan lalu dikirim sekali di awal bulan (v1.95)", async () => {
  const { store, tg, d } = await setup();
  const l = link({ summary_enabled: true });
  store.links_.push(l);
  const prev = {
    label: "Desember 2026",
    from: "2026-12-01",
    to: "2026-12-31",
    out: 3000000,
    in: 5000000,
    top: [["Makanan", 1200000]] as [string, number][],
  };
  store.summaries.set(
    "u1",
    summary({ today: "2027-01-01", budgets: [], bills: [], prev }),
  );
  // 1 Jan 2027 jam 20 WIB.
  const at = (day: number) => new Date(Date.UTC(2027, 0, day, 13, 5));
  await cronFor(l, at(1), d);
  const m = tg.out.find((x) => x.html.includes("Laporan Desember 2026"));
  assert(m);
  assertStringIncludes(m.html, "Selisih: Rp2.000.000");
  assertStringIncludes(m.html, "Tersisa 40% dari pemasukan");
  tg.out = [];
  await cronFor(l, at(2), d);
  assert(!tg.out.some((x) => x.html.includes("Laporan")));

  // Belum ada periode yang berakhir: tidak ada laporan.
  assertEquals(monthlyReport(summary({ prev }), "2026-12-08"), null);
  // Periode gajian yang berakhir kemarin juga dilaporkan.
  const s2 = summary({
    month: { ...summary().month, from: "2026-11-25", to: "2026-12-24" },
  });
  assertEquals(monthlyReport(s2, "2026-12-25")?.to, "2026-12-24");
});

Deno.test("menu perintah diperbarui hanya bila berbeda (v1.95)", async () => {
  const calls: string[] = [];
  let have: unknown = [{ command: "saldo", description: "lama" }];
  const api = {
    call(method: string, body: unknown) {
      calls.push(method);
      if (method === "getMyCommands") return Promise.resolve(have);
      have = (body as { commands: unknown }).commands;
      return Promise.resolve(true);
    },
  };
  assertEquals(await ensureCommands(api), true);
  assertEquals(calls, ["getMyCommands", "setMyCommands"]);
  assertEquals(await ensureCommands(api), false);
  assertEquals(calls.length, 3);
  assertEquals((have as unknown[]).length, COMMANDS.length);
});
