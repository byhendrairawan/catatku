// Akses database untuk bot lewat PostgREST (REST API Supabase) dengan kunci
// service role. Dipisah sebagai antarmuka supaya logika bot bisa diuji tanpa
// server (lihat bot_test.ts).

import type { Summary } from "./summary.ts";

export interface Link {
  user_id: string;
  chat_id: number;
  tg_name: string;
  inbox_pubkey: string;
  summary_enabled: boolean;
  daily: boolean;
  daily_hour: number;
  weekly: boolean;
  budget_alert: boolean;
  bill_alert: boolean;
  tz_offset_min: number;
}

export interface Store {
  linkByChat(chatId: number): Promise<Link | null>;
  links(): Promise<Link[]>;
  redeem(code: string, chatId: number, name: string): Promise<string | null>;
  unlink(userId: string): Promise<void>;
  /** false bila [updateId] sudah pernah masuk (Telegram mengirim ulang). */
  addInbox(
    userId: string,
    kind: "text" | "receipt",
    blob: string,
    updateId?: number,
  ): Promise<boolean>;
  inboxCount(userId: string): Promise<number>;
  /** Menghapus kiriman terakhir yang belum diambil aplikasi. */
  dropLastInbox(userId: string, since: Date): Promise<boolean>;
  summary(userId: string): Promise<Summary | null>;
  /** true bila kunci ini belum pernah tercatat (pesan boleh dikirim). */
  markSent(userId: string, key: string): Promise<boolean>;
  setBotUsername(username: string): Promise<void>;
  cleanup(now: Date): Promise<void>;
}

export class RestStore implements Store {
  constructor(
    private readonly rest: string,
    private readonly key: string,
    private readonly bearer?: string,
  ) {}

  private async req(
    path: string,
    init: RequestInit & { prefer?: string } = {},
  ): Promise<Response> {
    const h = new Headers(init.headers);
    h.set("apikey", this.key);
    // Kunci baru (sb_secret_…) bukan JWT: cukup di header apikey.
    const bearer = this.bearer ??
      (this.key.startsWith("sb_") ? null : this.key);
    if (bearer) h.set("Authorization", `Bearer ${bearer}`);
    h.set("Content-Type", "application/json");
    if (init.prefer) h.set("Prefer", init.prefer);
    const res = await fetch(`${this.rest}/${path}`, { ...init, headers: h });
    if (!res.ok) {
      throw new Error(`DB ${res.status} ${path}: ${await res.text()}`);
    }
    return res;
  }

  private async rows<T>(path: string): Promise<T[]> {
    return (await this.req(path)).json();
  }

  async linkByChat(chatId: number) {
    const r = await this.rows<Link>(
      `telegram_links?chat_id=eq.${chatId}&select=*`,
    );
    return r[0] ?? null;
  }

  links() {
    return this.rows<Link>("telegram_links?select=*&order=user_id");
  }

  async redeem(code: string, chatId: number, name: string) {
    const res = await this.req("rpc/telegram_redeem", {
      method: "POST",
      body: JSON.stringify({ p_code: code, p_chat_id: chatId, p_name: name }),
    });
    return (await res.json()) as string | null;
  }

  async unlink(userId: string) {
    await this.req(`telegram_links?user_id=eq.${userId}`, { method: "DELETE" });
  }

  async addInbox(
    userId: string,
    kind: "text" | "receipt",
    blob: string,
    updateId?: number,
  ) {
    // Nomor update Telegram unik per pengguna: kiriman ulang dari Telegram
    // (balasan bot terlalu lama) diabaikan, bukan tercatat dua kali.
    const dedupe = updateId !== undefined;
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
          ...(dedupe ? { update_id: updateId } : {}),
        }),
        prefer: dedupe
          ? "resolution=ignore-duplicates,return=representation"
          : "return=representation",
      },
    );
    // Dicatat supaya /batal membatalkan kiriman terakhir yang benar-benar
    // terakhir, bukan kiriman lama yang kebetulan belum diambil aplikasi.
    const [row] = (await res.json()) as { id: string }[];
    if (row) await this.markSent(userId, `inbox:${row.id}`);
    return row !== undefined;
  }

  async inboxCount(userId: string) {
    const res = await this.req(
      `telegram_inbox?user_id=eq.${userId}&select=id`,
      { method: "HEAD", prefer: "count=exact" },
    );
    const range = res.headers.get("Content-Range") ?? "*/0";
    return Number(range.split("/")[1]) || 0;
  }

  async dropLastInbox(userId: string, since: Date) {
    // Hanya kiriman paling akhir. Bila aplikasi sudah mengambilnya, tidak ada
    // yang dibatalkan, walaupun kiriman yang lebih lama masih menunggu.
    const r = await this.rows<{ key: string }>(
      `telegram_sent?user_id=eq.${userId}&key=like.inbox:*` +
        `&sent_at=gte.${since.toISOString()}&select=key&order=sent_at.desc&limit=1`,
    );
    if (!r.length) return false;
    const key = r[0].key;
    const del = await this.req(
      `telegram_inbox?id=eq.${key.slice(6)}&user_id=eq.${userId}`,
      { method: "DELETE", prefer: "return=representation" },
    );
    await this.req(
      `telegram_sent?user_id=eq.${userId}&key=eq.${encodeURIComponent(key)}`,
      { method: "DELETE" },
    );
    return ((await del.json()) as unknown[]).length > 0;
  }

  async summary(userId: string) {
    const r = await this.rows<{ data: Summary }>(
      `telegram_summary?user_id=eq.${userId}&select=data`,
    );
    return r[0]?.data ?? null;
  }

  async markSent(userId: string, key: string) {
    const res = await this.req("telegram_sent?on_conflict=user_id,key", {
      method: "POST",
      body: JSON.stringify({ user_id: userId, key }),
      prefer: "resolution=ignore-duplicates,return=representation",
    });
    return ((await res.json()) as unknown[]).length > 0;
  }

  async setBotUsername(username: string) {
    await this.req("telegram_bot?on_conflict=id", {
      method: "POST",
      body: JSON.stringify({ id: true, username }),
      prefer: "resolution=merge-duplicates,return=minimal",
    });
  }

  async cleanup(now: Date) {
    const ago = (d: number) =>
      new Date(now.getTime() - d * 864e5).toISOString();
    await this.req(`telegram_link_codes?expires_at=lt.${now.toISOString()}`, {
      method: "DELETE",
    });
    // Kiriman yang tidak pernah diambil aplikasi (mis. kunci sudah berganti).
    await this.req(`telegram_inbox?created_at=lt.${ago(60)}`, {
      method: "DELETE",
    });
    // Peringatan anggaran disimpan lebih lama: anggaran tahunan atau custom
    // bisa berjalan lebih dari 90 hari, dan peringatannya tidak boleh terkirim
    // ulang di tengah periode.
    await this.req(
      `telegram_sent?sent_at=lt.${ago(90)}&key=not.like.budget:*`,
      { method: "DELETE" },
    );
    await this.req(`telegram_sent?sent_at=lt.${ago(400)}`, {
      method: "DELETE",
    });
  }
}
