-- Razakii Prop Firm referral system
-- Run once in Supabase SQL Editor. Safe to re-run.
create table if not exists public.referral_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  referral_code text not null unique,
  referred_by uuid references public.referral_accounts(user_id) on delete set null,
  created_at timestamptz not null default now()
);

create or replace function public.create_referral_account()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  referrer_id uuid;
  new_code text;
begin
  if coalesce(new.raw_user_meta_data->>'referral_code', '') <> '' then
    select user_id into referrer_id
    from public.referral_accounts
    where upper(referral_code) = upper(new.raw_user_meta_data->>'referral_code')
    limit 1;
  end if;

  new_code := upper(substr(replace(new.id::text, '-', ''), 1, 8));

  insert into public.referral_accounts(user_id, referral_code, referred_by)
  values (new.id, new_code, referrer_id)
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_referral on auth.users;
create trigger on_auth_user_created_referral
after insert on auth.users
for each row execute procedure public.create_referral_account();

-- Backfill users who registered before the referral system was installed.
insert into public.referral_accounts(user_id, referral_code)
select id, upper(substr(replace(id::text, '-', ''), 1, 8))
from auth.users
on conflict (user_id) do nothing;

alter table public.referral_accounts enable row level security;

drop policy if exists "Users read own referral account" on public.referral_accounts;
create policy "Users read own referral account"
on public.referral_accounts for select to authenticated
using (auth.uid() = user_id);

create or replace function public.get_my_referral_stats()
returns table(referral_code text, referral_count bigint)
language sql
security definer
stable
set search_path = public
as $$
  select ra.referral_code,
         (select count(*) from public.referral_accounts invited where invited.referred_by = auth.uid())
  from public.referral_accounts ra
  where ra.user_id = auth.uid()
  limit 1;
$$;

revoke all on function public.get_my_referral_stats() from public;
grant execute on function public.get_my_referral_stats() to authenticated;
grant select on public.referral_accounts to authenticated;
