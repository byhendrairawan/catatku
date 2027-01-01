// @ts-nocheck
// Celengin bot Telegram (gabungan semua berkas supabase/functions/telegram-bot, v1.95.0).
// Untuk deploy lewat editor Dashboard Supabase (satu berkas). Buat ulang:
//   cd supabase/functions/telegram-bot && deno bundle -o bundle/index.ts index.ts (lalu tambah @ts-nocheck)
// lib/keywords.ts
var KEYWORDS = {
  "Orang tua & keluarga": [
    "orang tua",
    "ortu",
    "nafkah",
  ],
  "Hari raya": [
    "lebaran",
    "natal",
    "imlek",
    "nyepi",
    "waisak",
  ],
  "Hajatan": [
    "hajatan",
  ],
  "Ibadah": [
    "ibadah",
  ],
  "Pekerjaan": [
    "coworking",
  ],
  "Iklan & promosi": [
    "iklan",
    "promosi",
  ],
  "Hobi & kerajinan": [
    "hobi",
    "kerajinan",
  ],
  "Pasangan & kencan": [
    "pasangan",
    "pacar",
  ],
  "Royalti & lisensi": [
    "royalti",
  ],
  "Dokumen & surat": [
    "paspor",
    "skck",
    "notaris",
    "legalisir",
  ],
  "Dapat arisan": [
    "dapat arisan",
    "menang arisan",
  ],
  "Bantuan & subsidi": [
    "bantuan pemerintah",
  ],
  "Makanan": [
    "makan",
    "nasi",
    "bakso",
    "mie",
    "sarapan",
    "siang",
    "malam",
    "ayam",
    "warteg",
    "gofood",
    "grabfood",
    "snack",
    "jajan",
  ],
  "Kopi": [
    "kopi",
    "coffee",
    "starbucks",
    "latte",
    "teh",
    "boba",
  ],
  "Rokok": [
    "rokok",
    "sigaret",
    "kretek",
    "surya",
    "sampoerna",
    "djarum",
  ],
  "Perawatan diri": [
    "sabun",
    "sampo",
    "odol",
    "parfum",
    "cukur",
  ],
  "Kebersihan & laundry": [
    "laundry",
    "deterjen",
    "cuci",
  ],
  "Langganan": [
    "langganan",
    "subscription",
    "premium",
  ],
  "Biaya bank & admin": [
    "biaya admin",
    "fee",
    "admin",
  ],
  "Sepeda": [
    "sepeda",
    "gowes",
  ],
  "Olahraga": [
    "gym",
    "olahraga",
    "futsal",
  ],
  "Belanja": [
    "belanja",
    "indomaret",
    "alfamart",
    "supermarket",
    "shopee",
    "tokopedia",
    "sabun",
    "pasar",
  ],
  "Transportasi": [
    "bensin",
    "pertalite",
    "pertamax",
    "parkir",
    "tol",
    "gojek",
    "grab",
    "ojek",
    "taksi",
    "kereta",
    "krl",
    "bus",
    "angkot",
  ],
  "Listrik": [
    "listrik",
    "pln",
    "token",
  ],
  "Internet & Pulsa": [
    "pulsa",
    "kuota",
    "internet",
    "wifi",
    "indihome",
    "paket data",
  ],
  "Tagihan": [
    "tagihan",
    "bpjs",
    "pdam",
    "air",
    "cicilan",
    "iuran",
  ],
  "Rumah": [
    "kos",
    "kost",
    "sewa",
    "kontrakan",
    "rumah",
  ],
  "Hiburan": [
    "nonton",
    "bioskop",
    "netflix",
    "spotify",
    "konser",
    "game",
  ],
  "Kesehatan": [
    "obat",
    "apotek",
    "dokter",
    "klinik",
    "vitamin",
    "rumah sakit",
  ],
  "Pakaian": [
    "baju",
    "celana",
    "sepatu",
    "kaos",
    "jaket",
  ],
  "Pendidikan": [
    "buku",
    "kursus",
    "sekolah",
    "kuliah",
    "spp",
  ],
  "Hadiah": [
    "kado",
    "hadiah",
    "sumbangan",
    "sedekah",
    "infak",
    "zakat",
  ],
  "Gaji": [
    "gaji",
    "salary",
    "payroll",
  ],
  "Bonus": [
    "bonus",
    "thr",
    "insentif",
  ],
  "Bonus penjualan": [
    "penjualan",
    "komisi",
    "fee",
  ],
  "Lembur": [
    "lembur",
  ],
  "Sampingan": [
    "freelance",
    "proyek",
    "sampingan",
    "jualan",
  ],
  "Investasi": [
    "dividen",
    "bunga",
    "investasi",
  ],
};
var INCOME_HINTS = [
  "gaji",
  "bonus",
  "thr",
  "komisi",
  "terima",
  "dapat",
  "masuk",
  "lembur",
  "dividen",
  "jual",
  "royalti",
  "penjualan",
  "freelance",
  "fee",
  "insentif",
  "salary",
];
var EXPENSE_HINTS = [
  "fee transfer",
  "fee bank",
  "fee top up",
  "biaya",
  "admin bank",
  "beli ",
  "bayar ",
  "gaji art ",
  "gaji pembantu",
  "gaji sopir",
  "bagi thr",
  "kasih thr",
  "thr keponakan",
  "thr ponakan",
  "thr buat",
  "thr untuk",
];

