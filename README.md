# Gold Intelligence Centre V1

Separate Netlify dashboard for the XAU/USD Gold scanner intelligence layer.

## What it does

- Reads only from the existing Gold scanner Supabase project.
- Reads the `xau_intelligence_*` tables created by `xau_master_intelligence_sql_v1.sql`.
- Does not call Twelve Data.
- Does not change scanner logic.
- Includes a refresh button that calls `refresh_xau_intelligence()` in Supabase.

## Required Netlify environment variables

Set these in Netlify → Site configuration → Environment variables:

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `INTELLIGENCE_ADMIN_PASSWORD` optional, used to protect refresh/export buttons.

## Supabase required first

Run this SQL once in the existing XAU/USD scanner Supabase:

`supabase/xau_master_intelligence_sql_v1.sql`

You have already run this if these tables exist:

- `xau_intelligence_events`
- `xau_intelligence_daily`
- `xau_intelligence_hourly`
- `xau_intelligence_weekday`
- `xau_intelligence_sessions`
- `xau_intelligence_mtf_authority`
- `xau_intelligence_structure_sequences`
- `xau_intelligence_zones`
- `xau_intelligence_mtf_snapshots`
- `xau_intelligence_refresh_log`

## Deploy

Upload this ZIP to a new separate Netlify project.
