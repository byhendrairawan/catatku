-- Celengin: jadwal pengingat bot Telegram (tiap jam, menit ke-5).
-- Jalankan di Supabase › SQL Editor SETELAH Edge Function telegram-bot
-- di-deploy. Ganti dua nilai di bawah:
--   PROJECT_REF  = id proyek, mis. tsbxbqbahgalenvhmhkk
--   CRON_SECRET  = nilai yang sama dengan secret CRON_SECRET di Edge Function
-- Aman dijalankan berulang (rahasia lama diganti).

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Simpan alamat dan kunci di Vault (terenkripsi), bukan di teks jadwal.
select vault.create_secret('https://PROJECT_REF.supabase.co/functions/v1/telegram-bot/cron', 'catatku_bot_cron_url')
  where not exists (select 1 from vault.secrets where name = 'catatku_bot_cron_url');
select vault.create_secret('CRON_SECRET', 'catatku_bot_cron_secret')
  where not exists (select 1 from vault.secrets where name = 'catatku_bot_cron_secret');
-- Bila sudah ada dan ingin diganti:
-- select vault.update_secret((select id from vault.secrets where name = 'catatku_bot_cron_secret'), 'NILAI_BARU');

select cron.unschedule('catatku-bot') where exists (select 1 from cron.job where jobname = 'catatku-bot');
select cron.schedule(
  'catatku-bot',
  '5 * * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'catatku_bot_cron_url'),
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'catatku_bot_cron_secret')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $$
);

-- Cek hasil beberapa jam kemudian:
-- select status_code, content from net._http_response order by created desc limit 5;
