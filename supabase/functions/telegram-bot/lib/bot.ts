// Logika bot: pesan masuk dari Telegram dan pengingat terjadwal.

import { parseQuick, parseQuickMany, type Quick } from "./parse.ts";
import type { ReceiptReader } from "./receipt.ts";
import { b64encode, seal } from "./seal.ts";
import type { Link, Store } from "./store.ts";
import {
  addDays,
  billsText,
  budgetText,
  monthlyReport,
  dailyReport,
  dayText,
  esc,
  freshness,
  localNow,
  money,
  monthText,
  saldoText,
  type Summary,
  thisWeekText,
  weeklyReport,
} from "./summary.ts";
import type { Telegram, TgMessage, TgUpdate } from "./telegram.ts";

export interface Deps {
  store: Store;
  tg: Telegram;
  readReceipt?: ReceiptReader;
  now?: () => Date;
}

/** Batas supaya kotak masuk tidak bisa dibanjiri. */
export const MAX_INBOX = 300;
export const MAX_TEXT = 2000;
/** Foto lebih besar dari ini tidak ikut disimpan (hanya hasil bacaannya).
 * Dua kali base64 menambah 78%, dan kolom blob dibatasi 2.000.000 karakter. */
export const MAX_PHOTO = 1_100_000;
/** Berkas lebih besar dari ini tidak diunduh. */
export const MAX_DOWNLOAD = 8_000_000;
/** Foto tidak ikut disimpan bila sudah sebanyak ini kiriman yang menunggu. */
export const MAX_PENDING_PHOTO = 30;
/** Paling banyak anggaran/tagihan yang diperiksa per akun tiap jadwal, supaya
 * satu akun tidak menghabiskan waktu pengingat akun lain. */
export const MAX_CRON_ITEMS = 100;

const HELP = [
  "📝 <b>Mencatat</b>: kirim pesan seperti",
  "  • <code>makan siang 25rb</code>",
  "  • <code>gaji 8jt</code>",
  "  • <code>kopi 18rb, parkir 2rb</code> (beberapa sekaligus)",
  "  • kirim <b>foto struk</b> (boleh dengan keterangan)",
  "Satuan: rb = ribu, jt = juta, M = miliar.",
  "Catatan masuk ke Celengin saat aplikasi dibuka dan sinkron.",
  "",
  '📊 <b>Cek cepat</b> (aktifkan "Ringkasan untuk bot" di aplikasi):',
  "/saldo · /hariini · /mingguini · /bulanini · /budget · /tagihan",
  "",
  "/ubah <code>kopi 20rb</code> mengganti kiriman terakhir · /batal membatalkannya",
  "/putus memutuskan akun",
].join("\n");

const NOT_YOU =
  "⚠️ Catatan yang kamu kirim ke sini masuk ke akun Celengin pembuat kode ini. Bukan kamu yang membuat kodenya? Kirim /putus sekarang.";

const NOT_LINKED = [
  "Halo! Aku bot Celengin. Hubungkan dulu dengan akunmu:",
  "1. Buka Celengin › Pengaturan › Bot Telegram (perlu masuk Sinkronisasi).",
  "2. Ketuk <b>Buat kode</b>, lalu kirim ke sini: <code>/start KODE</code>",
].join("\n");

const NEED_SUMMARY = [
  "Perintah ini butuh ringkasan dari aplikasi.",
  "Aktifkan di Celengin › Pengaturan › Bot Telegram › <b>Ringkasan untuk bot</b>, lalu buka aplikasi sekali supaya ringkasannya terkirim.",
].join("\n");

function kindLabel(q: Quick): string {
  return q.kind === "income" ? "➕ Masuk" : "➖ Keluar";
}

function quickLine(q: Quick): string {
  const what = q.memo ? ` · ${esc(q.memo)}` : "";
  const cat = q.category ? ` (${esc(q.category)})` : "";
  return `${kindLabel(q)} ${money(q.amount)}${what}${cat}`;
}

/** Mengurai perintah "/saldo@NamaBot arg" -> ["saldo", "arg"]. */
export function command(text: string): [string, string] | null {
  const m = text.trim().match(/^\/([a-zA-Z_]+)(?:@\w+)?(?:\s+([\s\S]*))?$/);
  return m ? [m[1].toLowerCase(), (m[2] ?? "").trim()] : null;
}