// lib/parse.ts
var AMOUNT_RE =
  /(\d+(?:[.,]\d+)*)\s*(?:(rb|ribu|k|jt|juta|miliar|milyar|mlr|m)(?:(?<=rb|k|jt)(\d{1,3})(?![a-z0-9]))?(?:an)?(?![a-z])|(?:an)?\b)/gi;
function valueOf(x) {
  const base = toAmount(x[1], x[2]);
  if (x[3] === void 0) return base;
  return base +
    Math.round(Number(x[3]) * toAmount("1", x[2]) / 10 ** x[3].length);
}
function phoneLike(x) {
  return x[2] === void 0 && /^0\d{6,}$|^\d{14,}$/.test(x[1]);
}
var MAX_AMOUNT = 4503599627370496;
var INCOME_CATS = /* @__PURE__ */ new Set([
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
function toAmount(num, unit) {
  const decimal = /^\d{1,3},\d+$/.test(num) &&
    /^(?:jt|juta|m|mlr|miliar|milyar)$/i.test(unit ?? "");
  const n = (decimal ? num : num.replace(/[.,](?=\d{3}\b)/g, "")).replaceAll(
    ",",
    ".",
  );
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
function guessCategory(lower, kind) {
  for (const [name, words] of Object.entries(KEYWORDS)) {
    if (INCOME_CATS.has(name) !== (kind === "income")) continue;
    if (words.some((w) => new RegExp(`\\b${w}`).test(lower))) return name;
  }
  return null;
}
function cleanMemo(words) {
  return words.replace(/^[+-]\s*/, "").replace(/(^|\s)[+-](?=\s|$)/g, " ")
    .replace(/\s+/g, " ").trim();
}
function moneyMatches(raw) {
  const ms = [
    ...raw.matchAll(AMOUNT_RE),
  ];
  const meter = (i) => {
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
  const money2 = rest.some((x) => x[2] !== void 0 || toAmount(x[1]) >= 1e3);
  return money2 ? rest : ms.filter((x) => !phoneLike(x));
}
function onlyCount(part) {
  const ms = [
    ...part.matchAll(AMOUNT_RE),
  ];
  return ms.length > 0 &&
    ms.every((x) => x[2] === void 0 && toAmount(x[1]) < 1e3);
}
var STARTS_WITH_AMOUNT = /^\s*(?:rp\.?\s*)?\d/i;
var WHOLE_HINTS = /* @__PURE__ */ new Set([
  "fee",
  "thr",
]);
function hasWord(text, w) {
  return new RegExp(
    `(?<![a-z0-9])${w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(?![a-z0-9])`,
  ).test(text);
}
function parseQuick(text) {
  const raw = text.trim();
  if (!raw) return null;
  const ms = moneyMatches(raw);
  if (ms.length === 0) return null;
  const score = valueOf;
  const m = ms.reduce((a, b) => {
    const au = a[2] !== void 0, bu = b[2] !== void 0;
    if (au !== bu) return bu ? b : a;
    return score(b) >= score(a) ? b : a;
  });
  let first = ms.indexOf(m), last = first;
  const joined = (a, b) =>
    toAmount("1", a[2]) > toAmount("1", b[2]) && toAmount("1", b[2]) > 1 &&
    score(b) < toAmount("1", a[2]) &&
    raw.substring((a.index ?? 0) + a[0].length, b.index).trim() === "";
  while (first > 0 && joined(ms[first - 1], ms[first])) first--;
  while (last < ms.length - 1 && joined(ms[last], ms[last + 1])) last++;
  let amount = ms.slice(first, last + 1).reduce((n, x) => n + score(x), 0);
  const next = ms[last + 1];
  if (next && ms[last][2] !== void 0 && next[2] === void 0) {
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
  const words = (raw.substring(0, start) + raw.substring(end)).replace(
    /\s+/g,
    " ",
  ).trim();
  const lower = raw.toLowerCase();
  let kind = raw.startsWith("+") ||
      INCOME_HINTS.some((h) =>
          WHOLE_HINTS.has(h) ? hasWord(lower, h) : lower.includes(h)
        ) && !EXPENSE_HINTS.some((h) => `${lower} `.includes(h))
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
    const alt = guessCategory(lower, "expense");
    if (alt !== null) {
      kind = "expense";
      category = alt;
    }
  }
  return {
    kind,
    amount,
    memo,
    category,
  };
}
function parseQuickMany(text) {
  const out = [];
  let carry = "";
  const parts = text.split(/\n|;|,(?!\d)|\s+(?:dan|lalu|terus)\s+/i);
  for (const [i, part] of parts.entries()) {
    const whole = carry === "" ? part : `${carry} ${part.trim()}`;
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
  if (carry !== "" && out.length > 0) {
    const p = out[out.length - 1];
    p.memo = p.memo === "" ? carry : `${p.memo}, ${carry}`;
  }
  return out;
}

// lib/seal.ts
var INFO = new TextEncoder().encode("catatku-inbox-v1");
function b64encode(bytes) {
  let s = "";
  for (let i = 0; i < bytes.length; i += 32768) {
    s += String.fromCharCode(...bytes.subarray(i, i + 32768));
  }
  return btoa(s);
}
function b64decode(s) {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
async function aesKey(shared, ephPub, recipient) {
  const ikm = await crypto.subtle.importKey("raw", shared, "HKDF", false, [
    "deriveKey",
  ]);
  const salt = new Uint8Array(64);
  salt.set(ephPub, 0);
  salt.set(recipient, 32);
  return crypto.subtle.deriveKey(
    {
      name: "HKDF",
      hash: "SHA-256",
      salt,
      info: INFO,
    },
    ikm,
    {
      name: "AES-GCM",
      length: 256,
    },
    false,
    [
      "encrypt",
      "decrypt",
    ],
  );
}
async function seal(plain, recipientB64) {
  const recipient = b64decode(recipientB64);
  if (recipient.length !== 32) throw new Error("Kunci publik tidak sah");
  const pub = await crypto.subtle.importKey(
    "raw",
    recipient,
    {
      name: "X25519",
    },
    false,
    [],
  );
  const eph = await crypto.subtle.generateKey(
    {
      name: "X25519",
    },
    true,
    [
      "deriveBits",
    ],
  );
  const ephPub = new Uint8Array(
    await crypto.subtle.exportKey("raw", eph.publicKey),
  );
  const shared = await crypto.subtle.deriveBits(
    {
      name: "X25519",
      public: pub,
    },
    eph.privateKey,
    256,
  );
  const key = await aesKey(shared, ephPub, recipient);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(
    await crypto.subtle.encrypt(
      {
        name: "AES-GCM",
        iv,
      },
      key,
      new TextEncoder().encode(plain),
    ),
  );
  const out = new Uint8Array(1 + 32 + 12 + ct.length);
  out[0] = 1;
  out.set(ephPub, 1);
  out.set(iv, 33);
  out.set(ct, 45);
  return b64encode(out);
}

// lib/summary.ts
function esc(t) {
  return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}
function money(v, cur = "Rp") {
  const neg = v < 0;
  const s = Math.abs(Math.round(v)).toString().replace(
    /\B(?=(\d{3})+(?!\d))/g,
    ".",
  );
  return `${neg ? "-" : ""}${esc(cur)}${s}`;
}
var HARI = [
  "Minggu",
  "Senin",
  "Selasa",
  "Rabu",
  "Kamis",
  "Jumat",
  "Sabtu",
];
var BULAN = [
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
function tanggal(ymd, withDay = true) {
  const [y, m, d] = ymd.split("-").map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  const base = `${d} ${BULAN[m - 1]}`;
  return withDay ? `${HARI[dt.getUTCDay()]}, ${base}` : base;
}
function localNow(now, offsetMin) {
  const l = new Date(now.getTime() + offsetMin * 6e4);
  const ymd = l.toISOString().slice(0, 10);
  return {
    ymd,
    hour: l.getUTCHours(),
    weekday: l.getUTCDay(),
  };
}
function addDays(ymd, n) {
  const [y, m, d] = ymd.split("-").map(Number);
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}
function freshness(s, now, offsetMin) {
  const at = new Date(s.at);
  const l = localNow(at, offsetMin);
  const hm = new Date(at.getTime() + offsetMin * 6e4).toISOString().slice(
    11,
    16,
  ).replace(":", ".");
  const today = localNow(now, offsetMin).ymd;
  if (l.ymd === today) return `Data per hari ini ${hm}`;
  if (l.ymd === addDays(today, -1)) return `Data per kemarin ${hm}`;
  return `Data per ${
    tanggal(l.ymd, false)
  } ${hm}. Buka Celengin supaya terbaru`;
}
function topLines(top, cur, n = 3) {
  return top.slice(0, n).map(([name, v]) =>
    `  \u2022 ${esc(name)}: ${money(v, cur)}`
  ).join("\n");
}
function saldoText(s) {
  const lines = s.accounts.slice(0, 10).map((a) =>
    `\u2022 ${esc(a.n)}: ${money(a.b, s.cur)}`
  );
  return `\u{1F4B0} <b>Total saldo: ${money(s.total, s.cur)}</b>
${lines.join("\n")}`;
}
function dayText(s, ymd, label) {
  const d = s.days.find((x) => x.d === ymd);
  if (!d) {
    return `\u{1F4C5} <b>${label}</b> (${tanggal(ymd)})
Belum ada data dari aplikasi untuk hari ini.`;
  }
  const parts = [
    `\u{1F4C5} <b>${label}</b> (${tanggal(ymd)})`,
    `Keluar: ${money(d.out, s.cur)}`,
    `Masuk: ${money(d.in, s.cur)}`,
  ];
  if (d.top.length) {
    parts.push(`Terbesar:
${topLines(d.top, s.cur)}`);
  }
  return parts.join("\n");
}
function monthText(s) {
  const m = s.month;
  const parts = [
    `\u{1F5D3} <b>${esc(m.label)}</b>`,
    `Keluar: ${money(m.out, s.cur)}`,
    `Masuk: ${money(m.in, s.cur)}`,
    `Selisih: ${money(m.in - m.out, s.cur)}`,
  ];
  if (m.safe > 0) {
    parts.push(
      `Aman dibelanjakan \xB1${
        money(m.safe, s.cur)
      }/hari (${m.daysLeft} hari lagi)`,
    );
  }
  if (m.top.length) {
    parts.push(`Terbesar:
${topLines(m.top, s.cur, 5)}`);
  }
  return parts.join("\n");
}
function budgetText(s) {
  if (!s.budgets.length) {
    return "Belum ada anggaran. Buat di tab Rencana pada aplikasi.";
  }
  const lines = s.budgets.map((b) => {
    const pct = b.cap > 0 ? Math.round(b.spent / b.cap * 100) : 0;
    const left = b.cap - b.spent;
    const icon = pct >= 100
      ? "\u{1F534}"
      : pct >= 80
      ? "\u{1F7E0}"
      : "\u{1F7E2}";
    return left >= 0
      ? `${icon} ${esc(b.n)}: sisa ${money(left, s.cur)} dari ${
        money(b.cap, s.cur)
      } (${pct}%)`
      : `${icon} ${esc(b.n)}: lewat ${money(-left, s.cur)} dari ${
        money(b.cap, s.cur)
      }`;
  });
  return `\u{1F4CA} <b>Anggaran</b>
${lines.join("\n")}`;
}
function billsText(s, today, days = 14) {
  const until = addDays(today, days);
  const list = s.bills.filter((b) => b.d >= today && b.d <= until);
  if (!list.length) {
    return `\u{1F9FE} Tidak ada tagihan dalam ${days} hari ke depan.`;
  }
  const lines = list.slice(0, 15).map((b) => {
    const when = b.d === today
      ? "hari ini"
      : b.d === addDays(today, 1)
      ? "besok"
      : tanggal(b.d);
    return `\u2022 ${when}: ${esc(b.n)} ${money(b.amt, s.cur)}`;
  });
  return `\u{1F9FE} <b>Tagihan ${days} hari ke depan</b>
${lines.join("\n")}`;
}
function dailyReport(s, today, pending) {
  const parts = [
    dayText(s, today, "Ringkasan hari ini"),
  ];
  const sameMonth = s.month.from && s.month.to
    ? s.month.from <= today && today <= s.month.to
    : s.today.slice(0, 7) === today.slice(0, 7);
  if (sameMonth) {
    parts.push(
      `Bulan ini keluar ${money(s.month.out, s.cur)}${
        s.month.safe > 0 ? `, aman \xB1${money(s.month.safe, s.cur)}/hari` : ""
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
function thisWeekText(s, today) {
  const w = s.weeks.find((x) => x.from <= today && today <= x.to);
  if (!w) {
    return "\u{1F4C8} Belum ada data minggu ini dari aplikasi. Buka Celengin sekali supaya ringkasannya terkirim.";
  }
  const parts = [
    `\u{1F4C8} <b>Minggu ini</b> (${tanggal(w.from, false)}\u2013${
      tanggal(w.to, false)
    })`,
    `Keluar: ${money(w.out, s.cur)}`,
    `Masuk: ${money(w.in, s.cur)}`,
  ];
  if (w.top.length) {
    parts.push(`Terbesar:
${topLines(w.top, s.cur)}`);
  }
  return parts.join("\n");
}
function weeklyReport(s, today) {
  const lastEnd = addDays(today, -1);
  const w = s.weeks.find((x) => x.to === lastEnd) ?? // Ringkasan lama: hanya minggu yang berakhir dalam 7 hari terakhir.
    s.weeks.find((x) => x.to < today && x.to >= addDays(today, -7));
  if (!w) return null;
  const parts = [
    `\u{1F4C8} <b>Ringkasan minggu lalu</b> (${tanggal(w.from, false)}\u2013${
      tanggal(w.to, false)
    })`,
    `Keluar: ${money(w.out, s.cur)}`,
    `Masuk: ${money(w.in, s.cur)}`,
  ];
  if (w.top.length) {
    parts.push(`Terbesar:
${topLines(w.top, s.cur)}`);
  }
  const prev = s.weeks.find((x) => x.to === addDays(w.from, -1));
  if (prev && prev.out > 0) {
    const ch = Math.round((w.out - prev.out) / prev.out * 100);
    parts.push(
      `${ch >= 0 ? "Naik" : "Turun"} ${
        Math.abs(ch)
      }% dibanding minggu sebelumnya.`,
    );
  }
  return parts.join("\n");
}
function monthlyReport(s, today) {
  const ended = (to) => !!to && to < today && to >= addDays(today, -3);
  const m = ended(s.prev?.to) ? s.prev : ended(s.month.to)
    ? {
      ...s.month,
      from: s.month.from,
      to: s.month.to,
    }
    : null;
  if (!m) return null;
  const parts = [
    `\u{1F5D3} <b>Laporan ${esc(m.label)}</b>`,
    `Keluar: ${money(m.out, s.cur)}`,
    `Masuk: ${money(m.in, s.cur)}`,
    `Selisih: ${money(m.in - m.out, s.cur)}`,
  ];
  if (m.top.length) {
    parts.push(`Terbesar:
${topLines(m.top, s.cur, 5)}`);
  }
  if (m.in > 0 && m.in >= m.out) {
    parts.push(
      `Tersisa ${Math.round((m.in - m.out) / m.in * 100)}% dari pemasukan.`,
    );
  }
  return {
    to: m.to,
    text: parts.join("\n"),
  };
}

// lib/bot.ts
var MAX_INBOX = 300;
var MAX_TEXT = 2e3;
var MAX_PHOTO = 11e5;
var MAX_DOWNLOAD = 8e6;
var MAX_PENDING_PHOTO = 30;
var MAX_CRON_ITEMS = 100;
var HELP = [
  "\u{1F4DD} <b>Mencatat</b>: kirim pesan seperti",
  "  \u2022 <code>makan siang 25rb</code>",
  "  \u2022 <code>gaji 8jt</code>",
  "  \u2022 <code>kopi 18rb, parkir 2rb</code> (beberapa sekaligus)",
  "  \u2022 kirim <b>foto struk</b> (boleh dengan keterangan)",
  "Satuan: rb = ribu, jt = juta, M = miliar.",
  "Catatan masuk ke Celengin saat aplikasi dibuka dan sinkron.",
  "",
  '\u{1F4CA} <b>Cek cepat</b> (aktifkan "Ringkasan untuk bot" di aplikasi):',
  "/saldo \xB7 /hariini \xB7 /mingguini \xB7 /bulanini \xB7 /budget \xB7 /tagihan",
  "",
  "/ubah <code>kopi 20rb</code> mengganti kiriman terakhir \xB7 /batal membatalkannya",
  "/putus memutuskan akun",
].join("\n");
var NOT_YOU =
  "\u26A0\uFE0F Catatan yang kamu kirim ke sini masuk ke akun Celengin pembuat kode ini. Bukan kamu yang membuat kodenya? Kirim /putus sekarang.";
var NOT_LINKED = [
  "Halo! Aku bot Celengin. Hubungkan dulu dengan akunmu:",
  "1. Buka Celengin \u203A Pengaturan \u203A Bot Telegram (perlu masuk Sinkronisasi).",
  "2. Ketuk <b>Buat kode</b>, lalu kirim ke sini: <code>/start KODE</code>",
].join("\n");
var NEED_SUMMARY = [
  "Perintah ini butuh ringkasan dari aplikasi.",
  "Aktifkan di Celengin \u203A Pengaturan \u203A Bot Telegram \u203A <b>Ringkasan untuk bot</b>, lalu buka aplikasi sekali supaya ringkasannya terkirim.",
].join("\n");
function kindLabel(q) {
  return q.kind === "income" ? "\u2795 Masuk" : "\u2796 Keluar";
}
function quickLine(q) {
  const what = q.memo ? ` \xB7 ${esc(q.memo)}` : "";
  const cat = q.category ? ` (${esc(q.category)})` : "";
  return `${kindLabel(q)} ${money(q.amount)}${what}${cat}`;
}
function command(text) {
  const m = text.trim().match(/^\/([a-zA-Z_]+)(?:@\w+)?(?:\s+([\s\S]*))?$/);
  return m
    ? [
      m[1].toLowerCase(),
      (m[2] ?? "").trim(),
    ]
    : null;
}
async function handleUpdate(u, d) {
  const msg = u.message;
  if (!msg) return;
  if (msg.chat.type !== "private") return;
  const chat = msg.chat.id;
  const say = (html) => d.tg.send(chat, html);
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
        "Kode salah atau sudah kedaluwarsa (berlaku 15 menit). Buat kode baru di Celengin \u203A Pengaturan \u203A Bot Telegram.",
      );
    }
    return say(`\u2705 Terhubung dengan Celengin!

${NOT_YOU}

${HELP}`);
  }
  const link = await d.store.linkByChat(chat);
  if (!link) return say(NOT_LINKED);
  if (cmd) return runCommand(cmd[0], link, d, say, cmd[1], msg, u.update_id);
  if (msg.photo || isImageDoc(msg)) {
    return receipt(msg, link, d, say, u.update_id);
  }
  if (msg.text) return record(msg, link, d, say, u.update_id);
  return say(
    msg.voice || msg.audio || msg.video_note
      ? "Aku belum bisa mendengar pesan suara. Ketik saja, mis. <code>makan siang 25rb</code>, atau kirim foto struk."
      : "Aku hanya membaca teks dan foto struk. Contoh: <code>makan siang 25rb</code>\n\nKetik /bantuan untuk semua perintah.",
  );
}
function isImageDoc(m) {
  return !!m.document?.mime_type?.startsWith("image/");
}
async function inboxFull(link, d, say) {
  if (await d.store.inboxCount(link.user_id) < MAX_INBOX) return false;
  await say(
    `Kotak masuk penuh (${MAX_INBOX} kiriman belum diambil). Buka Celengin supaya catatannya tersimpan, lalu coba lagi.`,
  );
  return true;
}
async function record(msg, link, d, say, updateId, replaced = false) {
  const text = (msg.text ?? "").slice(0, MAX_TEXT);
  const items = parseQuickMany(text);
  if (!items.length) {
    return say(
      `Aku belum menemukan nominalnya. Contoh: <code>makan siang 25rb</code>

Ketik /bantuan untuk semua perintah.`,
    );
  }
  if (await inboxFull(link, d, say)) return;
  const at = new Date(msg.date * 1e3).toISOString();
  const blob = await seal(
    JSON.stringify({
      t: "text",
      text,
      at,
    }),
    link.inbox_pubkey,
  );
  if (!await d.store.addInbox(link.user_id, "text", blob, updateId)) return;
  const total = items.reduce(
    (s, q) => s + (q.kind === "income" ? q.amount : -q.amount),
    0,
  );
  const lines = items.map(quickLine);
  if (items.length > 1) lines.push(`Selisih: ${money(total)}`);
  return say(`${replaced ? "\u270F\uFE0F Diganti dengan" : "\u2705 Dicatat"}:
${lines.join("\n")}

<i>Masuk ke Celengin saat aplikasi dibuka. Kategori disesuaikan dengan kategorimu. Salah? /batal</i>`);
}
async function receipt(msg, link, d, say, updateId) {
  if (await inboxFull(link, d, say)) return;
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
  let photo = null;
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
    at: new Date(msg.date * 1e3).toISOString(),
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
    return say(`\u{1F9FE} Struk dicatat:
${quickLine(fromCaption)}

<i>${tail} Salah? /batal</i>`);
  }
  if (guess?.total) {
    const who = guess.merchant ? ` \xB7 ${esc(guess.merchant)}` : "";
    const when = guess.date ? ` (${guess.date})` : "";
    return say(
      `\u{1F9FE} Struk terbaca: \u2796 Keluar ${money(guess.total)}${who}${when}

<i>${tail} Periksa lagi di aplikasi. Salah? /batal</i>`,
    );
  }
  return say(
    `\u{1F9FE} Foto struk diterima.${
      keepPhoto
        ? " Aplikasi akan membacanya saat dibuka (otomatis di HP), atau kamu isi nominalnya di Pengaturan \u203A Bot Telegram \u203A Kotak masuk."
        : ` ${tail}`
    }

<i>Tips: tambahkan keterangan seperti "belanja 125rb" supaya langsung tercatat.</i>`,
  );
}
async function runCommand(name, link, d, say, arg = "", msg, updateId) {
  const now = d.now?.() ?? /* @__PURE__ */ new Date();
  switch (name) {
    case "start":
    case "bantuan":
    case "help":
      return say(`Akun Celengin sudah terhubung.

${HELP}`);
    case "batal": {
      const ok = await d.store.dropLastInbox(
        link.user_id,
        new Date(now.getTime() - 864e5),
      );
      return say(
        ok
          ? "\u21A9\uFE0F Kiriman terakhir dibatalkan."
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
      return record(
        {
          ...msg,
          text: arg,
        },
        link,
        d,
        say,
        updateId,
        true,
      );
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
        ? `
${pending} kiriman dari Telegram belum masuk hitungan.`
        : "";
      return say(`${body}

<i>${freshness(s, now, link.tz_offset_min)}.${note}</i>`);
    }
    default:
      return say(`Perintah tidak dikenal.

${HELP}`);
  }
}
async function runCron(d) {
  const now = d.now?.() ?? /* @__PURE__ */ new Date();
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
async function cronFor(link, now, d) {
  const { ymd: today, hour, weekday } = localNow(now, link.tz_offset_min);
  const out = [];
  const once = (key) => d.store.markSent(link.user_id, key);
  const s = link.summary_enabled ? await d.store.summary(link.user_id) : null;
  if (s && link.bill_alert && hour === 8) {
    const due = s.bills.filter((b) =>
      b.d === today || b.d === addDays(today, 1)
    ).slice(0, MAX_CRON_ITEMS);
    const fresh = [];
    for (const b of due) {
      if (await once(`bill:${b.id}:${b.d}`)) fresh.push(b);
    }
    if (fresh.length) {
      out.push(`\u{1F9FE} <b>Pengingat tagihan</b>
${
        fresh.map((b) =>
          `\u2022 ${b.d === today ? "Hari ini" : "Besok"}: ${esc(b.n)} ${
            money(b.amt, s.cur)
          }`
        ).join("\n")
      }`);
    }
  }
  if (s && link.budget_alert && hour >= 7 && hour <= 21) {
    const warn = [];
    for (const b of s.budgets.slice(0, MAX_CRON_ITEMS)) {
      if (b.cap <= 0 || b.to < today) continue;
      const r = b.spent / b.cap;
      const base = `budget:${b.id}:${b.from}`;
      if (r >= 1) {
        const first = await once(`${base}:100`);
        await once(`${base}:80`);
        if (first) {
          warn.push(
            `\u{1F534} Anggaran <b>${esc(b.n)}</b> terlampaui: ${
              money(b.spent, s.cur)
            } dari ${money(b.cap, s.cur)}.`,
          );
        }
      } else if (r >= 0.8 && await once(`${base}:80`)) {
        warn.push(
          `\u{1F7E0} Anggaran <b>${esc(b.n)}</b> sudah ${
            Math.round(r * 100)
          }% terpakai. Sisa ${money(b.cap - b.spent, s.cur)}.`,
        );
      }
    }
    if (warn.length) out.push(warn.join("\n"));
  }
  if (hour === link.daily_hour) {
    const mr = s && link.weekly ? monthlyReport(s, today) : null;
    if (mr && await once(`monthly:${mr.to}`)) out.push(mr.text);
    if (s && link.weekly && weekday === 1 && await once(`weekly:${today}`)) {
      const w = weeklyReport(s, today);
      if (w) out.push(w);
    }
    if (link.daily && await once(`daily:${today}`)) {
      if (s) {
        out.push(dailyReport(s, today, await d.store.inboxCount(link.user_id)));
      } else {
        out.push(
          "\u{1F319} Sudah catat pengeluaran hari ini? Balas saja pesan ini, mis. <code>makan malam 30rb</code>.",
        );
      }
    }
  }
  for (const m of out) await d.tg.send(link.chat_id, m);
  return out.length;
}

// lib/receipt.ts
var PROMPT =
  'Ini foto struk belanja dari Indonesia. Balas JSON saja: {"total": angka total yang dibayar dalam rupiah tanpa titik/koma (null bila tidak terbaca), "merchant": nama toko (string, boleh kosong), "date": tanggal transaksi format YYYY-MM-DD (null bila tidak ada)}. Bila foto bukan struk/nota, balas {"total": null, "merchant": "", "date": null}.';
function geminiReader(apiKey, model = "gemini-flash-latest") {
  return async (photo, mime) => {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
      {
        // Telegram mengirim ulang pesan bila balasan terlalu lama.
        signal: AbortSignal.timeout(2e4),
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify({
          contents: [
            {
              parts: [
                {
                  inline_data: {
                    mime_type: mime,
                    data: b64encode(photo),
                  },
                },
                {
                  text: PROMPT,
                },
              ],
            },
          ],
          generationConfig: {
            responseMimeType: "application/json",
            temperature: 0,
          },
        }),
      },
    );
    if (!res.ok) {
      console.error("Gemini", res.status, await res.text());
      return null;
    }
    const j = await res.json();
    const text = j?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
    return parseGuess(text);
  };
}
function parseGuess(text) {
  try {
    const o = JSON.parse(text.replace(/^```(?:json)?|```$/g, "").trim());
    const t = typeof o.total === "number"
      ? Math.round(o.total)
      : typeof o.total === "string"
      ? Number.parseInt(o.total.replace(/\D/g, ""), 10)
      : NaN;
    const date =
      typeof o.date === "string" && /^\d{4}-\d{2}-\d{2}$/.test(o.date)
        ? o.date
        : null;
    return {
      total: Number.isFinite(t) && t > 0 && t < 1e12 ? t : null,
      merchant: typeof o.merchant === "string" ? o.merchant.slice(0, 80) : "",
      date,
    };
  } catch {
    return null;
  }
}

// lib/store.ts
var RestStore = class {
  rest;
  key;
  bearer;
  constructor(rest, key, bearer) {
    this.rest = rest;
    this.key = key;
    this.bearer = bearer;
  }
  async req(path, init = {}) {
    const h = new Headers(init.headers);
    h.set("apikey", this.key);
    const bearer = this.bearer ??
      (this.key.startsWith("sb_") ? null : this.key);
    if (bearer) h.set("Authorization", `Bearer ${bearer}`);
    h.set("Content-Type", "application/json");
    if (init.prefer) h.set("Prefer", init.prefer);
    const res = await fetch(`${this.rest}/${path}`, {
      ...init,
      headers: h,
    });
    if (!res.ok) {
      throw new Error(`DB ${res.status} ${path}: ${await res.text()}`);
    }
    return res;
  }
  async rows(path) {
    return (await this.req(path)).json();
  }
  async linkByChat(chatId) {
    const r = await this.rows(`telegram_links?chat_id=eq.${chatId}&select=*`);
    return r[0] ?? null;
  }
  links() {
    return this.rows("telegram_links?select=*&order=user_id");
  }
  async redeem(code, chatId, name) {
    const res = await this.req("rpc/telegram_redeem", {
      method: "POST",
      body: JSON.stringify({
        p_code: code,
        p_chat_id: chatId,
        p_name: name,
      }),
    });
    return await res.json();
  }
  async unlink(userId) {
    await this.req(`telegram_links?user_id=eq.${userId}`, {
      method: "DELETE",
    });
  }
  async addInbox(userId, kind, blob, updateId) {
    const dedupe = updateId !== void 0;
    const res = await this.req(
      `telegram_inbox?select=id${
        dedupe ? "&on_conflict=user_id,update_id" : ""
      }`,
      {
        method: "POST",
        body: JSON.stringify({
          user_id: userId,
          kind,
          blob,
          ...dedupe
            ? {
              update_id: updateId,
            }
            : {},
        }),
        prefer: dedupe
          ? "resolution=ignore-duplicates,return=representation"
          : "return=representation",
      },
    );
    const [row] = await res.json();
    if (row) await this.markSent(userId, `inbox:${row.id}`);
    return row !== void 0;
  }
  async inboxCount(userId) {
    const res = await this.req(
      `telegram_inbox?user_id=eq.${userId}&select=id`,
      {
        method: "HEAD",
        prefer: "count=exact",
      },
    );
    const range = res.headers.get("Content-Range") ?? "*/0";
    return Number(range.split("/")[1]) || 0;
  }
  async dropLastInbox(userId, since) {
    const r = await this.rows(
      `telegram_sent?user_id=eq.${userId}&key=like.inbox:*&sent_at=gte.${since.toISOString()}&select=key&order=sent_at.desc&limit=1`,
    );
    if (!r.length) return false;
    const key = r[0].key;
    const del = await this.req(
      `telegram_inbox?id=eq.${key.slice(6)}&user_id=eq.${userId}`,
      {
        method: "DELETE",
        prefer: "return=representation",
      },
    );
    await this.req(
      `telegram_sent?user_id=eq.${userId}&key=eq.${encodeURIComponent(key)}`,
      {
        method: "DELETE",
      },
    );
    return (await del.json()).length > 0;
  }
  async summary(userId) {
    const r = await this.rows(
      `telegram_summary?user_id=eq.${userId}&select=data`,
    );
    return r[0]?.data ?? null;
  }
  async markSent(userId, key) {
    const res = await this.req("telegram_sent?on_conflict=user_id,key", {
      method: "POST",
      body: JSON.stringify({
        user_id: userId,
        key,
      }),
      prefer: "resolution=ignore-duplicates,return=representation",
    });
    return (await res.json()).length > 0;
  }
  async setBotUsername(username) {
    await this.req("telegram_bot?on_conflict=id", {
      method: "POST",
      body: JSON.stringify({
        id: true,
        username,
      }),
      prefer: "resolution=merge-duplicates,return=minimal",
    });
  }
  async cleanup(now) {
    const ago = (d) => new Date(now.getTime() - d * 864e5).toISOString();
    await this.req(`telegram_link_codes?expires_at=lt.${now.toISOString()}`, {
      method: "DELETE",
    });
    await this.req(`telegram_inbox?created_at=lt.${ago(60)}`, {
      method: "DELETE",
    });
    await this.req(
      `telegram_sent?sent_at=lt.${ago(90)}&key=not.like.budget:*`,
      {
        method: "DELETE",
      },
    );
    await this.req(`telegram_sent?sent_at=lt.${ago(400)}`, {
      method: "DELETE",
    });
  }
};

// lib/telegram.ts
async function safeFetch(token, url, init) {
  try {
    return await fetch(url, {
      signal: AbortSignal.timeout(2e4),
      ...init,
    });
  } catch (e) {
    const m = e instanceof Error ? e.message : String(e);
    throw new Error(`Jaringan Telegram: ${m.replaceAll(token, "***")}`);
  }
}
var BotApi = class {
  token;
  constructor(token) {
    this.token = token;
  }
  async call(method, body) {
    const res = await safeFetch(
      this.token,
      `https://api.telegram.org/bot${this.token}/${method}`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
        },
        body: JSON.stringify(body),
      },
    );
    const j = await res.json();
    if (!j.ok) throw new Error(`Telegram ${method}: ${j.description}`);
    return j.result;
  }
  async send(chatId, html) {
    await this.call("sendMessage", {
      chat_id: chatId,
      text: html,
      parse_mode: "HTML",
      link_preview_options: {
        is_disabled: true,
      },
    });
  }
  async download(fileId) {
    const f = await this.call("getFile", {
      file_id: fileId,
    });
    const res = await safeFetch(
      this.token,
      `https://api.telegram.org/file/bot${this.token}/${f.file_path}`,
    );
    if (!res.ok) throw new Error(`Unduh foto gagal: ${res.status}`);
    return new Uint8Array(await res.arrayBuffer());
  }
};
var COMMANDS = [
  {
    command: "saldo",
    description: "Total saldo semua dompet",
  },
  {
    command: "hariini",
    description: "Ringkasan hari ini",
  },
  {
    command: "bulanini",
    description: "Ringkasan bulan ini",
  },
  {
    command: "budget",
    description: "Sisa anggaran",
  },
  {
    command: "tagihan",
    description: "Tagihan 14 hari ke depan",
  },
  {
    command: "mingguini",
    description: "Ringkasan minggu ini",
  },
  {
    command: "batal",
    description: "Batalkan kiriman terakhir",
  },
  {
    command: "ubah",
    description: "Ganti kiriman terakhir, mis. /ubah kopi 20rb",
  },
  {
    command: "bantuan",
    description: "Cara memakai bot",
  },
  {
    command: "putus",
    description: "Putuskan dari akun Celengin",
  },
];
async function ensureCommands(api, want = COMMANDS) {
  const have = await api.call("getMyCommands", {});
  const key = (l) =>
    JSON.stringify(l.map((c) => [
      c.command,
      c.description,
    ]));
  if (key(have ?? []) === key(want)) return false;
  await api.call("setMyCommands", {
    commands: want,
  });
  return true;
}

// index.ts
function env(name) {
  return Deno.env.get(name) ?? "";
}
function serviceKey() {
  const legacy = env("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  try {
    const keys = JSON.parse(env("SUPABASE_SECRET_KEYS") || "{}");
    return keys.default ?? Object.values(keys)[0] ?? "";
  } catch {
    return "";
  }
}
function same(a, b) {
  if (!a || !b || a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}
function deps() {
  const gemini = env("GEMINI_API_KEY");
  return {
    store: new RestStore(
      env("REST_URL") || `${env("SUPABASE_URL")}/rest/v1`,
      serviceKey(),
      env("REST_BEARER") || void 0,
    ),
    tg: new BotApi(env("TELEGRAM_BOT_TOKEN")),
    readReceipt: gemini
      ? geminiReader(gemini, env("GEMINI_MODEL") || void 0)
      : void 0,
  };
}
Deno.serve(async (req) => {
  const url = new URL(req.url);
  const path = url.pathname.replace(/\/+$/, "");
  const cron = env("CRON_SECRET");
  if (path.endsWith("/setup")) {
    if (!same(url.searchParams.get("key") ?? "", cron)) {
      return new Response("Kunci salah", {
        status: 403,
      });
    }
    const d = deps();
    const api = d.tg;
    const hook = `${env("SUPABASE_URL")}/functions/v1/telegram-bot`;
    await api.call("setWebhook", {
      url: hook,
      secret_token: env("TELEGRAM_WEBHOOK_SECRET"),
      allowed_updates: [
        "message",
      ],
      drop_pending_updates: true,
    });
    await api.call("setMyCommands", {
      commands: COMMANDS,
    });
    await api.call("setMyDescription", {
      description:
        'Catat keuangan ke aplikasi Celengin langsung dari chat: ketik "makan 25rb" atau kirim foto struk.',
    });
    const me = await api.call("getMe", {});
    await d.store.setBotUsername(me.username);
    return Response.json({
      ok: true,
      bot: `@${me.username}`,
      webhook: hook,
    });
  }
  if (req.method !== "POST") {
    return new Response("Celengin bot", {
      status: 200,
    });
  }
  if (path.endsWith("/cron")) {
    if (!same(req.headers.get("x-cron-secret") ?? "", cron)) {
      return new Response("Kunci salah", {
        status: 403,
      });
    }
    const d = deps();
    const sent = await runCron(d);
    try {
      await ensureCommands(d.tg);
    } catch (e) {
      console.error("menu", e);
    }
    return Response.json({
      ok: true,
      sent,
    });
  }
  const secret = req.headers.get("x-telegram-bot-api-secret-token") ?? "";
  if (!same(secret, env("TELEGRAM_WEBHOOK_SECRET"))) {
    return new Response("Kunci salah", {
      status: 403,
    });
  }
  try {
    await handleUpdate(await req.json(), deps());
  } catch (e) {
    console.error("update", e);
  }
  return Response.json({
    ok: true,
  });
});
