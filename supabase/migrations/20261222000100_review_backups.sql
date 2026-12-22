-- One opt-in backup per signed-in Awdah user. No voice or location columns.
create table public.awdah_review_backups (
    owner_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
    revision uuid not null default gen_random_uuid(),
    updated_at timestamptz not null default now(),
    format_version integer not null default 1 check (format_version = 1),
    progress jsonb not null,
    constraint bounded_progress check (octet_length(progress::text) <= 1048576),
    constraint known_progress_fields check (
        jsonb_typeof(progress) = 'object'
        and progress ?& array['spots', 'samples', 'reviews', 'heard', 'bookmarks']
        and (progress - array['spots', 'samples', 'reviews', 'heard', 'bookmarks',
                              'active', 'readingPlace', 'liveChecks']) = '{}'::jsonb
        and jsonb_typeof(progress->'spots') = 'array'
        and jsonb_array_length(progress->'spots') = 60
        and jsonb_typeof(progress->'samples') = 'object'
        and jsonb_typeof(progress->'reviews') = 'object'
        and jsonb_typeof(progress->'heard') = 'object'
        and jsonb_typeof(progress->'bookmarks') = 'object'
        and (not (progress ? 'liveChecks') or jsonb_typeof(progress->'liveChecks') = 'object')
        and (not (progress ? 'active') or
             (jsonb_typeof(progress->'active') = 'number' and (progress->>'active')::integer between 1 and 480))
        and (not (progress ? 'readingPlace') or
             (jsonb_typeof(progress->'readingPlace') = 'number' and (progress->>'readingPlace')::integer between 1 and 6214))
    )
);

alter table public.awdah_review_backups enable row level security;
revoke all on public.awdah_review_backups from public, anon, authenticated;
grant select, delete on public.awdah_review_backups to authenticated;
grant insert (progress), update (progress) on public.awdah_review_backups to authenticated;

create policy own_backup on public.awdah_review_backups
    for all to authenticated
    using (owner_id = (select auth.uid()))
    with check (owner_id = (select auth.uid()));

-- Server-generated revisions let a client detect a stale write, including
-- when a backup was deleted and recreated on another device.
create function public.awdah_stamp_backup() returns trigger
    language plpgsql security invoker set search_path = ''
as $$
begin
    new.revision := gen_random_uuid();
    new.updated_at := clock_timestamp();
    return new;
end;
$$;
revoke all on function public.awdah_stamp_backup() from public, anon, authenticated;
create trigger stamp_review_backup before update on public.awdah_review_backups
    for each row execute function public.awdah_stamp_backup();
