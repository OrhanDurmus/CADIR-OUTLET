CREATE FUNCTION private.cadir_guard_support_contact()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF current_user <> 'authenticated'
     OR (SELECT auth.jwt() ->> 'aal') IS DISTINCT FROM 'aal2'
     OR NOT (SELECT private.is_business_admin_for_rejected_dispositions())
     OR NOT (SELECT private.cadir_has_active_session()) THEN
    RAISE EXCEPTION 'İletişim bilgilerini yalnızca etkin AAL2 oturumu olan tam yönetici değiştirebilir.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.cadir_guard_support_contact() FROM PUBLIC, anon, authenticated, service_role;

-- Branding staff retain their existing rights over all other content fields.
CREATE TRIGGER cadir_guard_support_contact
BEFORE UPDATE OF contact_email, contact_phone ON public.app_content
FOR EACH ROW
WHEN (OLD.contact_email IS DISTINCT FROM NEW.contact_email
   OR OLD.contact_phone IS DISTINCT FROM NEW.contact_phone)
EXECUTE FUNCTION private.cadir_guard_support_contact();
