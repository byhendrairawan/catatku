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

const AMOUNT_RE =
  /(\d+(?:[.,]\d+)*)\s*(rb|ribu|k|jt|juta|miliar|milyar|mlr|m)?\b/gi;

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
    .replace(",", ".");
  const v = Number.parseFloat(n);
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
export function parseQuick(text: string): Quick | null {
  const raw = text.trim();
  if (!raw) return null;
  const ms = [...raw.matchAll(AMOUNT_RE)];
  if (ms.length === 0) return null;
  const score = (x: RegExpMatchArray) => toAmount(x[1], x[2]);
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
  const amount = ms.slice(first, last + 1).reduce((n, x) => n + score(x), 0);
  if (amount <= 0) return null;
  const start = ms[first].index ?? 0;
  const end = (ms[last].index ?? 0) + ms[last][0].length;
  const words = (raw.substring(0, start) + raw.substring(end))
    .replace(/\s+/g, " ")
    .trim();
  const lower = raw.toLowerCase();
  // Sama dengan aplikasi: kata pemasukan ("terima") kalah oleh kata
  // pengeluaran ("bayar ", "biaya").
  let kind: Kind = raw.startsWith("+") ||
      (INCOME_HINTS.some((h) => lower.includes(h)) &&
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
  }
  return { kind, amount, memo, category };
}

/** Satu pesan berisi beberapa transaksi ("makan 25rb, parkir 2rb"). */
export function parseQuickMany(text: string): Quick[] {
  const out: Quick[] = [];
  let carry = "";
  for (
    const part of text.split(/\n|;|,(?!\d)|\s+(?:dan|lalu|terus)\s+/i)
  ) {
    const whole = carry === "" ? part : `${carry} ${part.trim()}`;
    if (!/\d/.test(part)) {
      carry = whole.trim();
      continue;
    }
    carry = "";
    const p = parseQuick(whole);
    if (p) out.push(p);
  }
  return out;
}
