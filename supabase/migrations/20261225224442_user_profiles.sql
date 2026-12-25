-- Only store an optional display name. Email and identity providers stay in Auth.
create table public.awdah_profiles (
    owner_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
    display_name text not null check (
        display_name = btrim(display_name) and char_length(display_name) between 1 and 70
        and display_name !~ '[[:cntrl:]]'
    )
);
alter table public.awdah_profiles enable row level security;
revoke all on public.awdah_profiles from public, anon, authenticated;
grant select, delete on public.awdah_profiles to authenticated;
grant insert (display_name), update (display_name) on public.awdah_profiles to authenticated;
create policy own_profile on public.awdah_profiles for all to authenticated
using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
