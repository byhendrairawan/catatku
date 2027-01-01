// Edge Function "telegram-bot" untuk Celengin.
//
//   POST /telegram-bot          webhook dari Telegram (dicek dengan secret token)
//   POST /telegram-bot/cron     dipanggil pg_cron tiap jam (header x-cron-secret)
//   GET  /telegram-bot/setup    memasang webhook + menu perintah (?key=CRON_SECRET)
//
// Rahasia yang perlu diisi (supabase secrets set ...):
//   TELEGRAM_BOT_TOKEN       token dari @BotFather
//   TELEGRAM_WEBHOOK_SECRET  teks acak, dicocokkan dengan header dari Telegram
//   CRON_SECRET              teks acak untuk /cron dan /setup
//   GEMINI_API_KEY           (opsional) untuk membaca foto struk
// SUPABASE_URL dan kunci service role sudah tersedia otomatis.
// Deploy dengan --no-verify-jwt (Telegram tidak mengirim JWT Supabase).

import { type Deps, handleUpdate, runCron } from "./lib/bot.ts";
import { geminiReader } from "./lib/receipt.ts";
import { RestStore } from "./lib/store.ts";
import { BotApi, COMMANDS, ensureCommands } from "./lib/telegram.ts";

function env(name: string): string {
  return Deno.env.get(name) ?? "";
}

function serviceKey(): string {
  const legacy = env("SUPABASE_SERVICE_ROLE_KEY");
  if (legacy) return legacy;
  try {
    const keys = JSON.parse(env("SUPABASE_SECRET_KEYS") || "{}");
    return keys.default ?? Object.values(keys)[0] ?? "";
  } catch {
    return "";
  }
}

/** Perbandingan teks yang waktunya tidak bergantung pada isi. */
function same(a: string, b: string): boolean {
  if (!a || !b || a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

function deps(): Deps {
  const gemini = env("GEMINI_API_KEY");
  return {
    store: new RestStore(
      env("REST_URL") || `${env("SUPABASE_URL")}/rest/v1`,
      serviceKey(),
      env("REST_BEARER") || undefined,
    ),
    tg: new BotApi(env("TELEGRAM_BOT_TOKEN")),
    readReceipt: gemini
      ? geminiReader(gemini, env("GEMINI_MODEL") || undefined)
      : undefined,
  };
}

Deno.serve(async (req) => {
  const url = new URL(req.url);
  const path = url.pathname.replace(/\/+$/, "");
  const cron = env("CRON_SECRET");

  if (path.endsWith("/setup")) {
    if (!same(url.searchParams.get("key") ?? "", cron)) {
      return new Response("Kunci salah", { status: 403 });
    }
    const d = deps();
    const api = d.tg as BotApi;
    const hook = `${env("SUPABASE_URL")}/functions/v1/telegram-bot`;
    await api.call("setWebhook", {
      url: hook,
      secret_token: env("TELEGRAM_WEBHOOK_SECRET"),
      allowed_updates: ["message"],
      drop_pending_updates: true,
    });
    await api.call("setMyCommands", { commands: COMMANDS });
    await api.call("setMyDescription", {
      description:
        'Catat keuangan ke aplikasi Celengin langsung dari chat: ketik "makan 25rb" atau kirim foto struk.',
    });
    const me = await api.call("getMe", {});
    await d.store.setBotUsername(me.username);
    return Response.json({ ok: true, bot: `@${me.username}`, webhook: hook });
  }

  if (req.method !== "POST") {
    return new Response("Celengin bot", { status: 200 });
  }

  if (path.endsWith("/cron")) {
    if (!same(req.headers.get("x-cron-secret") ?? "", cron)) {
      return new Response("Kunci salah", { status: 403 });
    }
    const d = deps();
    const sent = await runCron(d);
    try {
      await ensureCommands(d.tg as BotApi);
    } catch (e) {
      console.error("menu", e);
    }
    return Response.json({ ok: true, sent });
  }

  const secret = req.headers.get("x-telegram-bot-api-secret-token") ?? "";
  if (!same(secret, env("TELEGRAM_WEBHOOK_SECRET"))) {
    return new Response("Kunci salah", { status: 403 });
  }
  try {
    await handleUpdate(await req.json(), deps());
  } catch (e) {
    // Tetap 200 supaya Telegram tidak mengirim ulang pesan yang sama terus.
    console.error("update", e);
  }
  return Response.json({ ok: true });
});
