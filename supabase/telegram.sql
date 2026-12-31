-- Celengin: bot Telegram (jalankan sekali di Supabase › SQL Editor, SETELAH
-- supabase/sync.sql). Aman dijalankan berulang.
--
-- Prinsip privasi:
--   * Pesan yang dikirim ke bot disimpan TERENKRIPSI di kotak masuk
--     (telegram_inbox) memakai kunci publik dari aplikasi. Server tidak bisa
--     membacanya lagi; aplikasi membuka dan mencatatnya saat sinkron.
--   * Perintah /saldo, /hariini, /budget dan pengingat butuh ringkasan yang
--     bisa dibaca server (telegram_summary). Ringkasan ini HANYA ada bila
--     pengguna mengaktifkannya di aplikasi (opt-in) dan dihapus saat
--     dimatikan.
--   * Edge Function bot memakai kunci service role (melewati RLS).
--     Aplikasi hanya bisa membaca/menulis baris miliknya sendiri.

-- ------------------------------------------------------------ info bot
-- Diisi Edge Function saat /setup (nama pengguna bot untuk tautan t.me).
create table if not exists public.telegram_bot (
  id boolean primary key default true check (id),
  username text not null
);
alter table public.telegram_bot enable row level security;
drop policy if exists "semua baca" on public.telegram_bot;
create policy "semua baca" on public.telegram_bot for select to authenticated
  using (true);
revoke all on public.telegram_bot from anon, authenticated;
grant select on public.telegram_bot to authenticated;

-- ------------------------------------------------------------ tautan akun
create table if not exists public.telegram_links (
  user_id uuid primary key references auth.users on delete cascade,
  chat_id bigint not null unique,
  tg_name text not null default '',
  -- Kunci publik X25519 (base64) untuk mengenkripsi kotak masuk.
  inbox_pubkey text not null,
  -- Ringkasan untuk perintah dan pengingat (opt-in).
  summary_enabled boolean not null default false,
  daily boolean not null default true,
  daily_hour smallint not null default 20 check (daily_hour between 0 and 23),
  weekly boolean not null default true,
  budget_alert boolean not null default true,
  bill_alert boolean not null default true,
  -- Selisih zona waktu pengguna dari UTC dalam menit (WIB = 420).
  tz_offset_min smallint not null default 420
    check (tz_offset_min between -720 and 840),
  created_at timestamptz not null default now(),
  constraint telegram_links_batas check (
    length(inbox_pubkey) <= 100 and length(tg_name) <= 200
  )
);
alter table public.telegram_links enable row level security;
drop policy if exists "pemilik baca" on public.telegram_links;
create policy "pemilik baca" on public.telegram_links for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists "pemilik ubah" on public.telegram_links;
create policy "pemilik ubah" on public.telegram_links for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists "pemilik hapus" on public.telegram_links;
create policy "pemilik hapus" on public.telegram_links for delete to authenticated
  using (user_id = (select auth.uid()));
revoke all on public.telegram_links from anon, authenticated;
grant select, delete on public.telegram_links to authenticated;
-- Pengguna hanya boleh mengubah pengaturan, bukan chat_id.
grant update (inbox_pubkey, summary_enabled, daily, daily_hour, weekly,
  budget_alert, bill_alert, tz_offset_min) on public.telegram_links
  to authenticated;

-- ------------------------------------------------------------ kode tautan
create table if not exists public.telegram_link_codes (
  code text primary key,
  user_id uuid not null references auth.users on delete cascade,
  inbox_pubkey text not null check (length(inbox_pubkey) <= 100),
  tz_offset_min smallint not null default 420,
  expires_at timestamptz not null
);
-- Membuat kode baru menghapus kode lama orang yang sama.
create index if not exists telegram_link_codes_user
  on public.telegram_link_codes (user_id);
alter table public.telegram_link_codes enable row level security;
revoke all on public.telegram_link_codes from anon, authenticated;

