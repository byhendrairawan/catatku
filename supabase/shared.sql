-- Celengin: buku bersama (jalankan sekali di Supabase › SQL Editor, setelah
-- sync.sql). Aman dijalankan berulang.
--
-- Isi buku dienkripsi di perangkat dengan kunci milik buku itu. Kuncinya hanya
-- ada di kode undangan dan di perangkat anggota, tidak pernah dikirim ke server.
-- Server menjaga siapa yang boleh membaca dan menulis:
--   * hanya anggota yang bisa membaca isi buku,
--   * tiap catatan hanya bisa diubah oleh pembuatnya,
--   * kode undangan berlaku 24 jam untuk satu orang, dan bisa ditarik.

create table if not exists public.shared_books (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users on delete cascade,
  item_count integer not null default 0,
  created_at timestamptz not null default now()
);
-- Menghapus akun menghapus buku miliknya; tanpa indeks itu menyisir semua buku.
create index if not exists shared_books_owner on public.shared_books (owner);

create table if not exists public.shared_members (
  book_id uuid not null references public.shared_books on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  name_blob text not null check (length(name_blob) <= 1000),
  joined_at timestamptz not null default now(),
  primary key (book_id, user_id)
);
create index if not exists shared_members_user on public.shared_members (user_id);

create table if not exists public.shared_items (
  book_id uuid not null references public.shared_books on delete cascade,
  id text not null check (length(id) between 1 and 100),
  author uuid not null default auth.uid() references auth.users on delete cascade,
  blob text not null check (length(blob) <= 16384),
  server_ts timestamptz not null default now(),
  primary key (book_id, author, id)
);
-- Catatan yang dihapus tetap ada sebagai tanda hapus supaya anggota lain ikut
-- menghapusnya. Tandanya terlihat server supaya batas 20.000 hanya
-- menghitung catatan yang masih ada.
alter table public.shared_items add column if not exists gone boolean not null default false;
create index if not exists shared_items_pull
  on public.shared_items (book_id, server_ts, author, id);
create index if not exists shared_items_author on public.shared_items (author);

-- Undangan tidak bisa dibaca lewat API, juga oleh pemiliknya.
create schema if not exists private_shared;
revoke all on schema private_shared from public, anon, authenticated;
create table if not exists private_shared.invites (
  book_id uuid primary key references public.shared_books on delete cascade,
  token_hash text not null,
  expires_at timestamptz not null
);

-- Dipakai oleh aturan di bawah. Berjalan sebagai pemilik supaya aturan
-- shared_members tidak memanggil dirinya sendiri.
create or replace function private_shared.is_member(p_book uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.shared_members m
    where m.book_id = p_book and m.user_id = (select auth.uid())
  )
$$;
create or replace function private_shared.is_owner(p_book uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.shared_books b
    where b.id = p_book and b.owner = (select auth.uid())
  )
$$;
revoke all on function private_shared.is_member(uuid),
  private_shared.is_owner(uuid) from public, anon;
grant usage on schema private_shared to authenticated;
grant execute on function private_shared.is_member(uuid),
  private_shared.is_owner(uuid) to authenticated;

alter table public.shared_books enable row level security;
alter table public.shared_members enable row level security;
alter table public.shared_items enable row level security;

drop policy if exists "anggota baca" on public.shared_books;
create policy "anggota baca" on public.shared_books for select to authenticated
  using (private_shared.is_member(id));
drop policy if exists "pemilik hapus" on public.shared_books;
create policy "pemilik hapus" on public.shared_books for delete to authenticated
  using (owner = (select auth.uid()));

drop policy if exists "anggota baca" on public.shared_members;
create policy "anggota baca" on public.shared_members for select to authenticated
  using (private_shared.is_member(book_id));
-- Anggota keluar sendiri, atau dikeluarkan pemilik. Pemilik tidak bisa keluar
-- dari bukunya: ia menghapus bukunya.
drop policy if exists "keluar atau dikeluarkan" on public.shared_members;
create policy "keluar atau dikeluarkan" on public.shared_members for delete to authenticated
  using ((user_id = (select auth.uid())) <> private_shared.is_owner(book_id));

drop policy if exists "anggota baca" on public.shared_items;
create policy "anggota baca" on public.shared_items for select to authenticated
  using (private_shared.is_member(book_id));
drop policy if exists "pembuat tulis" on public.shared_items;
create policy "pembuat tulis" on public.shared_items for insert to authenticated
  with check (author = (select auth.uid()) and private_shared.is_member(book_id));
drop policy if exists "pembuat ubah" on public.shared_items;
create policy "pembuat ubah" on public.shared_items for update to authenticated
  using (author = (select auth.uid()) and private_shared.is_member(book_id))
  with check (author = (select auth.uid()) and private_shared.is_member(book_id));

revoke all on public.shared_books, public.shared_members, public.shared_items
  from anon, authenticated;
