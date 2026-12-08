-- Meniru bagian Supabase yang dipakai supabase/sync.sql, supaya sinkronisasi
-- bisa diuji dengan Postgres + PostgREST biasa (tanpa layanan Supabase).
create role anon nologin;
create role authenticated nologin;
create role authenticator login password 'catatku' noinherit;
create role supabase_auth_admin nologin;
create role service_role nologin bypassrls;
grant anon, authenticated, service_role to authenticator;

create schema auth;
create table auth.users (
  id uuid primary key,
  email text,
  email_confirmed_at timestamptz default now(),
  created_at timestamptz not null default now()
);
grant usage on schema auth to supabase_auth_admin;
grant select, delete on auth.users to supabase_auth_admin;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claims', true)::json ->> 'sub', '')::uuid
$$;
grant usage on schema auth to anon, authenticated;
grant usage on schema public to anon, authenticated, service_role;

-- Pengguna uji (id tetap, dipakai test/integration/sync_integration_test.dart).
insert into auth.users (id, email) values
  ('00000000-0000-4000-8000-00000000000a', 'a@uji.local'),
  ('00000000-0000-4000-8000-00000000000b', 'b@uji.local');

-- Hanya di server uji: memastikan pengguna uji ada (dipakai lagi setelah
-- test "hapus akun" menghapus barisnya di auth.users).
create function public.test_ensure_user(uid uuid) returns void
language sql security definer set search_path = '' as $$
  insert into auth.users (id) values (uid) on conflict do nothing
$$;
grant execute on function public.test_ensure_user(uuid) to authenticated;