export async function handleUpdate(u: TgUpdate, d: Deps): Promise<void> {
  const msg = u.message;
  if (!msg) return;
  // Hanya chat pribadi: catatan keuangan tidak untuk grup.
  if (msg.chat.type !== "private") return;
  const chat = msg.chat.id;
  const say = (html: string) => d.tg.send(chat, html);
  const cmd = msg.text ? command(msg.text) : null;

  if (cmd && (cmd[0] === "start" || cmd[0] === "hubungkan") && cmd[1]) {
    const name = msg.from?.username
      ? `@${msg.from.username}`
      : msg.from?.first_name ?? "";
    if (await d.store.linkByChat(chat)) {
      return say(
        "Chat ini sudah terhubung dengan akun Celengin. Kirim /putus dulu bila ingin menghubungkan akun lain.",
      );
    }
    const uid = await d.store.redeem(cmd[1], chat, name);
    if (!uid) {
      return say(
        "Kode salah atau sudah kedaluwarsa (berlaku 15 menit). Buat kode baru di Celengin › Pengaturan › Bot Telegram.",
      );
    }
    return say(`✅ Terhubung dengan Celengin!\n\n${NOT_YOU}\n\n${HELP}`);
  }

  const link = await d.store.linkByChat(chat);
  if (!link) return say(NOT_LINKED);

  if (cmd) return runCommand(cmd[0], link, d, say, cmd[1], msg, u.update_id);
  if (msg.photo || isImageDoc(msg)) {
    return receipt(msg, link, d, say, u.update_id);
  }
  if (msg.text) return record(msg, link, d, say, u.update_id);
  // Pesan suara, stiker, video, dan lainnya tidak dibiarkan tanpa jawaban.
  return say(
    msg.voice || msg.audio || msg.video_note
      ? "Aku belum bisa mendengar pesan suara. Ketik saja, mis. <code>makan siang 25rb</code>, atau kirim foto struk."
      : "Aku hanya membaca teks dan foto struk. Contoh: <code>makan siang 25rb</code>\n\nKetik /bantuan untuk semua perintah.",
  );
}

function isImageDoc(m: TgMessage): boolean {
  return !!m.document?.mime_type?.startsWith("image/");
}

async function inboxFull(
  link: Link,
  d: Deps,
  say: (h: string) => Promise<void>,
) {
  if (await d.store.inboxCount(link.user_id) < MAX_INBOX) return false;
  await say(
    `Kotak masuk penuh (${MAX_INBOX} kiriman belum diambil). Buka Celengin supaya catatannya tersimpan, lalu coba lagi.`,
  );
  return true;
}

async function record(
  msg: TgMessage,
  link: Link,
  d: Deps,
  say: (h: string) => Promise<void>,
  updateId?: number,
  replaced = false,
) {
  const text = (msg.text ?? "").slice(0, MAX_TEXT);
  const items = parseQuickMany(text);
  if (!items.length) {
    return say(
      `Aku belum menemukan nominalnya. Contoh: <code>makan siang 25rb</code>\n\nKetik /bantuan untuk semua perintah.`,
    );
  }
  if (await inboxFull(link, d, say)) return;
  const at = new Date(msg.date * 1000).toISOString();
  const blob = await seal(
    JSON.stringify({ t: "text", text, at }),
    link.inbox_pubkey,
  );
  // Kiriman ulang dari Telegram: sudah tercatat dan sudah dibalas.
  if (!await d.store.addInbox(link.user_id, "text", blob, updateId)) return;
  const total = items.reduce(
    (s, q) => s + (q.kind === "income" ? q.amount : -q.amount),
    0,
  );
  const lines = items.map(quickLine);
  if (items.length > 1) lines.push(`Selisih: ${money(total)}`);
  return say(
    `${replaced ? "✏️ Diganti dengan" : "✅ Dicatat"}:\n${
      lines.join("\n")
    }\n\n<i>Masuk ke Celengin saat aplikasi dibuka. Kategori disesuaikan dengan kategorimu. Salah? /batal</i>`,
  );
}

