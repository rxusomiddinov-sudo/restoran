-- 002_create_users.sql
-- Run in Supabase SQL Editor AFTER migrations (001-003) and 001_seed.sql.
-- Creates Auth users + public.profiles for testing.
-- NOTE: Direct inserts into auth.* can vary by Supabase version.
-- If this fails, use OPTION B below (create users in Dashboard, then link profiles).

-- OPTION A: create auth users + profiles automatically
do $$
declare
  v_org_id uuid := '00000000-0000-0000-0000-000000000001';
  v_branch_id uuid := '00000000-0000-0000-0000-000000000101';
  v_instance_id uuid;
  v_super_role uuid;
  v_admin_role uuid;
  v_cashier_role uuid;
  v_kitchen_role uuid;
  u record;
begin
  select id into v_instance_id from auth.instances limit 1;
  if v_instance_id is null then
    select instance_id into v_instance_id from auth.users limit 1;
  end if;
  if v_instance_id is null then
    v_instance_id := '00000000-0000-0000-0000-000000000000'::uuid;
  end if;

  select id into v_super_role from public.roles where name = 'superadmin';
  select id into v_admin_role from public.roles where name = 'admin';
  select id into v_cashier_role from public.roles where name = 'cashier';
  select id into v_kitchen_role from public.roles where name = 'kitchen';

  -- ensure base org/branch exist
  insert into public.organizations(id, name)
  values (v_org_id, 'My Restaurant')
  on conflict (id) do nothing;

  insert into public.branches(id, organization_id, name, address, phone)
  values (v_branch_id, v_org_id, 'Markaziy filial', 'Toshkent', '+998901112233')
  on conflict (id) do nothing;

  for u in
    select * from (values
      ('11111111-1111-1111-1111-111111111111'::uuid, 'superadmin@restoran.local', 'Super123!', 'Super Admin', v_super_role, null::uuid),
      ('22222222-2222-2222-2222-222222222222'::uuid, 'admin@restoran.local',      'Admin123!',  'Filial Admin', v_admin_role, v_branch_id),
      ('33333333-3333-3333-3333-333333333333'::uuid, 'cashier@restoran.local',    'Cashier123!','Kassir', v_cashier_role, v_branch_id),
      ('44444444-4444-4444-4444-444444444444'::uuid, 'kitchen@restoran.local',    'Kitchen123!','Oshpaz', v_kitchen_role, v_branch_id)
    ) as t(id, email, pass, full_name, role_id, branch_id)
  loop
    -- create/update auth user
    insert into auth.users (
      id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, email_change, email_change_token_new, recovery_token
    ) values (
      u.id, v_instance_id, 'authenticated', 'authenticated', u.email,
      crypt(u.pass, gen_salt('bf')), now(),
      jsonb_build_object('provider','email','providers', array['email']),
      jsonb_build_object('full_name', u.full_name),
      now(), now(), '', '', '', ''
    )
    on conflict (id) do update set
      email = excluded.email,
      encrypted_password = excluded.encrypted_password,
      email_confirmed_at = excluded.email_confirmed_at,
      raw_user_meta_data = excluded.raw_user_meta_data,
      updated_at = now();

    insert into auth.identities (
      id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at
    ) values (
      gen_random_uuid(), u.id, u.id::text,
      jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
      'email', now(), now(), now()
    )
    on conflict (provider, provider_id) do nothing;

    -- create/update profile
    insert into public.profiles (id, organization_id, branch_id, role_id, full_name, is_active)
    values (u.id, v_org_id, u.branch_id, u.role_id, u.full_name, true)
    on conflict (id) do update set
      organization_id = excluded.organization_id,
      branch_id = excluded.branch_id,
      role_id = excluded.role_id,
      full_name = excluded.full_name,
      is_active = true,
      updated_at = now();
  end loop;
end $$;

-- Quick check
select p.full_name, u.email, r.name as role, p.branch_id
from public.profiles p
join auth.users u on u.id = p.id
join public.roles r on r.id = p.role_id
where u.email in ('superadmin@restoran.local','admin@restoran.local','cashier@restoran.local','kitchen@restoran.local')
order by r.name;

-- OPTION B (recommended if Option A errors):
-- 1) Supabase Dashboard > Authentication > Users > Add user (auto-confirm ON)
--    - superadmin@restoran.local  / Super123!
--    - admin@restoran.local       / Admin123!
--    - cashier@restoran.local     / Cashier123!
--    - kitchen@restoran.local     / Kitchen123!
-- 2) Run this block to link profiles/roles:

insert into public.organizations(id, name)
values ('00000000-0000-0000-0000-000000000001', 'My Restaurant')
on conflict (id) do nothing;

insert into public.branches(id, organization_id, name, address, phone)
values ('00000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000000001', 'Markaziy filial', 'Toshkent', '+998901112233')
on conflict (id) do nothing;

with users_map as (
  select id, email from auth.users
  where email in ('superadmin@restoran.local','admin@restoran.local','cashier@restoran.local','kitchen@restoran.local')
)
insert into public.profiles (id, organization_id, branch_id, role_id, full_name, is_active)
select
  um.id,
  '00000000-0000-0000-0000-000000000001'::uuid,
  case when um.email = 'superadmin@restoran.local' then null else '00000000-0000-0000-0000-000000000101'::uuid end,
  r.id,
  case um.email
    when 'superadmin@restoran.local' then 'Super Admin'
    when 'admin@restoran.local' then 'Filial Admin'
    when 'cashier@restoran.local' then 'Kassir'
    when 'kitchen@restoran.local' then 'Oshpaz'
  end,
  true
from users_map um
join public.roles r on r.name = case um.email
  when 'superadmin@restoran.local' then 'superadmin'
  when 'admin@restoran.local' then 'admin'
  when 'cashier@restoran.local' then 'cashier'
  when 'kitchen@restoran.local' then 'kitchen'
end
on conflict (id) do update set
  organization_id = excluded.organization_id,
  branch_id = excluded.branch_id,
  role_id = excluded.role_id,
  full_name = excluded.full_name,
  is_active = true,
  updated_at = now();
