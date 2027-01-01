// Ringkasan yang dipublikasikan aplikasi (opt-in) dan pesan yang disusun
// darinya. Bentuk data dibuat di lib/domain/bot_summary.dart.

export type Top = [string, number][];

export interface Summary {
  v: number;
  /** Waktu ringkasan dibuat (ISO, UTC). */
  at: string;
  /** Tanggal lokal saat ringkasan dibuat (YYYY-MM-DD). */
  today: string;
  cur: string;
  total: number;
  accounts: { n: string; b: number }[];
  days: { d: string; out: number; in: number; top: Top }[];
  weeks: { from: string; to: string; out: number; in: number; top: Top }[];
  month: {
    label: string;
    /** Awal dan akhir periode bulan (YYYY-MM-DD); tidak ada di ringkasan lama. */
    from?: string;
    to?: string;
    out: number;
    in: number;
    safe: number;
    daysLeft: number;
    top: Top;
  };
  /** Bulan lalu; tidak ada di ringkasan dari aplikasi versi lama. */
  prev?: {
    label: string;
    from: string;
    to: string;
    out: number;
    in: number;
    top: Top;
  };
  budgets: {
    id: string;
    n: string;
    cap: number;
    spent: number;
    from: string;
    to: string;
  }[];
  bills: { id: string; n: string; amt: number; d: string; k: string }[];
}

/** Meloloskan teks untuk parse_mode HTML Telegram. */
export function esc(t: string): string {
  return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

export function money(v: number, cur = "Rp"): string {
  const neg = v < 0;
  const s = Math.abs(Math.round(v))
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  return `${neg ? "-" : ""}${esc(cur)}${s}`;
}

const HARI = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];
const BULAN = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "Mei",
  "Jun",
  "Jul",
  "Agu",
  "Sep",
  "Okt",
  "Nov",
  "Des",
];

/** "Senin, 8 Des" dari YYYY-MM-DD. */
export function tanggal(ymd: string, withDay = true): string {
  const [y, m, d] = ymd.split("-").map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  const base = `${d} ${BULAN[m - 1]}`;
  return withDay ? `${HARI[dt.getUTCDay()]}, ${base}` : base;
}

/** Tanggal lokal (YYYY-MM-DD) dan jam lokal untuk selisih zona [offsetMin]. */
export function localNow(now: Date, offsetMin: number) {
  const l = new Date(now.getTime() + offsetMin * 60000);
  const ymd = l.toISOString().slice(0, 10);
  return { ymd, hour: l.getUTCHours(), weekday: l.getUTCDay() };
}

export function addDays(ymd: string, n: number): string {
  const [y, m, d] = ymd.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}

/** Keterangan umur ringkasan, mis. "per hari ini 14.05". */
export function freshness(s: Summary, now: Date, offsetMin: number): string {
  const at = new Date(s.at);
  const l = localNow(at, offsetMin);
  const hm = new Date(at.getTime() + offsetMin * 60000)
    .toISOString()
    .slice(11, 16)
    .replace(":", ".");
  const today = localNow(now, offsetMin).ymd;
  if (l.ymd === today) return `Data per hari ini ${hm}`;
  if (l.ymd === addDays(today, -1)) return `Data per kemarin ${hm}`;
  return `Data per ${
    tanggal(l.ymd, false)
  } ${hm}. Buka Celengin supaya terbaru`;
}

function topLines(top: Top, cur: string, n = 3): string {
  return top
    .slice(0, n)
    .map(([name, v]) => `  • ${esc(name)}: ${money(v, cur)}`)
    .join("\n");
}

export function saldoText(s: Summary): string {
  const lines = s.accounts
    .slice(0, 10)
    .map((a) => `• ${esc(a.n)}: ${money(a.b, s.cur)}`);
  return `💰 <b>Total saldo: ${money(s.total, s.cur)}</b>\n${lines.join("\n")}`;
}

