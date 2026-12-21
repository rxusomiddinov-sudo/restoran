# Decisions (MVP defaults)

- One organization, many branches (`organizations` kept for future SaaS).
- Roles: `superadmin`, `admin`, `cashier`, `kitchen`. Superadmin has global scope (`branch_id` NULL).
- Admin manages only own branch. Admin can create employee requests; only superadmin approves.
- Payments: cash/card/other recorded as method; MVP assumes single full payment per order.
- Order code: 5 digits, unique among active (not closed/cancelled) orders per branch; generated in DB.
- Public QR uses table token (unguessable) in URL; RLS/RPC validates token-branch-table binding.
- Currency stored as `numeric(12,2)` (default UZS-friendly, no currency conversion in MVP).
- UI language: Uzbek (simple), code/comments minimal.
- No Edge Functions required for MVP; Postgres RPC + RLS used. Email/invite flows can be added later.