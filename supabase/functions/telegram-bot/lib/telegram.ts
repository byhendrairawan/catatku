// Klien Bot API Telegram yang dipakai bot (sebagian kecil saja).

export interface TgUser {
  id: number;
  first_name?: string;
  username?: string;
}

export interface TgPhotoSize {
  file_id: string;
  width: number;
  height: number;
  file_size?: number;
}

export interface TgMessage {
  message_id: number;
  date: number;
  chat: { id: number; type: string };
  from?: TgUser;
  text?: string;
  caption?: string;
  photo?: TgPhotoSize[];
  document?: { file_id: string; mime_type?: string; file_size?: number };
  voice?: unknown;
  audio?: unknown;
  video?: unknown;
  video_note?: unknown;
  sticker?: unknown;
  animation?: unknown;
  location?: unknown;
  contact?: unknown;
}

export interface TgUpdate {
  update_id: number;
  message?: TgMessage;
}

export interface Telegram {
  send(chatId: number, html: string): Promise<void>;
  /** Mengunduh file (foto) sebagai byte. */
  download(fileId: string): Promise<Uint8Array>;
}

/** fetch yang tidak membocorkan token bot: pesan galat jaringan memuat alamat
 * lengkap, dan galat itu ditulis ke log. */
async function safeFetch(
  token: string,
  url: string,
  init?: RequestInit,
): Promise<Response> {
  try {
    // Batas waktu: Telegram mengirim ulang pesan bila balasan terlalu lama,
    // dan kiriman yang sama bisa tercatat dua kali.
    return await fetch(url, { signal: AbortSignal.timeout(20_000), ...init });
  } catch (e) {
    const m = e instanceof Error ? e.message : String(e);
    throw new Error(`Jaringan Telegram: ${m.replaceAll(token, "***")}`);
  }
}

export class BotApi implements Telegram {
  constructor(private readonly token: string) {}

  async call(method: string, body: unknown): Promise<any> {
    const res = await safeFetch(
      this.token,
      `https://api.telegram.org/bot${this.token}/${method}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      },
    );
    const j = await res.json();
    if (!j.ok) throw new Error(`Telegram ${method}: ${j.description}`);
    return j.result;
  }

  async send(chatId: number, html: string) {
    await this.call("sendMessage", {
      chat_id: chatId,
      text: html,
      parse_mode: "HTML",
      link_preview_options: { is_disabled: true },
    });
  }

  async download(fileId: string) {
    const f = await this.call("getFile", { file_id: fileId });
    const res = await safeFetch(
      this.token,
      `https://api.telegram.org/file/bot${this.token}/${f.file_path}`,
    );
    if (!res.ok) throw new Error(`Unduh foto gagal: ${res.status}`);
    return new Uint8Array(await res.arrayBuffer());
  }
}

/** Daftar perintah yang muncul di menu Telegram. */
export const COMMANDS = [
  { command: "saldo", description: "Total saldo semua dompet" },
  { command: "hariini", description: "Ringkasan hari ini" },
  { command: "bulanini", description: "Ringkasan bulan ini" },
  { command: "budget", description: "Sisa anggaran" },
  { command: "tagihan", description: "Tagihan 14 hari ke depan" },
  { command: "mingguini", description: "Ringkasan minggu ini" },
  { command: "batal", description: "Batalkan kiriman terakhir" },
  {
    command: "ubah",
    description: "Ganti kiriman terakhir, mis. /ubah kopi 20rb",
  },
  { command: "bantuan", description: "Cara memakai bot" },
  { command: "putus", description: "Putuskan dari akun Celengin" },
];

type Cmd = { command: string; description: string };

/** Memasang menu perintah bila yang terpasang di Telegram berbeda dari
 * [COMMANDS], supaya perintah baru muncul tanpa memanggil /setup lagi.
 * Mengembalikan true bila menu diganti. */
export async function ensureCommands(
  api: { call(method: string, body: unknown): Promise<any> },
  want: Cmd[] = COMMANDS,
): Promise<boolean> {
  const have = (await api.call("getMyCommands", {})) as Cmd[] | null;
  const key = (l: Cmd[]) =>
    JSON.stringify(l.map((c) => [c.command, c.description]));
  if (key(have ?? []) === key(want)) return false;
  await api.call("setMyCommands", { commands: want });
  return true;
}
