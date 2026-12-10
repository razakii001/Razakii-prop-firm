-- Razakii Prop Firm payment records (BNB Smart Chain)
-- Run this file in Supabase SQL Editor. Never put the service-role key in the browser.

create table if not exists public.challenge_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  challenge_size text not null check (challenge_size in ('$5,000','$10,000','$25,000','$50,000','$100,000')),
  fee_usd numeric(10,2) not null check (fee_usd in (5,15,25,35,50)),
  asset text not null default 'BNB' check (asset = 'BNB'),
  network text not null default 'BSC' check (network = 'BSC'),
  wallet_address text not null default '0x4012d543fbde2918D01fb8156fD291C2B67C2c6a',
  tx_hash text not null unique check (tx_hash ~* '^0x[a-f0-9]{64}$'),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

alter table public.challenge_payments enable row level security;

-- A signed-in trader may submit a payment record only for their own account.
drop policy if exists "Traders submit own payments" on public.challenge_payments;
create policy "Traders submit own payments"
on public.challenge_payments for insert to authenticated
with check (
  auth.uid() = user_id
  and status = 'pending'
  and reviewed_at is null
  and reviewed_by is null
  and wallet_address = '0x4012d543fbde2918D01fb8156fD291C2B67C2c6a'
);

-- Traders can see only their own payment submissions.
drop policy if exists "Traders view own payments" on public.challenge_payments;
create policy "Traders view own payments"
on public.challenge_payments for select to authenticated
using (auth.uid() = user_id);

-- Only the designated, email-confirmed admin can see all payment records.
drop policy if exists "Admin views all payments" on public.challenge_payments;
create policy "Admin views all payments"
on public.challenge_payments for select to authenticated
using (
  (auth.jwt() ->> 'email') = 'Abdulrazakrabiu2@gmail.com'
  and coalesce((auth.jwt() ->> 'email_confirmed_at'), '') <> ''
);

-- Only the designated admin can approve/reject records.
drop policy if exists "Admin reviews payments" on public.challenge_payments;
create policy "Admin reviews payments"
on public.challenge_payments for update to authenticated
using (
  (auth.jwt() ->> 'email') = 'Abdulrazakrabiu2@gmail.com'
  and coalesce((auth.jwt() ->> 'email_confirmed_at'), '') <> ''
)
with check (
  (auth.jwt() ->> 'email') = 'Abdulrazakrabiu2@gmail.com'
  and coalesce((auth.jwt() ->> 'email_confirmed_at'), '') <> ''
);

grant select, insert, update on public.challenge_payments to authenticated;

-- NOTE: This table records submitted TX hashes. An admin must independently verify
-- the BSC transaction (success, native BNB transfer, exact recipient, amount,
-- sender, and confirmations) before approving. Do not auto-approve from a screenshot.