async function receipt(
  msg: TgMessage,
  link: Link,
  d: Deps,
  say: (h: string) => Promise<void>,
  updateId?: number,
) {
  if (await inboxFull(link, d, say)) return;
  // Pilih ukuran foto terbesar yang masih di bawah batas.
  const sizes = (msg.photo ?? []).slice().sort((a, b) =>
    (b.file_size ?? b.width * b.height) - (a.file_size ?? a.width * a.height)
  );
  const pick = sizes.find((s) => (s.file_size ?? 0) <= MAX_PHOTO) ??
    sizes.at(-1);
  const fileId = pick?.file_id ?? msg.document?.file_id;
  if (!fileId) return;
  if ((pick?.file_size ?? msg.document?.file_size ?? 0) > MAX_DOWNLOAD) {
    return say(
      "Fotonya terlalu besar (maksimal 8 MB). Kirim sebagai foto biasa, bukan berkas.",
    );
  }
  const mime = msg.document?.mime_type ?? "image/jpeg";
  let photo: Uint8Array | null = null;
  try {
    photo = await d.tg.download(fileId);
  } catch (e) {
    console.error("download", e);
    return say("Foto gagal diunduh dari Telegram. Coba kirim ulang.");
  }
  const caption = (msg.caption ?? "").slice(0, 500);
  const fromCaption = caption ? parseQuick(caption) : null;
  let guess = null;
  if (!fromCaption && d.readReceipt) {
    try {
      guess = await d.readReceipt(photo, mime);
    } catch (e) {
      console.error("struk", e);
    }
  }
  const small = photo.length <= MAX_PHOTO;
  const keepPhoto = small &&
    await d.store.inboxCount(link.user_id) < MAX_PENDING_PHOTO;
  const payload = {
    t: "receipt",
    at: new Date(msg.date * 1000).toISOString(),
    caption,
    total: guess?.total ?? null,
    merchant: guess?.merchant ?? "",
    date: guess?.date ?? null,
    mime,
    photo: keepPhoto ? b64encode(photo) : null,
  };
  const blob = await seal(JSON.stringify(payload), link.inbox_pubkey);
  if (!await d.store.addInbox(link.user_id, "receipt", blob, updateId)) {
    return;
  }

  const tail = keepPhoto
    ? "Foto struk ikut dilampirkan ke catatannya."
    : small
    ? "Terlalu banyak kiriman menunggu, jadi fotonya tidak disimpan. Buka Celengin supaya kiriman lama masuk."
    : "Foto terlalu besar, jadi hanya hasil bacaannya yang disimpan.";
  if (fromCaption) {
    return say(
      `🧾 Struk dicatat:\n${
        quickLine(fromCaption)
      }\n\n<i>${tail} Salah? /batal</i>`,
    );
  }
  if (guess?.total) {
    const who = guess.merchant ? ` · ${esc(guess.merchant)}` : "";
    const when = guess.date ? ` (${guess.date})` : "";
    return say(
      `🧾 Struk terbaca: ➖ Keluar ${
        money(guess.total)
      }${who}${when}\n\n<i>${tail} Periksa lagi di aplikasi. Salah? /batal</i>`,
    );
  }
  return say(
    `🧾 Foto struk diterima.${
      keepPhoto
        ? " Aplikasi akan membacanya saat dibuka (otomatis di HP), atau kamu isi nominalnya di Pengaturan › Bot Telegram › Kotak masuk."
        : ` ${tail}`
    }\n\n<i>Tips: tambahkan keterangan seperti "belanja 125rb" supaya langsung tercatat.</i>`,
  );
}

async function runCommand(
  name: string,
  link: Link,
  d: Deps,
  say: (h: string) => Promise<void>,
  arg = "",
  msg?: TgMessage,
  updateId?: number,
) {
  const now = d.now?.() ?? new Date();
  switch (name) {
    case "start":
    case "bantuan":
    case "help":
      return say(`Akun Celengin sudah terhubung.\n\n${HELP}`);
    case "batal": {
      const ok = await d.store.dropLastInbox(
        link.user_id,
        new Date(now.getTime() - 864e5),
      );
      return say(
        ok
          ? "↩️ Kiriman terakhir dibatalkan."
          : "Tidak ada kiriman yang bisa dibatalkan (sudah masuk ke aplikasi atau lebih dari 24 jam). Hapus langsung di Celengin.",
      );
    }
    case "ubah": {
      if (!arg || !msg) {
        return say(
          "Tulis catatan penggantinya, mis. <code>/ubah kopi 20rb</code>. Kiriman terakhirmu akan diganti.",
        );
      }
      if (!parseQuickMany(arg.slice(0, MAX_TEXT)).length) {
        return say(
          "Aku belum menemukan nominalnya. Contoh: <code>/ubah kopi 20rb</code>",
        );
      }
      const ok = await d.store.dropLastInbox(
        link.user_id,
        new Date(now.getTime() - 864e5),
      );
      if (!ok) {
        return say(
          "Tidak ada kiriman yang bisa diubah (sudah masuk ke aplikasi atau lebih dari 24 jam). Ubah langsung di Celengin.",
        );
      }
      return record({ ...msg, text: arg }, link, d, say, updateId, true);
    }
    case "putus":
      await d.store.unlink(link.user_id);
      return say(
        "Akun Celengin sudah diputuskan. Kiriman yang belum diambil tetap menunggu di aplikasi. Hubungkan lagi kapan saja dengan kode baru.",
      );
    case "saldo":
    case "hariini":
    case "mingguini":
    case "bulanini":
    case "budget":
    case "anggaran":
    case "tagihan": {
      const s = link.summary_enabled
        ? await d.store.summary(link.user_id)
        : null;
      if (!s) return say(NEED_SUMMARY);
      const today = localNow(now, link.tz_offset_min).ymd;
      const body = name === "saldo"
        ? saldoText(s)
        : name === "hariini"
        ? dayText(s, today, "Hari ini")
        : name === "mingguini"
        ? thisWeekText(s, today)
        : name === "bulanini"
        ? monthText(s)
        : name === "tagihan"
        ? billsText(s, today)
        : budgetText(s);
      const pending = await d.store.inboxCount(link.user_id);
      const note = pending > 0
        ? `\n${pending} kiriman dari Telegram belum masuk hitungan.`
        : "";
      return say(
        `${body}\n\n<i>${freshness(s, now, link.tz_offset_min)}.${note}</i>`,
      );
    }
    default:
      return say(`Perintah tidak dikenal.\n\n${HELP}`);
  }
}

