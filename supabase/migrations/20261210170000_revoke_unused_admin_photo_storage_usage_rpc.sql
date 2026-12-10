-- This RPC has no frontend, policy, trigger, view, or function callers.
-- Keep it unavailable through the public PostgREST API to authenticated users.
revoke execute on function public.admin_photo_storage_usage() from authenticated;
