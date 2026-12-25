begin;
insert into auth.users (id) values
('11111111-1111-4111-8111-111111111111'),('22222222-2222-4222-8222-222222222222');
set local role anon;
do $$ begin
    perform 1 from public.awdah_profiles;
    raise exception 'Anonymous profile read';
exception when insufficient_privilege then null; end $$;
set local role authenticated;
set local request.jwt.claim.sub = '11111111-1111-4111-8111-111111111111';
insert into public.awdah_profiles (display_name) values ('عودة');
do $$ begin
    update public.awdah_profiles set display_name='First';
    if not found then raise exception 'Owner unable to update profile'; end if;
    begin
        update public.awdah_profiles set owner_id='22222222-2222-4222-8222-222222222222';
        raise exception 'Transferred profile';
    exception when insufficient_privilege then null; end;
end $$;
set local request.jwt.claim.sub = '22222222-2222-4222-8222-222222222222';
do $$ begin
    if exists(select from public.awdah_profiles) then raise exception 'Read other user'; end if;
    update public.awdah_profiles set display_name='Another';
    if found then raise exception 'Changed other user'; end if;
    delete from public.awdah_profiles;
    if found then raise exception 'Deleted other user'; end if;
end $$;
reset role;
delete from auth.users where id='11111111-1111-4111-8111-111111111111';
do $$ begin
    if exists(select from public.awdah_profiles where owner_id='11111111-1111-4111-8111-111111111111') then
        raise exception 'Profile still exists'; end if;
end $$;
rollback;