// ------------------------------------------------------------------ jadwal

/** Dipanggil tiap jam oleh pg_cron. Mengembalikan jumlah pesan terkirim. */
export async function runCron(d: Deps): Promise<number> {
  const now = d.now?.() ?? new Date();
  let sent = 0;
  for (const link of await d.store.links()) {
    try {
      sent += await cronFor(link, now, d);
    } catch (e) {
      console.error("cron", link.user_id, e);
    }
  }
  try {
    await d.store.cleanup(now);
  } catch (e) {
    console.error("cleanup", e);
  }
  return sent;
}

export async function cronFor(link: Link, now: Date, d: Deps): Promise<number> {
  const { ymd: today, hour, weekday } = localNow(now, link.tz_offset_min);
  const out: string[] = [];
  const once = (key: string) => d.store.markSent(link.user_id, key);
  const s: Summary | null = link.summary_enabled
    ? await d.store.summary(link.user_id)
    : null;

  // Pengingat tagihan pagi hari (jam 8): jatuh tempo hari ini dan besok.
  if (s && link.bill_alert && hour === 8) {
    const due = s.bills.filter((b) =>
      b.d === today || b.d === addDays(today, 1)
    ).slice(0, MAX_CRON_ITEMS);
    const fresh = [];
    for (const b of due) {
      if (await once(`bill:${b.id}:${b.d}`)) fresh.push(b);
    }
    if (fresh.length) {
      out.push(
        `🧾 <b>Pengingat tagihan</b>\n${
          fresh.map((b) =>
            `• ${b.d === today ? "Hari ini" : "Besok"}: ${esc(b.n)} ${
              money(b.amt, s.cur)
            }`
          ).join("\n")
        }`,
      );
    }
  }

  // Peringatan anggaran (jam 7-21 supaya tidak mengganggu tidur).
  if (s && link.budget_alert && hour >= 7 && hour <= 21) {
    const warn: string[] = [];
    for (const b of s.budgets.slice(0, MAX_CRON_ITEMS)) {
      if (b.cap <= 0 || b.to < today) continue;
      const r = b.spent / b.cap;
      const base = `budget:${b.id}:${b.from}`;
      if (r >= 1) {
        const first = await once(`${base}:100`);
        await once(`${base}:80`);
        if (first) {
          warn.push(
            `🔴 Anggaran <b>${esc(b.n)}</b> terlampaui: ${
              money(b.spent, s.cur)
            } dari ${money(b.cap, s.cur)}.`,
          );
        }
      } else if (r >= 0.8 && await once(`${base}:80`)) {
        warn.push(
          `🟠 Anggaran <b>${esc(b.n)}</b> sudah ${
            Math.round(r * 100)
          }% terpakai. Sisa ${money(b.cap - b.spent, s.cur)}.`,
        );
      }
    }
    if (warn.length) out.push(warn.join("\n"));
  }

  if (hour === link.daily_hour) {
    // Laporan bulan lalu sekali di awal bulan baru, ikut pilihan laporan
    // mingguan supaya tidak perlu pengaturan baru.
    const mr = s && link.weekly ? monthlyReport(s, today) : null;
    if (mr && await once(`monthly:${mr.to}`)) out.push(mr.text);
    // Ringkasan mingguan tiap Senin, sebelum ringkasan harian.
    if (s && link.weekly && weekday === 1 && await once(`weekly:${today}`)) {
      const w = weeklyReport(s, today);
      if (w) out.push(w);
    }
    if (link.daily && await once(`daily:${today}`)) {
      if (s) {
        out.push(dailyReport(s, today, await d.store.inboxCount(link.user_id)));
      } else {
        out.push(
          "🌙 Sudah catat pengeluaran hari ini? Balas saja pesan ini, mis. <code>makan malam 30rb</code>.",
        );
      }
    }
  }

  for (const m of out) await d.tg.send(link.chat_id, m);
  return out.length;
}
