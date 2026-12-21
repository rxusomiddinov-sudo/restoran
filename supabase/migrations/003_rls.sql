-- 003_rls.sql
-- RLS policies. Apply after 001_schema.sql and 002_functions.sql.

alter table public.organizations enable row level security;
alter table public.branches enable row level security;
alter table public.roles enable row level security;
alter table public.permissions enable row level security;
alter table public.role_permissions enable row level security;
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.menu_items enable row level security;
alter table public.branch_menu_items enable row level security;
alter table public.tables enable row level security;
alter table public.qr_codes enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_history enable row level security;
alter table public.cash_registers enable row level security;
alter table public.payments enable row level security;
alter table public.transactions enable row level security;
alter table public.employee_records enable row level security;
alter table public.employee_requests enable row level security;
alter table public.salary_records enable row level security;
alter table public.audit_logs enable row level security;

-- roles/permissions: readable by authenticated, writable by superadmin
create policy roles_read on public.roles for select to authenticated using (true);
create policy permissions_read on public.permissions for select to authenticated using (true);
create policy role_permissions_read on public.role_permissions for select to authenticated using (true);
create policy roles_write on public.roles for all to authenticated using (public.is_superadmin()) with check (public.is_superadmin());
create policy permissions_write on public.permissions for all to authenticated using (public.is_superadmin()) with check (public.is_superadmin());
create policy role_permissions_write on public.role_permissions for all to authenticated using (public.is_superadmin()) with check (public.is_superadmin());

-- organizations
create policy org_select on public.organizations for select to authenticated
using (public.is_superadmin() or id = (select organization_id from public.profiles where id = auth.uid()));
create policy org_write on public.organizations for all to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());

-- branches
create policy branches_select on public.branches for select to authenticated
using (public.is_superadmin() or id = public.current_branch_id());
create policy branches_insert on public.branches for insert to authenticated
with check (public.is_superadmin());
create policy branches_update on public.branches for update to authenticated
using (public.is_superadmin() or id = public.current_branch_id())
with check (public.is_superadmin() or id = public.current_branch_id());
create policy branches_delete on public.branches for delete to authenticated
using (public.is_superadmin());

-- profiles
create policy profiles_select_self on public.profiles for select to authenticated
using (public.is_superadmin() or id = auth.uid() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy profiles_update_self on public.profiles for update to authenticated
using (id = auth.uid() or public.is_superadmin())
with check (id = auth.uid() or public.is_superadmin());
create policy profiles_insert on public.profiles for insert to authenticated
with check (public.is_superadmin() or id = auth.uid());
create policy profiles_superadmin_all on public.profiles for all to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());

-- menu: public can read active menu via anon (for QR)
create policy categories_public_read on public.categories for select to anon, authenticated
using (is_active = true);
create policy menu_items_public_read on public.menu_items for select to anon, authenticated
using (is_active = true);
create policy branch_menu_items_public_read on public.branch_menu_items for select to anon, authenticated
using (is_available = true);
create policy tables_public_read on public.tables for select to anon, authenticated
using (is_active = true);

create policy categories_write on public.categories for all to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());
create policy menu_items_write on public.menu_items for all to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());
create policy branch_menu_items_write on public.branch_menu_items for all to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()))
with check (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy tables_write on public.tables for all to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()))
with check (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));

-- qr_codes: no anon direct select (token resolved via RPC), staff manage
create policy qr_codes_select_staff on public.qr_codes for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy qr_codes_write on public.qr_codes for all to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()))
with check (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));

-- orders
create policy orders_select_staff on public.orders for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin','cashier','kitchen']) and branch_id = public.current_branch_id()));
create policy orders_insert_staff on public.orders for insert to authenticated
with check (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));
create policy orders_update_staff on public.orders for update to authenticated
using (public.is_superadmin() or (public.has_role(array['admin','cashier','kitchen']) and branch_id = public.current_branch_id()))
with check (public.is_superadmin() or (public.has_role(array['admin','cashier','kitchen']) and branch_id = public.current_branch_id()));

create policy order_items_select_staff on public.order_items for select to authenticated
using (public.is_superadmin() or exists (
  select 1 from public.orders o where o.id = order_id and (o.branch_id = public.current_branch_id())
));
create policy order_items_insert_staff on public.order_items for insert to authenticated
with check (public.is_superadmin() or exists (
  select 1 from public.orders o where o.id = order_id and (o.branch_id = public.current_branch_id())
));

create policy osh_select on public.order_status_history for select to authenticated
using (public.is_superadmin() or branch_id = public.current_branch_id());
create policy osh_insert on public.order_status_history for insert to authenticated
with check (public.is_superadmin() or branch_id = public.current_branch_id());

-- payments / cash / transactions
create policy payments_select on public.payments for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));
create policy payments_insert on public.payments for insert to authenticated
with check (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));

create policy cash_registers_select on public.cash_registers for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));
create policy cash_registers_write on public.cash_registers for all to authenticated
using (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()))
with check (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));

create policy transactions_select on public.transactions for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));
create policy transactions_insert on public.transactions for insert to authenticated
with check (public.is_superadmin() or (public.has_role(array['admin','cashier']) and branch_id = public.current_branch_id()));

-- HR
create policy employee_records_select on public.employee_records for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy employee_records_write on public.employee_records for all to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());

create policy employee_requests_select on public.employee_requests for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy employee_requests_insert on public.employee_requests for insert to authenticated
with check (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id() and requested_by = auth.uid()));
create policy employee_requests_update on public.employee_requests for update to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());

create policy salary_records_select on public.salary_records for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy salary_records_write on public.salary_records for all to authenticated
using (public.is_superadmin()) with check (public.is_superadmin());

-- audit logs
create policy audit_logs_select on public.audit_logs for select to authenticated
using (public.is_superadmin() or (public.has_role(array['admin']) and branch_id = public.current_branch_id()));
create policy audit_logs_insert on public.audit_logs for insert to authenticated
with check (public.is_superadmin()); -- normal inserts via SECURITY DEFINER RPC

-- NOTE: For production hardening, restrict profiles self-update columns via trigger (prevent role_id/branch_id escalation).
-- NOTE: Public order creation is done via RPC (SECURITY DEFINER). Do not grant anon direct insert on orders/order_items.
