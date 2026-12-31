// Pengurai catat cepat untuk balasan bot. Meniru parseQuick/parseQuickMany di
// lib/domain/quick_entry.dart. Hasil di sini hanya untuk konfirmasi ke pengguna:
// aplikasi mengurai ulang teks aslinya dengan kategori milik pengguna.

import { EXPENSE_HINTS, INCOME_HINTS, KEYWORDS } from "./keywords.ts";

export type Kind = "expense" | "income";

export interface Quick {
  kind: Kind;
  amount: number;
  memo: string;
  /** Tebakan nama kategori bawaan (bisa berbeda dengan kategori pengguna). */
  category: string | null;
}

// Kelompok 1 angka, 2 satuan, 3 sisa angka di belakang satuan pendek
// ("3rb5" = 3.500, "1jt2" = 1,2 juta). Sama dengan aplikasi.
const AMOUNT_RE =
  /(\d+(?:[.,]\d+)*)\s*(?:(rb|ribu|k|jt|juta|miliar|milyar|mlr|m)(?:(?<=rb|k|jt)(\d{1,3})(?![a-z0-9]))?(?:an)?(?![a-z])|(?:an)?\b)/gi;

/** Nilai satu angka yang cocok dengan AMOUNT_RE, termasuk sisanya. */
function valueOf(x: RegExpMatchArray): number {
  const base = toAmount(x[1], x[2]);
  if (x[3] === undefined) return base;
  return base +
    Math.round(Number(x[3]) * toAmount("1", x[2]) / 10 ** x[3].length);
}

/** Nomor HP, rekening, atau token tanpa satuan, bukan nominal. */
function phoneLike(x: RegExpMatchArray): boolean {
  return x[2] === undefined && /^0\d{6,}$|^\d{14,}$/.test(x[1]);
}

const MAX_AMOUNT = 4503599627370496;

const INCOME_CATS = new Set([
  "Gaji",
  "Bonus",
  "Bonus penjualan",
  "Lembur",
  "Sampingan",
  "Investasi",
  "Dapat arisan",
  "Bantuan & subsidi",
  "Royalti & lisensi",
]);

export function toAmount(num: string, unit?: string): number {
  // "1,250 juta" = 1,25 juta: koma di depan juta atau miliar adalah desimal.
  const decimal = /^\d{1,3},\d+$/.test(num) &&
    /^(?:jt|juta|m|mlr|miliar|milyar)$/i.test(unit ?? "");
  const n = (decimal ? num : num.replace(/[.,](?=\d{3}\b)/g, ""))
    .replaceAll(",", ".");
  const v = Number(n);
  if (!Number.isFinite(v)) return 0;
  const mult = (() => {
    switch (unit?.toLowerCase()) {
      case "rb":
      case "ribu":
      case "k":
        return 1e3;
      case "jt":
      case "juta":
        return 1e6;
      // "M" = miliar, sama dengan aplikasi.
      case "m":
      case "mlr":
      case "miliar":
      case "milyar":
        return 1e9;
      default:
        return 1;
    }
  })();
  return Math.round(v * mult);
}

function guessCategory(lower: string, kind: Kind): string | null {
  for (const [name, words] of Object.entries(KEYWORDS)) {
    if (INCOME_CATS.has(name) !== (kind === "income")) continue;
    if (words.some((w) => new RegExp(`\\b${w}`).test(lower))) return name;
  }
  return null;
}

/** Membuang tanda +/- yang tertinggal di catatan ("jual buku +150000"). */
export function cleanMemo(words: string): string {
  return words.replace(/^[+-]\s*/, "").replace(/(^|\s)[+-](?=\s|$)/g, " ")
    .replace(/\s+/g, " ").trim();
}

/** Mengurai "makan siang 25rb", "gaji 8jt", "+150000 jual buku". */
/** "m" kecil berarti miliar ("modal 5m"), kecuali ada nominal lain di
 * teksnya: "kain 2m 15rb" = 2 meter kain seharga 15.000. Sama dengan app. */
function moneyMatches(raw: string): RegExpMatchArray[] {
  const ms = [...raw.matchAll(AMOUNT_RE)];
  const meter = (i: number) => {
    if (ms[i][2] !== "m") return false;
    const next = ms[i + 1];
    if (
      next &&
      raw.substring((ms[i].index ?? 0) + ms[i][0].length, next.index).trim() ===
        "" &&
      /^(?:jt|juta)$/i.test(next[2] ?? "")
    ) return false;
    return true;
  };
  const rest = ms.filter((x, i) => !meter(i) && !phoneLike(x));
  const money = rest.some((x) => x[2] !== undefined || toAmount(x[1]) >= 1000);
  return money ? rest : ms.filter((x) => !phoneLike(x));
}

/** Hanya hitungan kecil tanpa satuan ("makan 2 orang"), bukan nominal. */
function onlyCount(part: string): boolean {
  const ms = [...part.matchAll(AMOUNT_RE)];
  return ms.length > 0 &&
    ms.every((x) => x[2] === undefined && toAmount(x[1]) < 1000);
}

const STARTS_WITH_AMOUNT = /^\s*(?:rp\.?\s*)?\d/i;

