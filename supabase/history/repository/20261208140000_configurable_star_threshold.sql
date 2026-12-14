alter table public.business_settings add column if not exists star_shipments_per_star integer not null default 2 check (star_shipments_per_star between 1 and 100);
