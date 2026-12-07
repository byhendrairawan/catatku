-- Catatku: sinkronisasi terenkripsi (jalankan sekali di Supabase › SQL Editor).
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