export function dayText(s: Summary, ymd: string, label: string): string {
  const d = s.days.find((x) => x.d === ymd);
  if (!d) {
    return `📅 <b>${label}</b> (${
      tanggal(ymd)
    })\nBelum ada data dari aplikasi untuk hari ini.`;
  }
  const parts = [
    `📅 <b>${label}</b> (${tanggal(ymd)})`,
    `Keluar: ${money(d.out, s.cur)}`,
    `Masuk: ${money(d.in, s.cur)}`,
  ];
  if (d.top.length) parts.push(`Terbesar:\n${topLines(d.top, s.cur)}`);
  return parts.join("\n");
}

export function monthText(s: Summary): string {
  const m = s.month;
  const parts = [
    `🗓 <b>${esc(m.label)}</b>`,
    `Keluar: ${money(m.out, s.cur)}`,
    `Masuk: ${money(m.in, s.cur)}`,
    `Selisih: ${money(m.in - m.out, s.cur)}`,
  ];
  if (m.safe > 0) {
    parts.push(
      `Aman dibelanjakan ±${
        money(m.safe, s.cur)
      }/hari (${m.daysLeft} hari lagi)`,
    );
  }
  if (m.top.length) parts.push(`Terbesar:\n${topLines(m.top, s.cur, 5)}`);
  return parts.join("\n");
}

export function budgetText(s: Summary): string {
  if (!s.budgets.length) {
    return "Belum ada anggaran. Buat di tab Rencana pada aplikasi.";
  }
  const lines = s.budgets.map((b) => {
    const pct = b.cap > 0 ? Math.round((b.spent / b.cap) * 100) : 0;
    const left = b.cap - b.spent;
    const icon = pct >= 100 ? "🔴" : pct >= 80 ? "🟠" : "🟢";
    return left >= 0
      ? `${icon} ${esc(b.n)}: sisa ${money(left, s.cur)} dari ${
        money(b.cap, s.cur)
      } (${pct}%)`
      : `${icon} ${esc(b.n)}: lewat ${money(-left, s.cur)} dari ${
        money(b.cap, s.cur)
      }`;
  });
  return `📊 <b>Anggaran</b>\n${lines.join("\n")}`;
}

export function billsText(s: Summary, today: string, days = 14): string {
  const until = addDays(today, days);
  const list = s.bills.filter((b) => b.d >= today && b.d <= until);
  if (!list.length) return `🧾 Tidak ada tagihan dalam ${days} hari ke depan.`;
  const lines = list.slice(0, 15).map((b) => {
    const when = b.d === today
      ? "hari ini"
      : b.d === addDays(today, 1)
      ? "besok"
      : tanggal(b.d);
    return `• ${when}: ${esc(b.n)} ${money(b.amt, s.cur)}`;
  });
  return `🧾 <b>Tagihan ${days} hari ke depan</b>\n${lines.join("\n")}`;
}

/** Ringkasan harian untuk pengingat malam. */
export function dailyReport(
  s: Summary,
  today: string,
  pending: number,
): string {
  const parts = [dayText(s, today, "Ringkasan hari ini")];
  // Angka bulan hanya bila ringkasannya dari bulan yang sama (ringkasan lama
  // dari bulan lalu jangan disebut "bulan ini").
  // Bulan bisa mulai tanggal berapa saja (mis. tanggal 25), jadi yang
  // dibandingkan periodenya, bukan bulan kalender.
  const sameMonth = s.month.from && s.month.to
    ? s.month.from <= today && today <= s.month.to
    : s.today.slice(0, 7) === today.slice(0, 7);
  if (sameMonth) {
    parts.push(
      `Bulan ini keluar ${money(s.month.out, s.cur)}${
        s.month.safe > 0 ? `, aman ±${money(s.month.safe, s.cur)}/hari` : ""
      }.`,
    );
  }
  const tomorrow = addDays(today, 1);
  const due = s.bills.filter((b) => b.d === tomorrow);
  if (due.length) {
    parts.push(
      `Besok jatuh tempo: ${
        due.map((b) => `${esc(b.n)} ${money(b.amt, s.cur)}`).join(", ")
      }.`,
    );
  }
  if (pending > 0) {
    parts.push(
      `${pending} catatan dari Telegram belum masuk. Buka Celengin untuk menyimpannya.`,
    );
  }
  parts.push('Ada yang belum dicatat? Balas saja, mis. "bakso 15rb".');
  return parts.join("\n\n");
}

