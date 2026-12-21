-- 001_schema.sql
-- Core schema for multi-branch restaurant system.
-- Safe to review before applying. Uses Supabase/Postgres.

create extension if not exists pgcrypto;

-- Enums
do $$ begin
  create type order_status as enum ('new','preparing','ready','served','payment_pending','paid','closed','cancelled');
exception when duplicate_object then null; end $$;
do $$ begin
  create type payment_method as enum ('cash','card','other');
exception when duplicate_object then null; end $$;
do $$ begin
  create type payment_status as enum ('pending','paid','failed','refunded');
exception when duplicate_object then null; end $$;
do $$ begin
  create type request_status as enum ('pending','approved','rejected');
exception when duplicate_object then null; end $$;
do $$ begin
  create type tx_type as enum ('income','expense');
exception when duplicate_object then null; end $$;

-- Organizations / branches
create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  name text not null,
  slug text unique,
  address text,
  phone text,
  image_url text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists branches_org_idx on public.branches(organization_id);

-- Roles / permissions
create table if not exists public.roles (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (name in ('superadmin','admin','cashier','kitchen')),
  scope text not null check (scope in ('global','branch')),
  description text
);

create table if not exists public.permissions (
  id uuid primary key default gen_random_uuid(),
  key text not null unique,
  description text
);

create table if not exists public.role_permissions (
  role_id uuid not null references public.roles(id) on delete cascade,
  permission_id uuid not null references public.permissions(id) on delete cascade,
  primary key (role_id, permission_id)
);

-- Profiles (maps to auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  organization_id uuid references public.organizations(id) on delete restrict,
  branch_id uuid references public.branches(id) on delete restrict,
  role_id uuid not null references public.roles(id) on delete restrict,
  full_name text,
  phone text,
  avatar_url text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists profiles_branch_idx on public.profiles(branch_id);
create index if not exists profiles_role_idx on public.profiles(role_id);

-- Menu
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  name text not null,
  sort_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.menu_items (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  category_id uuid references public.categories(id) on delete set null,
  name text not null,
  description text,
  image_url text,
  base_price numeric(12,2) not null check (base_price >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists menu_items_org_idx on public.menu_items(organization_id);

create table if not exists public.branch_menu_items (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete cascade,
  menu_item_id uuid not null references public.menu_items(id) on delete cascade,
  price_override numeric(12,2) check (price_override >= 0),
  is_available boolean not null default true,
  created_at timestamptz not null default now(),
  unique(branch_id, menu_item_id)
);
create index if not exists branch_menu_items_branch_idx on public.branch_menu_items(branch_id);

-- Tables / QR
create table if not exists public.tables (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete cascade,
  table_number int not null,
  name text,
  seats int,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(branch_id, table_number)
);

create table if not exists public.qr_codes (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete cascade,
  table_id uuid not null references public.tables(id) on delete cascade,
  token text not null unique, -- unguessable token used in QR URL
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists qr_codes_token_idx on public.qr_codes(token);

-- Orders
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete restrict,
  table_id uuid references public.tables(id) on delete set null,
  order_code char(5) not null check (order_code ~ '^[0-9]{5}$'),
  status order_status not null default 'new',
  subtotal numeric(12,2) not null default 0 check (subtotal >= 0),
  discount numeric(12,2) not null default 0 check (discount >= 0),
  total numeric(12,2) not null default 0 check (total >= 0),
  customer_note text,
  source text not null default 'qr',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  closed_at timestamptz
);
create index if not exists orders_branch_status_created_idx on public.orders(branch_id, status, created_at desc);
create index if not exists orders_branch_code_idx on public.orders(branch_id, order_code);
-- only one active order per code per branch
create unique index if not exists orders_active_code_uidx on public.orders(branch_id, order_code)
  where status in ('new','preparing','ready','served','payment_pending');

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  menu_item_id uuid references public.menu_items(id) on delete set null,
  name_snapshot text not null,
  unit_price numeric(12,2) not null check (unit_price >= 0),
  quantity int not null check (quantity > 0),
  note text,
  line_total numeric(12,2) not null check (line_total >= 0)
);
create index if not exists order_items_order_idx on public.order_items(order_id);

create table if not exists public.order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  branch_id uuid not null references public.branches(id) on delete cascade,
  from_status order_status,
  to_status order_status not null,
  changed_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

-- Payments / cash / finance
create table if not exists public.cash_registers (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete cascade,
  name text not null,
  opened_by uuid references public.profiles(id) on delete set null,
  opened_at timestamptz not null default now(),
  closed_at timestamptz,
  opening_amount numeric(12,2) not null default 0,
  closing_amount numeric(12,2),
  status text not null default 'open' check (status in ('open','closed'))
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete restrict,
  branch_id uuid not null references public.branches(id) on delete restrict,
  cashier_id uuid references public.profiles(id) on delete set null,
  cash_register_id uuid references public.cash_registers(id) on delete set null,
  method payment_method not null,
  amount numeric(12,2) not null check (amount >= 0),
  status payment_status not null default 'paid',
  reference text,
  paid_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index if not exists payments_branch_paid_idx on public.payments(branch_id, paid_at desc);

create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete restrict,
  cash_register_id uuid references public.cash_registers(id) on delete set null,
  type tx_type not null,
  category text not null,
  amount numeric(12,2) not null check (amount >= 0),
  description text,
  related_payment_id uuid references public.payments(id) on delete set null,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists transactions_branch_created_idx on public.transactions(branch_id, created_at desc);

-- HR
create table if not exists public.employee_records (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete restrict,
  profile_id uuid references public.profiles(id) on delete set null,
  first_name text not null,
  last_name text not null,
  phone text,
  photo_url text,
  position text not null,
  salary numeric(12,2) check (salary >= 0),
  bio text,
  status text not null default 'active' check (status in ('active','inactive')),
  created_at timestamptz not null default now()
);

create table if not exists public.employee_requests (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete restrict,
  requested_by uuid not null references public.profiles(id) on delete restrict,
  first_name text not null,
  last_name text not null,
  phone text,
  photo_url text,
  position text not null,
  salary numeric(12,2) check (salary >= 0),
  bio text,
  status request_status not null default 'pending',
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  review_note text,
  created_employee_id uuid references public.employee_records(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists employee_requests_branch_status_idx on public.employee_requests(branch_id, status, created_at desc);

create table if not exists public.salary_records (
  id uuid primary key default gen_random_uuid(),
  employee_record_id uuid not null references public.employee_records(id) on delete cascade,
  branch_id uuid not null references public.branches(id) on delete restrict,
  month date not null,
  amount numeric(12,2) not null check (amount >= 0),
  status text not null default 'pending' check (status in ('pending','paid')),
  paid_at timestamptz,
  note text,
  created_at timestamptz not null default now()
);

-- Audit
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references public.organizations(id) on delete set null,
  branch_id uuid references public.branches(id) on delete set null,
  actor_profile_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  old_data jsonb,
  new_data jsonb,
  created_at timestamptz not null default now()
);
create index if not exists audit_logs_branch_created_idx on public.audit_logs(branch_id, created_at desc);

-- updated_at trigger
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end; $$;

drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at before update on public.profiles
for each row execute function public.set_updated_at();

drop trigger if exists set_orders_updated_at on public.orders;
create trigger set_orders_updated_at before update on public.orders
for each row execute function public.set_updated_at();
