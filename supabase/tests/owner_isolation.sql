-- Run in a disposable Supabase development database as postgres.
-- All fixture users and progress are rolled back.
begin;
insert into auth.users (id) values
    ('11111111-1111-4111-8111-111111111111'),
    ('22222222-2222-4222-8222-222222222222');

set local role anon;
do $$
begin
    perform 1 from public.awdah_review_backups;
    raise exception 'Anonymous read unexpectedly succeeded';
exception when insufficient_privilege then null;
end;
$$;

set local role authenticated;
set local request.jwt.claim.sub = '11111111-1111-4111-8111-111111111111';
do $$
declare
    data jsonb := jsonb_build_object(
        'spots', (select jsonb_agg(n order by n) from generate_series(1,480,8) as n),
        'samples', '{}'::jsonb, 'reviews', '{}'::jsonb, 'heard', '{}'::jsonb,
        'bookmarks', '{}'::jsonb, 'readingPlace', 42);
    original uuid;
    current_version uuid;
begin
    insert into public.awdah_review_backups (progress) values (data) returning revision into original;
    if (select progress from public.awdah_review_backups) is distinct from data then
        raise exception 'Backup did not round-trip';
    end if;
    begin
        update public.awdah_review_backups set progress = data || '{"prayers":[]}';
        raise exception 'Unexpected field accepted';
    exception when check_violation then null;
    end;
    begin
        update public.awdah_review_backups set progress = data || '{"readingPlace":6215}';
        raise exception 'Invalid reading place accepted';
    exception when check_violation then null;
    end;
    begin
        update public.awdah_review_backups set owner_id = '22222222-2222-4222-8222-222222222222';
        raise exception 'Ownership could be changed';
    exception when insufficient_privilege then null;
    end;
    update public.awdah_review_backups set progress = data || '{"readingPlace":43}'
        where revision = original returning revision into current_version;
    if current_version is null or current_version = original then
        raise exception 'Update failed to rotate the server revision';
    end if;
    update public.awdah_review_backups set progress = data where revision = original;
    if found then raise exception 'Stale revision overwrote progress'; end if;
end;
$$;

set local request.jwt.claim.sub = '22222222-2222-4222-8222-222222222222';
do $$
begin
    perform 1 from public.awdah_review_backups;
    if found then raise exception 'Cross-account read'; end if;
    update public.awdah_review_backups set progress = progress;
    if found then raise exception 'Cross-account update'; end if;
    delete from public.awdah_review_backups;
    if found then raise exception 'Cross-account delete'; end if;
    begin
        insert into public.awdah_review_backups (owner_id,progress)
            values ('11111111-1111-4111-8111-111111111111', '{}'::jsonb);
        raise exception 'Spoofed owner accepted';
    exception when insufficient_privilege then null;
    end;
end;
$$;
set local request.jwt.claim.sub = '11111111-1111-4111-8111-111111111111';
do $$
declare
    saved public.awdah_review_backups;
    replacement uuid;
begin
    delete from public.awdah_review_backups returning * into strict saved;
    insert into public.awdah_review_backups (progress) values (saved.progress) returning revision into replacement;
    if replacement = saved.revision then raise exception 'Deleted revision reused'; end if;
end;
$$;
reset role;
delete from auth.users where id = '11111111-1111-4111-8111-111111111111';
do $$
begin
    if exists (select 1 from public.awdah_review_backups where owner_id = '11111111-1111-4111-8111-111111111111') then
        raise exception 'Account deletion left backup behind';
    end if;
end;
$$;
rollback;
