-- Protect legal content without changing existing branding permissions.
CREATE FUNCTION private.cadir_guard_legal_content()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE v text;
BEGIN
  IF current_user <> 'authenticated'
     OR (SELECT auth.jwt() ->> 'aal') IS DISTINCT FROM 'aal2'
     OR NOT (SELECT private.is_business_admin_for_rejected_dispositions())
     OR NOT (SELECT private.cadir_has_active_session()) THEN
    RAISE EXCEPTION 'Yasal metinleri yalnızca etkin AAL2 oturumu olan tam yönetici değiştirebilir.' USING ERRCODE = '42501';
  END IF;
  FOREACH v IN ARRAY ARRAY[
    CASE WHEN OLD.kvkk_text IS DISTINCT FROM NEW.kvkk_text THEN NEW.kvkk_text END,
    CASE WHEN OLD.privacy_text IS DISTINCT FROM NEW.privacy_text THEN NEW.privacy_text END,
    CASE WHEN OLD.signup_contract_text IS DISTINCT FROM NEW.signup_contract_text THEN NEW.signup_contract_text END,
    CASE WHEN OLD.terms_text IS DISTINCT FROM NEW.terms_text THEN NEW.terms_text END
  ] LOOP
    IF v IS NOT NULL AND (btrim(v) = '' OR v ~ '\[[^]]+\]') THEN
      RAISE EXCEPTION 'Yasal metindeki eksik alanları tamamlayın.' USING ERRCODE = '23514';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.cadir_guard_legal_content() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER cadir_guard_legal_content
BEFORE UPDATE OF kvkk_text, privacy_text, signup_contract_text, terms_text ON public.app_content
FOR EACH ROW WHEN (
  OLD.kvkk_text IS DISTINCT FROM NEW.kvkk_text OR
  OLD.privacy_text IS DISTINCT FROM NEW.privacy_text OR
  OLD.signup_contract_text IS DISTINCT FROM NEW.signup_contract_text OR
  OLD.terms_text IS DISTINCT FROM NEW.terms_text
) EXECUTE FUNCTION private.cadir_guard_legal_content();
