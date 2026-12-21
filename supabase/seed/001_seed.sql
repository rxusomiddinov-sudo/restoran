-- 001_seed.sql (run after migrations)
-- Replace UUIDs/emails as needed. Create auth users in Supabase Auth dashboard first, then link profiles.

insert into public.roles (name, scope, description) values
  ('superadmin','global','Full access'),
  ('admin','branch','Branch manager'),
  ('cashier','branch','Cashier/POS'),
  ('kitchen','branch','Kitchen display')
on conflict (name) do nothing;

insert into public.organizations (id, name)
values ('00000000-0000-0000-0000-000000000001', 'My Restaurant')
on conflict (id) do nothing;

insert into public.branches (id, organization_id, name, address, phone)
values ('00000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000000001', 'Markaziy filial', 'Toshkent', '+998901112233')
on conflict (id) do nothing;

-- After creating auth user, insert profile (replace AUTH_USER_UUID):
-- insert into public.profiles (id, organization_id, branch_id, role_id, full_name)
-- select 'AUTH_USER_UUID', '00000000-0000-0000-0000-000000000001', null, r.id, 'Super Admin'
-- from public.roles r where r.name='superadmin';

-- Demo table + QR token
insert into public.tables (id, branch_id, table_number, name, seats)
values ('00000000-0000-0000-0000-000000001001', '00000000-0000-0000-0000-000000000101', 1, 'Stol 1', 4)
on conflict (id) do nothing;

insert into public.qr_codes (branch_id, table_id, token)
values ('00000000-0000-0000-0000-000000000101', '00000000-0000-0000-0000-000000001001', 'demo-token-stol-1-change-me')
on conflict (token) do nothing;
