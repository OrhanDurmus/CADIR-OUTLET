-- This RPC has no frontend, policy, trigger, view, or function callers.
-- Keep it unavailable through the public PostgREST API to authenticated users.
-- Varlık kontrolü: fonksiyon prod'da mevcut; temiz kurulumlarda atlanır.
DO $$
BEGIN
  IF to_regprocedure('public.admin_photo_storage_usage()') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.admin_photo_storage_usage() FROM authenticated';
  END IF;
END $$;
