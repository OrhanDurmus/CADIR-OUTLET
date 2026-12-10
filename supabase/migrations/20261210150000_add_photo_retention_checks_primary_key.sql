alter table private.photo_retention_checks
  add column if not exists id bigint generated always as identity;

alter table private.photo_retention_checks
  add constraint photo_retention_checks_pkey primary key (id);
