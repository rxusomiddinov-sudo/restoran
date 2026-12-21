# Architecture

## Stack
- Frontend: static HTML/CSS/JS (ES modules), deployed on Vercel (`public/`).
- Backend: Supabase (Postgres, Auth, RLS, Realtime, Storage, RPC).
- No service_role key in frontend. Only `SUPABASE_URL` + `SUPABASE_ANON_KEY`.

## Modules
- Public: landing + QR menu (`menu.html?branch=<id>&table=<token>`).
- Auth: Supabase Auth email/password; `profiles` maps auth user to role/branch.
- Superadmin: all branches, users/roles, approvals, finance, audit.
- Admin: own branch menu/tables/QR/orders/staff requests/finance.
- Cashier/POS: find order by 5-digit code, take payment, close order.
- Kitchen (KDS): realtime order cards, status updates.

## Key Principles
- Branch isolation by `branch_id` on all tenant data.
- RLS is the real security boundary; frontend checks are UX only.
- Money/order-critical actions use SQL RPC in transactions (`FOR UPDATE`).
- Order code is generated server-side, unique among active orders per branch.
- Prices are snapshotted into `order_items` at order creation; totals computed in DB.
- Audit log records sensitive actions.

## Data Flow
1. Customer scans QR -> loads branch menu (active items).
2. `create_order` RPC validates table token, computes totals, creates order/items, generates 5-digit code.
3. Realtime broadcasts `orders` insert/update to kitchen/cashier/admin.
4. Kitchen updates status via permitted RPC/update.
5. Cashier finds by code -> `close_order_payment` RPC locks order, inserts payment+transaction, marks paid/closed.
6. Admin creates employee request -> Superadmin approves/rejects; approval creates employee record (and profile link when auth user exists).

## Environment
Create `public/assets/js/config/env.js` (copy from `env.example.js`) with:
```js
export const SUPABASE_URL = "https://YOUR_PROJECT.supabase.co";
export const SUPABASE_ANON_KEY = "YOUR_ANON_KEY";
```
GitHub/Vercel/Supabase keys are provided by user later; do not commit secrets.