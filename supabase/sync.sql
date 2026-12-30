-- Celengin: sinkronisasi terenkripsi (jalankan sekali di Supabase › SQL Editor).
-- Server hanya menyimpan data yang sudah dienkripsi di perangkat (AES-256-GCM).

create table if not exists public.vault_meta (
  user_id uuid primary key default auth.uid() references auth.users on delete cascade,
  salt text not null,
  check_blob text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.vault_items (
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  tbl text not null,
  id text not null,
  blob text not null,
  client_updated_at timestamptz not null,
  server_ts timestamptz not null default now(),
  primary key (user_id, tbl, id)
);
create index if not exists vault_items_pull on public.vault_items (user_id, server_ts);

-- Waktu server selalu diisi ulang saat ditulis (untuk tarikan bertahap).
create or replace function public.vault_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.server_ts := now();
  return new;
end $$;
drop trigger if exists vault_items_touch on public.vault_items;
create trigger vault_items_touch before insert or update on public.vault_items
  for each row execute function public.vault_touch();

-- Hanya pemilik yang bisa membaca/menulis datanya sendiri.
alter table public.vault_meta enable row level security;
alter table public.vault_items enable row level security;

drop policy if exists "pemilik" on public.vault_meta;
create policy "pemilik" on public.vault_meta for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists "pemilik" on public.vault_items;
create policy "pemilik" on public.vault_items for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Supabase memberi semua hak (termasuk TRUNCATE, yang tidak tunduk pada RLS)
-- ke anon dan authenticated untuk tabel baru. Sisakan yang dipakai saja.
revoke all on public.vault_meta, public.vault_items from anon, authenticated;
grant select, insert, update, delete on public.vault_meta, public.vault_items to authenticated;

-- Menghapus akun sendiri beserta seluruh datanya (dipanggil dari aplikasi:
-- Pengaturan › Sinkronisasi › Hapus akun & data server). Berjalan sebagai
-- pemilik fungsi supaya boleh menghapus baris di auth.users, tetapi hanya
-- untuk pengguna yang sedang masuk (auth.uid()).
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Belum masuk' using errcode = '28000';
  end if;
  delete from public.vault_items where user_id = uid;
  delete from public.vault_meta where user_id = uid;
  delete from auth.users where id = uid;
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ============================================================ perlindungan
-- Repo aplikasi publik, jadi alamat server dan kunci publishable bisa dilihat
-- siapa pun. Bagian ini membatasi penyalahgunaan server sinkron:
--   1) ukuran dan format data yang boleh disimpan,
--   2) kuota baris dan ukuran per akun,
--   3) batas pendaftaran akun baru (hook "Before User Created").
-- Aman dijalankan berulang.

-- 1) Ukuran dan format. Data asli Celengin per baris < 2 KB (foto struk tidak
-- disinkronkan), jadi 64 KB sudah sangat longgar.
alter table public.vault_items drop constraint if exists vault_items_batas;
alter table public.vault_items add constraint vault_items_batas check (
  tbl ~ '^[a-z_]{1,40}$'
  and length(id) between 1 and 100
  and length(blob) <= 65536
) not valid;
alter table public.vault_items validate constraint vault_items_batas;

alter table public.vault_meta drop constraint if exists vault_meta_batas;
alter table public.vault_meta add constraint vault_meta_batas check (
  length(salt) <= 200 and length(check_blob) <= 2000
) not valid;
alter table public.vault_meta validate constraint vault_meta_batas;

-- 2) Kuota per akun: 200.000 baris dan 100 MB (penghitung, supaya tidak perlu
-- menghitung ulang tiap tulis). Tanpa batas ukuran, satu akun bisa memenuhi
-- seluruh database.
create table if not exists public.vault_usage (
  user_id uuid primary key references auth.users on delete cascade,
  item_count integer not null default 0
);
alter table public.vault_usage
  add column if not exists total_bytes bigint not null default 0;
alter table public.vault_usage enable row level security;
revoke all on public.vault_usage from anon, authenticated;
drop policy if exists "pemilik baca" on public.vault_usage;
create policy "pemilik baca" on public.vault_usage for select to authenticated
  using (user_id = (select auth.uid()));
grant select on public.vault_usage to authenticated;