/** Ringkasan minggu lalu (dikirim hari Senin). */
/** Ringkasan minggu yang sedang berjalan, untuk /mingguini. */
export function thisWeekText(s: Summary, today: string): string {
  const w = s.weeks.find((x) => x.from <= today && today <= x.to);
  if (!w) {
    return "📈 Belum ada data minggu ini dari aplikasi. Buka Celengin sekali supaya ringkasannya terkirim.";
  }
  const parts = [
    `📈 <b>Minggu ini</b> (${tanggal(w.from, false)}–${tanggal(w.to, false)})`,
    `Keluar: ${money(w.out, s.cur)}`,
    `Masuk: ${money(w.in, s.cur)}`,
  ];
  if (w.top.length) parts.push(`Terbesar:\n${topLines(w.top, s.cur)}`);
  return parts.join("\n");
}

export function weeklyReport(s: Summary, today: string): string | null {
  const lastEnd = addDays(today, -1);
  const w = s.weeks.find((x) => x.to === lastEnd) ??
    // Ringkasan lama: hanya minggu yang berakhir dalam 7 hari terakhir.
    s.weeks.find((x) => x.to < today && x.to >= addDays(today, -7));
  if (!w) return null;
  const parts = [
    `📈 <b>Ringkasan minggu lalu</b> (${tanggal(w.from, false)}–${
      tanggal(w.to, false)
    })`,
    `Keluar: ${money(w.out, s.cur)}`,
    `Masuk: ${money(w.in, s.cur)}`,
  ];
  if (w.top.length) parts.push(`Terbesar:\n${topLines(w.top, s.cur)}`);
  const prev = s.weeks.find((x) => x.to === addDays(w.from, -1));
  if (prev && prev.out > 0) {
    const ch = Math.round(((w.out - prev.out) / prev.out) * 100);
    parts.push(
      `${ch >= 0 ? "Naik" : "Turun"} ${
        Math.abs(ch)
      }% dibanding minggu sebelumnya.`,
    );
  }
  return parts.join("\n");
}

/** Laporan bulan yang baru berakhir, dikirim di hari-hari pertama bulan baru.
 * Periode bulan bisa mulai tanggal berapa pun (tanggal gajian), jadi yang
 * dicari adalah periode yang selesai dalam tiga hari terakhir. */
export function monthlyReport(
  s: Summary,
  today: string,
): { to: string; text: string } | null {
  const ended = (to?: string) =>
    !!to && to < today && to >= addDays(today, -3);
  const m = ended(s.prev?.to)
    ? s.prev!
    : ended(s.month.to)
    ? { ...s.month, from: s.month.from!, to: s.month.to! }
    : null;
  if (!m) return null;
  const parts = [
    `🗓 <b>Laporan ${esc(m.label)}</b>`,
    `Keluar: ${money(m.out, s.cur)}`,
    `Masuk: ${money(m.in, s.cur)}`,
    `Selisih: ${money(m.in - m.out, s.cur)}`,
  ];
  if (m.top.length) parts.push(`Terbesar:\n${topLines(m.top, s.cur, 5)}`);
  if (m.in > 0 && m.in >= m.out) {
    parts.push(
      `Tersisa ${Math.round(((m.in - m.out) / m.in) * 100)}% dari pemasukan.`,
    );
  }
  return { to: m.to, text: parts.join("\n") };
}
