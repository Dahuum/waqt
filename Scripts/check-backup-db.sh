#!/bin/bash
# Exercise the migration in a temporary socket-only PostgreSQL cluster.
# The Auth stub covers role and owner checks, not real JWT verification.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /tmp/awdah-db.XXXXXXXX)
trap 'pg_ctl -D "$tmp/data" -m immediate stop >/dev/null 2>&1 || true; rm -r -- "$tmp"' EXIT
initdb -D "$tmp/data" -U postgres -A trust --no-locale -E UTF8 >/dev/null
pg_ctl -D "$tmp/data" -l "$tmp/log" -o "-h '' -k $tmp" -w start
db=(psql -X -h "$tmp" -U postgres -d postgres -v ON_ERROR_STOP=1)
"${db[@]}" <<'SQL'
create role anon;
create role authenticated;
create schema auth;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as
$$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
grant usage on schema auth to authenticated, anon;
SQL
for migration in supabase/migrations/*.sql; do "${db[@]}" -f "$migration"; done
"${db[@]}" -f supabase/tests/owner_isolation.sql
"${db[@]}" -f supabase/tests/profiles.sql
"${db[@]}" -f supabase/tests/connection_test.sql