grant select, delete on public.shared_books, public.shared_members to authenticated;
grant select on public.shared_items to authenticated;
grant insert (book_id, id, blob, gone), update (book_id, id, blob, gone)
  on public.shared_items to authenticated;

-- Waktu server selalu diisi ulang, dan jumlah catatan per buku dibatasi.
create or replace function private_shared.item_touch() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    if not old.gone then
      update public.shared_books set item_count = greatest(item_count - 1, 0)
        where id = old.book_id;
    end if;
    return old;
  end if;
  new.server_ts := now();
  if tg_op = 'UPDATE' and (new.book_id, new.id, new.author)
      is distinct from (old.book_id, old.id, old.author) then
    raise exception 'Catatan tidak bisa dipindah' using errcode = '42501';
  end if;
  return new;
end $$;
create or replace function private_shared.item_count() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  n integer;
begin
  -- Hanya catatan yang masih ada yang dihitung: tanda hapus tidak.
  if tg_op = 'INSERT' and new.gone then
    return null;
  end if;
  if tg_op = 'UPDATE' then
    if old.gone = new.gone then
      return null;
    end if;
    if new.gone then
      update public.shared_books set item_count = greatest(item_count - 1, 0)
        where id = new.book_id;
      return null;
    end if;
  end if;
  update public.shared_books set item_count = item_count + 1
    where id = new.book_id returning item_count into n;
  if n > 20000 then
    raise exception 'Buku bersama penuh (maks. 20.000 catatan)' using errcode = '54000';
  end if;
  return null;
end $$;
revoke all on function private_shared.item_touch(), private_shared.item_count()
  from public, anon, authenticated;
drop trigger if exists shared_items_touch on public.shared_items;
create trigger shared_items_touch before insert or update or delete on public.shared_items
  for each row execute function private_shared.item_touch();
-- Setelah masuk, bukan sebelum: upsert yang berakhir sebagai ubahan tidak
-- menambah hitungan.
drop trigger if exists shared_items_count on public.shared_items;
create trigger shared_items_count after insert or update of gone
  on public.shared_items
  for each row execute function private_shared.item_count();

-- Mulai membagikan sebuah buku. Paling banyak 5 buku per orang.
create or replace function public.shared_create(p_book uuid, p_name text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Belum masuk' using errcode = '28000';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(uid::text, 0));
  if (select count(*) from public.shared_books b where b.owner = uid) >= 5 then
    raise exception 'Paling banyak 5 buku bersama per akun' using errcode = '54000';
  end if;
  insert into public.shared_books (id, owner) values (p_book, uid);
  insert into public.shared_members (book_id, user_id, name_blob)
    values (p_book, uid, p_name);
end $$;

-- Membuat undangan baru. Undangan sebelumnya untuk buku itu tidak berlaku lagi.
create or replace function public.shared_invite(p_book uuid, p_hash text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not private_shared.is_owner(p_book) then
    raise exception 'Hanya pemilik buku yang bisa mengundang' using errcode = '42501';
  end if;
  if p_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'Undangan tidak sah' using errcode = '22023';
  end if;
  insert into private_shared.invites (book_id, token_hash, expires_at)
    values (p_book, p_hash, now() + interval '24 hours')
    on conflict (book_id) do update set
      token_hash = excluded.token_hash, expires_at = excluded.expires_at;
end $$;

-- Bergabung dengan kode undangan. False bila kodenya salah, sudah dipakai, atau
-- kedaluwarsa. Paling banyak 8 anggota per buku.
create or replace function public.shared_join(p_book uuid, p_token text, p_name text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Belum masuk' using errcode = '28000';
  end if;
  if exists (select 1 from public.shared_members m
             where m.book_id = p_book and m.user_id = uid) then
    return true;
  end if;
  -- Baris undangannya dikunci: dua orang tidak bisa memakai kode yang sama.
  perform 1 from private_shared.invites i
    where i.book_id = p_book and i.expires_at > now()
      and i.token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex')
    for update;
  if not found then
    return false;
  end if;
  if (select count(*) from public.shared_members m where m.book_id = p_book) >= 8 then
    raise exception 'Buku ini sudah berisi 8 anggota' using errcode = '54000';
  end if;
  insert into public.shared_members (book_id, user_id, name_blob)
    values (p_book, uid, p_name);
  delete from private_shared.invites i where i.book_id = p_book;
  return true;
end $$;

revoke all on function public.shared_create(uuid, text),
  public.shared_invite(uuid, text), public.shared_join(uuid, text, text)
  from public, anon;
grant execute on function public.shared_create(uuid, text),
  public.shared_invite(uuid, text), public.shared_join(uuid, text, text)
  to authenticated;

-- Buku bersama seketika (v1.95): aplikasi mendengarkan perubahan shared_items
-- lewat Realtime. Realtime tetap memeriksa kebijakan "anggota baca", jadi yang
-- menerima tanda perubahan hanya anggota buku itu; isinya tetap terenkripsi.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public' and tablename = 'shared_items'
     ) then
    alter publication supabase_realtime add table public.shared_items;
  end if;
end $$;