-- Membuat kode sekali pakai (berlaku 15 menit) untuk akun yang sedang masuk.
create or replace function public.telegram_link_code(
  pubkey text, tz_offset integer default 420
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  c text;
  abc constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  rnd bytea;
  i int;
begin
  if uid is null then
    raise exception 'Belum masuk' using errcode = '28000';
  end if;
  if pubkey is null or length(pubkey) not between 40 and 100 then
    raise exception 'Kunci tidak sah' using errcode = '22023';
  end if;
  delete from public.telegram_link_codes
    where user_id = uid or expires_at < now();
  loop
    -- Byte acak dari UUID v4 (byte 0-5 dan 10-15 sepenuhnya acak).
    rnd := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    c := '';
    for i in 0..7 loop
      c := c || substr(abc, 1 + get_byte(rnd, case when i < 6 then i else i + 4 end) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.telegram_link_codes where code = c);
  end loop;
  insert into public.telegram_link_codes
    (code, user_id, inbox_pubkey, tz_offset_min, expires_at)
    values (c, uid, pubkey, greatest(-720, least(840, coalesce(tz_offset, 420))),
            now() + interval '15 minutes');
  return c;
end $$;
revoke all on function public.telegram_link_code(text, integer) from public, anon;
grant execute on function public.telegram_link_code(text, integer) to authenticated;

-- Dipanggil Edge Function (service role) saat pengguna mengirim kode ke bot.
-- Mengembalikan user_id, atau null bila kode salah/kedaluwarsa.
create or replace function public.telegram_redeem(
  p_code text, p_chat_id bigint, p_name text
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  r public.telegram_link_codes;
begin
  select * into r from public.telegram_link_codes
    where code = upper(trim(p_code)) and expires_at > now();
  -- Chat yang sudah terhubung ke akun lain tidak boleh dialihkan diam-diam
  -- (mis. lewat tautan t.me kiriman orang lain). Harus /putus dulu.
  if r.user_id is null or exists (
    select 1 from public.telegram_links
      where chat_id = p_chat_id and user_id <> r.user_id
  ) then
    return null;
  end if;
  delete from public.telegram_link_codes
    where code = r.code
    returning * into r;
  if r.user_id is null then
    return null;
  end if;
  -- Satu chat hanya untuk satu akun, satu akun hanya untuk satu chat.
  insert into public.telegram_links (user_id, chat_id, tg_name, inbox_pubkey, tz_offset_min)
    values (r.user_id, p_chat_id, left(coalesce(p_name, ''), 200), r.inbox_pubkey, r.tz_offset_min)
    on conflict (user_id) do update set
      chat_id = excluded.chat_id,
      tg_name = excluded.tg_name,
      inbox_pubkey = excluded.inbox_pubkey,
      tz_offset_min = excluded.tz_offset_min;
  return r.user_id;
end $$;
revoke all on function public.telegram_redeem(text, bigint, text)
  from public, anon, authenticated;
grant execute on function public.telegram_redeem(text, bigint, text) to service_role;

-- ------------------------------------------------------------ kotak masuk
-- Satu baris per pesan/foto dari bot, terenkripsi untuk aplikasi.
create table if not exists public.telegram_inbox (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users on delete cascade,
  kind text not null check (kind in ('text', 'receipt')),
  blob text not null check (length(blob) <= 2000000),
  created_at timestamptz not null default now()
);
create index if not exists telegram_inbox_user on public.telegram_inbox (user_id, created_at);
-- Nomor update Telegram: bila balasan bot terlalu lama, Telegram mengirim
-- ulang pesan yang sama, dan nomor ini mencegahnya tercatat dua kali.
alter table public.telegram_inbox add column if not exists update_id bigint;
create unique index if not exists telegram_inbox_update
  on public.telegram_inbox (user_id, update_id);
alter table public.telegram_inbox enable row level security;
drop policy if exists "pemilik baca" on public.telegram_inbox;
create policy "pemilik baca" on public.telegram_inbox for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists "pemilik hapus" on public.telegram_inbox;
create policy "pemilik hapus" on public.telegram_inbox for delete to authenticated
  using (user_id = (select auth.uid()));
revoke all on public.telegram_inbox from anon, authenticated;
grant select, delete on public.telegram_inbox to authenticated;

-- ------------------------------------------------------------ ringkasan
-- Ditulis aplikasi bila pengguna mengaktifkan ringkasan untuk bot.
create table if not exists public.telegram_summary (
  user_id uuid primary key default auth.uid() references auth.users on delete cascade,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  constraint telegram_summary_batas check (length(data::text) <= 65536)
);
alter table public.telegram_summary enable row level security;
drop policy if exists "pemilik" on public.telegram_summary;
create policy "pemilik" on public.telegram_summary for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
revoke all on public.telegram_summary from anon, authenticated;
grant select, insert, update, delete on public.telegram_summary to authenticated;

-- ------------------------------------------------------------ catatan kirim
-- Supaya pengingat yang sama tidak terkirim dua kali (hanya Edge Function).
create table if not exists public.telegram_sent (
  user_id uuid not null references auth.users on delete cascade,
  key text not null,
  sent_at timestamptz not null default now(),
  primary key (user_id, key)
);
alter table public.telegram_sent enable row level security;
revoke all on public.telegram_sent from anon, authenticated;

grant select, insert, update, delete on public.telegram_bot, public.telegram_links,
  public.telegram_link_codes, public.telegram_inbox, public.telegram_summary,
  public.telegram_sent to service_role;

-- Hapus akun (delete_my_account) ikut menghapus semua baris di atas lewat
-- "on delete cascade" ke auth.users.
