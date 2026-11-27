-- One-time codes for the "Forgot password?" flow.
--
-- Kept separate from public.otp_verifications (phone verification) so a
-- verification code can never be used to change a password. The table is
-- service-role only: no RLS policies are granted to anonymous/authenticated
-- users, and the password-reset Edge Function is the sole writer.

create table if not exists public.password_reset_otps (
  phone text primary key,
  code_hash text not null,
  attempts integer not null default 0,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

alter table public.password_reset_otps enable row level security;