insert into public.vault_usage (user_id, item_count, total_bytes)
  select user_id, count(*), sum(length(blob)) from public.vault_items group by user_id
  on conflict (user_id) do update set
    item_count = excluded.item_count, total_bytes = excluded.total_bytes;

create or replace function public.vault_quota() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  n integer;
  b bigint;
  grow bigint;
begin
  if tg_op = 'DELETE' then
    update public.vault_usage set
        item_count = greatest(item_count - 1, 0),
        total_bytes = greatest(total_bytes - length(old.blob), 0)
      where user_id = old.user_id;
    return old;
  end if;
  if tg_op = 'INSERT' then
    grow := length(new.blob);
    insert into public.vault_usage as u (user_id, item_count, total_bytes)
      values (new.user_id, 1, grow)
      on conflict (user_id) do update set
        item_count = u.item_count + 1, total_bytes = u.total_bytes + grow
      returning item_count, total_bytes into n, b;
    if n > 200000 then
      raise exception 'Kuota sinkron penuh (maks. 200.000 data per akun)'
        using errcode = '54000';
    end if;
  else
    grow := length(new.blob) - length(old.blob);
    if grow = 0 then
      return new;
    end if;
    update public.vault_usage set total_bytes = greatest(total_bytes + grow, 0)
      where user_id = new.user_id
      returning total_bytes into b;
  end if;
  -- Data yang mengecil selalu boleh, supaya akun yang penuh bisa dirapikan.
  if grow > 0 and b > 104857600 then
    raise exception 'Kuota sinkron penuh (maks. 100 MB per akun)'
      using errcode = '54000';
  end if;
  return new;
end $$;
revoke all on function public.vault_quota() from public, anon, authenticated;
drop trigger if exists vault_items_quota on public.vault_items;
create trigger vault_items_quota after insert or update or delete on public.vault_items
  for each row execute function public.vault_quota();

-- 3) Batas pendaftaran. Ubah angkanya di tabel ini kapan saja, mis.
--    update private_signup.batas set max_users = 10;
--    update private_signup.batas set open = false;  -- tutup pendaftaran
create schema if not exists private_signup;
revoke all on schema private_signup from public, anon, authenticated;
create table if not exists private_signup.batas (
  id boolean primary key default true check (id),
  open boolean not null default true,
  max_users integer not null default 50,
  per_hour integer not null default 5,
  per_day integer not null default 20,
  allow_emails text[] not null default '{}' -- selalu boleh walau penuh/tutup
);
insert into private_signup.batas default values on conflict do nothing;

create or replace function public.hook_batas_pendaftaran(event jsonb)
returns jsonb language plpgsql set search_path = '' as $$
declare
  b private_signup.batas;
  email text := lower(coalesce(event->'user'->>'email', ''));
  total int;
  jam int;
  hari int;
  alasan text;
begin
  select * into b from private_signup.batas limit 1;
  if b is null or email = any (b.allow_emails) then
    return '{}'::jsonb;
  end if;
  -- Bersihkan akun yang tidak pernah dikonfirmasi lebih dari 3 hari.
  delete from auth.users
    where email_confirmed_at is null and created_at < now() - interval '3 days';
  select count(*),
         count(*) filter (where created_at > now() - interval '1 hour'),
         count(*) filter (where created_at > now() - interval '1 day')
    into total, jam, hari from auth.users;
  alasan := case
    when not b.open then 'Pendaftaran akun baru sedang ditutup.'
    when total >= b.max_users then 'Server sinkron sudah penuh.'
    when jam >= b.per_hour or hari >= b.per_day
      then 'Terlalu banyak pendaftaran. Coba lagi nanti.'
  end;
  if alasan is null then
    return '{}'::jsonb;
  end if;
  return jsonb_build_object('error',
    jsonb_build_object('http_code', 403, 'message', alasan));
end $$;

grant usage on schema private_signup to supabase_auth_admin;
grant select on private_signup.batas to supabase_auth_admin;
grant execute on function public.hook_batas_pendaftaran(jsonb) to supabase_auth_admin;
revoke execute on function public.hook_batas_pendaftaran(jsonb)
  from public, anon, authenticated;
-- Lalu aktifkan di Dashboard › Authentication › Auth Hooks › "Before User
-- Created" › Postgres › public.hook_batas_pendaftaran.
