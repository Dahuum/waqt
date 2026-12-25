begin;
set local role anon;
do $$ begin
    if (select count(*) from public.todos where title='Awdah connection verified') <> 1 then
        raise exception 'Missing test row';
    end if;
    if has_table_privilege('anon','public.todos','insert,update,delete') then
        raise exception 'Anonymous writes allowed';
    end if;
end $$;
rollback;
