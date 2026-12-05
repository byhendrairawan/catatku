-- Catatku: skema awal (Supabase / Postgres)
-- Semua tabel memakai id UUID dari klien (offline-first), updated_at untuk sinkron,
-- dan deleted (soft delete) supaya penghapusan ikut tersinkron ke perangkat lain.

create extension if not exists "pgcrypto";

-- Buku besar (ledger). Pemilik + anggota (untuk buku bersama).
create table public.books (
  id uuid primary key,
  owner_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  name text not null,
  icon text not null default 'book',
  color text not null default '#ffd9a8',
  archived boolean not null default false,
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);

create table public.book_members (
  book_id uuid not null references public.books(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','editor','viewer')),
  created_at timestamptz not null default now(),
  primary key (book_id, user_id)
);

-- Akun/aset milik pengguna (lintas buku)
create table public.accounts (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  name text not null,
  icon text not null default 'wallet',
  color text not null default '#bfe1f6',
  type text not null check (type in ('asset','liability')),
  initial_balance bigint not null default 0,
  currency text not null default 'IDR',
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);

create table public.categories (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  name text not null,
  icon text not null default 'dots',
  color text not null default '#e5e5e5',
  kind text not null check (kind in ('expense','income')),
  sort int not null default 0,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);

-- Transaksi. Nominal disimpan sebagai bilangan bulat satuan terkecil (Rupiah = 1).
create table public.transactions (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  book_id uuid not null references public.books(id) on delete cascade,
  kind text not null check (kind in ('expense','income','transfer')),
  amount bigint not null check (amount > 0),
  category_id uuid references public.categories(id),
  account_id uuid references public.accounts(id),
  to_account_id uuid references public.accounts(id),
  occurred_at timestamptz not null,
  memo text not null default '',
  bookmarked boolean not null default false,
  reimburse smallint not null default 0 check (reimburse in (0,1,2)), -- 0 tidak, 1 menunggu, 2 sudah diganti
  recurring_id uuid,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);
create index on public.transactions (book_id, occurred_at desc);
create index on public.transactions (user_id, updated_at);

create table public.budgets (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  book_id uuid references public.books(id) on delete cascade, -- null = semua buku
  name text not null,
  cycle text not null check (cycle in ('day','week','month','year','custom')),
  amount_limit bigint not null check (amount_limit > 0),
  start_date date,
  end_date date,
  items jsonb not null default '[]', -- [{category_id, limit}]
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);

create table public.recurring_rules (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  book_id uuid not null references public.books(id) on delete cascade,
  kind text not null check (kind in ('expense','income')),
  amount bigint not null check (amount > 0),
  category_id uuid references public.categories(id),
  account_id uuid references public.accounts(id),
  frequency text not null check (frequency in ('day','week','month','year')),
  next_date date not null,
  anchor_day smallint check (anchor_day between 1 and 31), -- tanggal acuan bulanan/tahunan
  memo text not null default '',
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);

create table public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  data jsonb not null default '{}',
  updated_at timestamptz not null default now()
);

-- updated_at otomatis dari server, supaya urutan sinkron tidak bergantung jam perangkat
create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

do $$ declare t text; begin
  foreach t in array array['books','accounts','categories','transactions','budgets','recurring_rules','user_settings'] loop
    execute format('create trigger %I_touch before insert or update on public.%I for each row execute function public.touch_updated_at()', t, t);
  end loop;
end $$;

-- Pemilik buku otomatis jadi anggota "owner"
create or replace function public.add_book_owner() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.book_members(book_id, user_id, role) values (new.id, new.owner_id, 'owner') on conflict do nothing;
  return new;
end $$;
create trigger books_owner after insert on public.books for each row execute function public.add_book_owner();

-- Helper RLS
create or replace function public.book_role(b uuid) returns text language sql stable security definer set search_path = public as $$
  select role from public.book_members where book_id = b and user_id = auth.uid()
$$;

alter table public.books enable row level security;
alter table public.book_members enable row level security;
alter table public.accounts enable row level security;
alter table public.categories enable row level security;
alter table public.transactions enable row level security;
alter table public.budgets enable row level security;
alter table public.recurring_rules enable row level security;
alter table public.user_settings enable row level security;

create policy books_read on public.books for select using (public.book_role(id) is not null);
create policy books_insert on public.books for insert with check (owner_id = auth.uid());
create policy books_update on public.books for update using (public.book_role(id) in ('owner','editor'));

create policy members_read on public.book_members for select using (public.book_role(book_id) is not null);
create policy members_manage on public.book_members for all using (public.book_role(book_id) = 'owner') with check (public.book_role(book_id) = 'owner');

create policy own_accounts on public.accounts for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy own_categories on public.categories for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy own_budgets on public.budgets for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy own_settings on public.user_settings for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy tx_read on public.transactions for select using (public.book_role(book_id) is not null);
create policy tx_write on public.transactions for insert with check (public.book_role(book_id) in ('owner','editor'));
create policy tx_update on public.transactions for update using (public.book_role(book_id) in ('owner','editor'));

create policy rr_read on public.recurring_rules for select using (public.book_role(book_id) is not null);
create policy rr_write on public.recurring_rules for insert with check (public.book_role(book_id) in ('owner','editor'));
create policy rr_update on public.recurring_rules for update using (public.book_role(book_id) in ('owner','editor'));

-- Realtime: perangkat lain langsung menerima perubahan
alter publication supabase_realtime add table public.books, public.accounts, public.categories, public.transactions, public.budgets, public.recurring_rules;
