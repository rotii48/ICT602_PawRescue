-- Paw Rescue: Shelter Management

begin;

create table if not exists public.shelters (
    id uuid primary key default gen_random_uuid(),
    name text not null
        check (char_length(trim(name)) between 1 and 150),
    phone text,
    email text,
    address text not null
        check (char_length(trim(address)) > 0),
    status text not null default 'Active'
        check (status in ('Active', 'Inactive', 'At Capacity')),
    notes text,
    created_at timestamptz not null default now()
);

-- Enable database security
alter table public.shelters enable row level security;

revoke all on public.shelters from anon;

grant select, insert, update, delete
on public.shelters to authenticated;

-- Only administrators can manage shelters
drop policy if exists "Admin manage shelters"
on public.shelters;

create policy "Admin manage shelters"
on public.shelters
for all
to authenticated
using ((select public.paw_rescue_is_admin()))
with check ((select public.paw_rescue_is_admin()));

commit;