/** Kata pemasukan yang harus utuh: "coffee" bukan "fee", "thrift" bukan "thr". */
const WHOLE_HINTS = new Set(["fee", "thr"]);

function hasWord(text: string, w: string): boolean {
  return new RegExp(
    `(?<![a-z0-9])${w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(?![a-z0-9])`,
  ).test(text);
}

export function parseQuick(text: string): Quick | null {
  const raw = text.trim();
  if (!raw) return null;
  const ms = moneyMatches(raw);
  if (ms.length === 0) return null;
  const score = valueOf;
  // Angka bersatuan dulu, lalu yang terbesar ("makan 25rb 2 orang" = 25.000).
  const m = ms.reduce((a, b) => {
    const au = a[2] !== undefined, bu = b[2] !== undefined;
    if (au !== bu) return bu ? b : a;
    return score(b) >= score(a) ? b : a;
  });
  // "1jt 500rb" = 1.500.000: nominal bersatuan yang berurutan, tanpa kata di
  // antaranya, dan satuannya makin kecil.
  let first = ms.indexOf(m), last = first;
  const joined = (a: RegExpMatchArray, b: RegExpMatchArray) =>
    toAmount("1", a[2]) > toAmount("1", b[2]) && toAmount("1", b[2]) > 1 &&
    score(b) < toAmount("1", a[2]) &&
    raw.substring((a.index ?? 0) + a[0].length, b.index).trim() === "";
  while (first > 0 && joined(ms[first - 1], ms[first])) first--;
  while (last < ms.length - 1 && joined(ms[last], ms[last + 1])) last++;
  let amount = ms.slice(first, last + 1).reduce((n, x) => n + score(x), 0);
  // "2jt 500" = 2,5 juta, sama dengan ucapan "2 juta 500": tiga angka tanpa
  // satuan tepat di belakangnya, di akhir teks atau sebelum tanda baca.
  const next = ms[last + 1];
  if (next && ms[last][2] !== undefined && next[2] === undefined) {
    const unit = toAmount("1", ms[last][2]);
    const gap = raw.substring(
      (ms[last].index ?? 0) + ms[last][0].length,
      next.index,
    );
    const after = raw.substring((next.index ?? 0) + next[0].length).trimStart();
    if (
      unit >= 1e3 && /^\d{3}$/.test(next[1]) && gap.trim() === "" &&
      !/^[a-z]/i.test(after)
    ) {
      amount += Math.round(Number(next[1]) * unit / 1e3);
      last++;
    }
  }
  if (amount <= 0 || amount > MAX_AMOUNT) return null;
  const start = ms[first].index ?? 0;
  const end = (ms[last].index ?? 0) + ms[last][0].length;
  const words = (raw.substring(0, start) + raw.substring(end))
    .replace(/\s+/g, " ")
    .trim();
  const lower = raw.toLowerCase();
  // Sama dengan aplikasi: kata pemasukan ("terima") kalah oleh kata
  // pengeluaran ("bayar ", "biaya").
  let kind: Kind = raw.startsWith("+") ||
      (INCOME_HINTS.some((h) =>
        WHOLE_HINTS.has(h) ? hasWord(lower, h) : lower.includes(h)
      ) &&
        !EXPENSE_HINTS.some((h) => `${lower} `.includes(h)))
    ? "income"
    : "expense";
  if (raw.startsWith("-")) kind = "expense";
  const memo = cleanMemo(words);
  let category = guessCategory(lower, kind);
  if (category === null && kind === "expense") {
    const alt = guessCategory(lower, "income");
    if (alt !== null) {
      kind = "income";
      category = alt;
    }
  } else if (category === null && !raw.startsWith("+")) {
    // "tiket masuk 50rb": tebakan pemasukan dari "masuk", tapi yang cocok
    // kategori pengeluaran. Sama dengan aplikasi.
    const alt = guessCategory(lower, "expense");
    if (alt !== null) {
      kind = "expense";
      category = alt;
    }
  }
  return { kind, amount, memo, category };
}

/** Satu pesan berisi beberapa transaksi ("makan 25rb, parkir 2rb"). */
export function parseQuickMany(text: string): Quick[] {
  const out: Quick[] = [];
  let carry = "";
  const parts = text.split(/\n|;|,(?!\d)|\s+(?:dan|lalu|terus)\s+/i);
  for (const [i, part] of parts.entries()) {
    const whole = carry === "" ? part : `${carry} ${part.trim()}`;
    // "makan 2 orang, 50rb" satu catatan; "kopi 18rb, 2 gelas" juga.
    const count = onlyCount(part) &&
      (i + 1 < parts.length
        ? STARTS_WITH_AMOUNT.test(parts[i + 1])
        : out.length > 0 && STARTS_WITH_AMOUNT.test(part));
    if (!/\d/.test(part) || count) {
      carry = whole.trim();
      continue;
    }
    carry = "";
    const p = parseQuick(whole);
    if (p) out.push(p);
  }
  // Potongan terakhir tanpa nominal melengkapi catatan terakhir.
  if (carry !== "" && out.length > 0) {
    const p = out[out.length - 1];
    p.memo = p.memo === "" ? carry : `${p.memo}, ${carry}`;
  }
  return out;
}
