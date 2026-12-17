begin;
create table if not exists public.report_drafts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  animal_type text check (animal_type in ('Dog','Cat','Bird','Wildlife','Other')),
  category text check (category in ('Injured stray','Abandoned pet','Trapped animal','Lost pet','Suspected cruelty','Wildlife in distress')),
  description text not null default '' check (char_length(description) <= 1000),
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  photo_hex text check (char_length(photo_hex) <= 16777216 and char_length(photo_hex) % 2 = 0 and photo_hex !~ '[^0-9a-f]'),
  photo_type text,
  photo_extension text,
  updated_at timestamptz not null default now(),
  check ((latitude is null) = (longitude is null)),
  check ((photo_hex is null and photo_type is null and photo_extension is null) or
    (photo_hex is not null and photo_type is not null and photo_extension is not null and
     photo_type in ('image/jpeg','image/png','image/webp','image/heic','image/heif') and
     photo_extension in ('jpg','jpeg','png','webp','heic','heif')))
);
create index if not exists report_drafts_owner_updated_idx on public.report_drafts(user_id, updated_at desc);
alter table public.report_drafts enable row level security;
revoke all on public.report_drafts from anon;
grant select, insert, update, delete on public.report_drafts to authenticated;
drop policy if exists "Users manage own drafts" on public.report_drafts;
create policy "Users manage own drafts" on public.report_drafts for all to authenticated
using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
commit;
