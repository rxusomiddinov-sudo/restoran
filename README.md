# Restoran (RMS)

Multi-branch Restaurant Management System (Supabase + static frontend).

## Status
Foundation scaffold + SQL migrations are prepared. Supabase/GitHub keys are not included.

## Quick start
1. Create Supabase project.
2. Run SQL migrations in order from `supabase/migrations/`.
3. Run `supabase/seed/001_seed.sql` (after replacing IDs as needed).
4. Copy `public/assets/js/config/env.example.js` to `public/assets/js/config/env.js` and set:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
5. Serve `public/` locally (any static server) or deploy to Vercel.

## Structure
- `public/` - frontend (role panels + QR menu)
- `supabase/migrations/` - schema, RPC/functions, RLS
- `docs/` - architecture and security plan

## Security notes
- Never put `service_role` key in frontend.
- RLS is the real access control.
- Payment/order closing uses atomic SQL RPC.