-- Defense in depth: the table is private-schema-only and currently granted
-- exclusively to postgres. Enabling RLS protects against future grants while
-- preserving owner-operated maintenance jobs.
ALTER TABLE private.photo_retention_checks ENABLE ROW LEVEL SECURITY;
