# RLS / Security Plan

## Rules
- RLS enabled on every table. No permissive public policies except controlled menu read and order RPC entry points.
- Helper functions (SQL): `is_superadmin()`, `current_branch_id()`, `current_role()`, `has_role(...)`.
- `profiles` is source of truth for role/branch. Users cannot update own `role_id`, `branch_id`, `organization_id`, `is_active`.

## Policy Matrix (summary)
- `organizations`: superadmin CRUD; others read own org.
- `branches`: superadmin CRUD; admin/cashier/kitchen read own branch; admin update limited own branch via RPC or column-restricted policy.
- `profiles`: user read self; superadmin read/write; admin read staff in own branch (no role escalation).
- `roles/permissions/role_permissions`: read authenticated; write superadmin only.
- `categories/menu_items`: public read active rows; write superadmin.
- `branch_menu_items/tables`: public read active for menu resolution by branch; admin manage own branch; superadmin all.
- `qr_codes`: no public direct read of raw secrets; resolve via RPC by token; admin/superadmin manage.
- `orders/order_items/order_status_history`: insert/create via RPC; select/update by branch staff; cashier/kitchen limited status transitions; superadmin all.
- `payments/cash_registers/transactions`: cashier/admin/superadmin in own branch; kitchen none; immutable after close except superadmin correction with audit.
- `employee_requests`: admin insert/select own branch; superadmin select/update review; no delete.
- `employee_records/salary_records`: superadmin all; admin select own branch (MVP read-only).
- `audit_logs`: select superadmin (admin own branch optional later); insert via RPC/trigger only.

## Critical RPCs (SECURITY DEFINER, strict checks)
- `resolve_table_by_token(token)` -> returns branch/table if active.
- `create_public_order(branch_id, table_token, items jsonb, note)` -> validates token, prices from DB, computes totals, inserts order/items, generates unique 5-digit code.
- `kitchen_update_order_status(order_id, new_status)` -> branch+role check, allowed transitions.
- `find_order_by_code(code)` -> cashier/admin/superadmin, own branch, active/unpaid.
- `close_order_payment(order_id, method, amount, reference)` -> locks order, prevents double payment, inserts payment+income transaction, closes order, writes audit.
- `review_employee_request(request_id, decision, note)` -> superadmin only.

## Storage
- Buckets: `menu-images` (public read), `branch-images` (public read), `employee-photos` (private).
- Writes restricted by role/branch folder convention.

## Notes
- Service role key never in client.
- Frontend route guards are convenience only.
- All status changes validated in SQL (CHECK + RPC).