-- Keep the audit id sequence owned by its column and ahead of existing rows.
-- Works for both serial and GENERATED ... AS IDENTITY columns: identity
-- columns already own their sequence, so only ownership/setval are ensured.
DO $$
DECLARE
  v_seq text;
BEGIN
  v_seq := pg_get_serial_sequence('private.photo_cleanup_audit', 'id');
  IF v_seq IS NOT NULL THEN
    EXECUTE format('ALTER SEQUENCE %s OWNED BY private.photo_cleanup_audit.id', v_seq);
    EXECUTE format(
      'SELECT setval(%L, COALESCE((SELECT max(id) FROM private.photo_cleanup_audit), 1), EXISTS (SELECT 1 FROM private.photo_cleanup_audit))',
      v_seq
    );
  END IF;
END $$;
