-- Run once in the SQL editor of the group's shared Supabase project.
begin;
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(trim(full_name)) between 1 and 100),
  username text not null unique check (username ~ '^[a-z0-9_]{3,30}$'),
  is_admin boolean not null default false
);

create function public.create_paw_rescue_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name, username)
  values (new.id, trim(new.raw_user_meta_data->>'full_name'),
          lower(trim(new.raw_user_meta_data->>'username')));
  return new;
end;
$$;
revoke execute on function public.create_paw_rescue_profile() from public;
create trigger paw_rescue_profile after insert on auth.users
for each row execute function public.create_paw_rescue_profile();

create function public.paw_rescue_is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and is_admin);
$$;
revoke execute on function public.paw_rescue_is_admin() from public;
grant execute on function public.paw_rescue_is_admin() to authenticated;

create table public.animal_cases (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references public.profiles(id),
  animal_type text not null check (animal_type in ('Dog','Cat','Bird','Wildlife','Other')),
  category text not null check (category in ('Injured stray','Abandoned pet','Trapped animal',
      'Lost pet','Suspected cruelty','Wildlife in distress')),
  description text not null check (char_length(trim(description)) between 1 and 1000),
  status text not null default 'New' check (status in ('New','Rescue in progress','Rescued')),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  photo_path text check (photo_path is null or split_part(photo_path, '/', 1) = reporter_id::text),
  user_agent text not null check (char_length(user_agent) between 1 and 300),
  submitted_at timestamptz not null default now()
);
create index animal_cases_submitted_idx on public.animal_cases (submitted_at desc);

alter table public.profiles enable row level security;
alter table public.animal_cases enable row level security;
revoke all on public.profiles, public.animal_cases from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.animal_cases to authenticated;
create policy "Own profile or admin" on public.profiles for select to authenticated
using (id = (select auth.uid()) or (select public.paw_rescue_is_admin()));
create policy "Authenticated case map" on public.animal_cases for select to authenticated
using (true);
create policy "Submit case or admin add" on public.animal_cases for insert to authenticated
with check ((reporter_id = (select auth.uid()) and status = 'New')
  or (select public.paw_rescue_is_admin()));
create policy "Admin edit" on public.animal_cases for update to authenticated
using ((select public.paw_rescue_is_admin())) with check ((select public.paw_rescue_is_admin()));
create policy "Admin delete" on public.animal_cases for delete to authenticated
using ((select public.paw_rescue_is_admin()));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('case-photos', 'case-photos', false, 8388608, array['image/jpeg','image/png','image/webp','image/heic','image/heif']);
create policy "Upload own evidence" on storage.objects for insert to authenticated
with check (bucket_id = 'case-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "View attached evidence" on storage.objects for select to authenticated
using (bucket_id = 'case-photos' and (
  (storage.foldername(name))[1] = (select auth.uid())::text or
  exists (select 1 from public.animal_cases c where c.photo_path = name)
));
create policy "Remove unattached own evidence or admin evidence" on storage.objects for delete to authenticated
using (bucket_id = 'case-photos' and (
  (select public.paw_rescue_is_admin()) or (
    (storage.foldername(name))[1] = (select auth.uid())::text and
    not exists (select 1 from public.animal_cases c where c.photo_path = name)
  )
));

alter publication supabase_realtime add table public.animal_cases;
commit;
