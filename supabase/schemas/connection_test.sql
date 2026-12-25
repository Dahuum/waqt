-- Temporary public connection fixture. No account data or user writes.
create table public.todos (
    title text primary key check (title = 'Awdah connection verified')
);
alter table public.todos enable row level security;
revoke all on public.todos from public, anon, authenticated;
grant select on public.todos to anon;
create policy read_connection_test on public.todos for select to anon using (true);
insert into public.todos (title) values ('Awdah connection verified');
