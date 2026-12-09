-- Restore the sequence-backed primary-key default used by photo cleanup audit writes.
-- The sequence already exists in the deployed schema, but the column has no default.
ALTER TABLE private.photo_cleanup_audit
  ALTER COLUMN id SET DEFAULT nextval('private.photo_cleanup_audit_id_seq'::regclass);

ALTER SEQUENCE private.photo_cleanup_audit_id_seq
  OWNED BY private.photo_cleanup_audit.id;

-- Keep the sequence ahead of existing audit rows; start at 1 for an empty table.
SELECT setval(
  'private.photo_cleanup_audit_id_seq'::regclass,
  COALESCE((SELECT max(id) FROM private.photo_cleanup_audit), 1),
  EXISTS (SELECT 1 FROM private.photo_cleanup_audit)
);
