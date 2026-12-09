-- Remove direct anonymous-role access to user-private operational records.
-- Authenticated users remain governed by the existing row-level security policies.

REVOKE ALL PRIVILEGES ON TABLE
  public.account_suspension_requests,
  public.account_suspensions,
  public.callback_requests,
  public.payment_issue_reports,
  public.star_reward_balances,
  public.star_reward_events
FROM anon;
