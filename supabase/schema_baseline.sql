-- Production semasinin birebir envanteri (audit-sonuc.txt BLOK 2+6+8'den uretildi).
-- Yalnizca staging/bos veritabanlar icin referanstir; production'a uygulanmaz.
-- FK kisitlamalari ve IDENTITY detaylari icermiyor olabilir.

create schema if not exists private;

create table if not exists private.photo_cleanup_audit (
  id bigint NOT NULL,
  object_path text NOT NULL,
  reason text NOT NULL,
  outcome text NOT NULL,
  attempted_at timestamptz NOT NULL DEFAULT now(),
  error_code text
);

alter table private.photo_cleanup_audit add primary key (id);

alter table private.photo_cleanup_audit enable row level security;

create table if not exists private.photo_retention_checks (
  checked_at timestamptz NOT NULL DEFAULT now(),
  eligible_in_batch integer NOT NULL
);

alter table private.photo_retention_checks enable row level security;

create table if not exists public.account_suspension_requests (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  message text NOT NULL,
  status text NOT NULL DEFAULT 'submitted'::text,
  admin_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  reviewed_by uuid
);

alter table public.account_suspension_requests add primary key (id);

alter table public.account_suspension_requests enable row level security;

create table if not exists public.account_suspensions (
  user_id uuid NOT NULL,
  active boolean NOT NULL DEFAULT true,
  reason text NOT NULL DEFAULT 'Ardışık iki reddedilen gönderi'::text,
  suspended_at timestamptz NOT NULL DEFAULT now(),
  lifted_at timestamptz,
  lifted_by uuid
);

alter table public.account_suspensions add primary key (user_id);

alter table public.account_suspensions enable row level security;

create table if not exists public.addresses (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  label text NOT NULL,
  city text NOT NULL,
  district text NOT NULL,
  address text NOT NULL
);

alter table public.addresses add primary key (id);

alter table public.addresses enable row level security;

create table if not exists public.app_content (
  id boolean NOT NULL DEFAULT true,
  eyebrow text NOT NULL DEFAULT 'YENİDEN HAYAT BULSUN'::text,
  headline text NOT NULL DEFAULT 'Her Kıyafetin Bir Değeri Var.'::text,
  description text NOT NULL DEFAULT 'Kullanmadığın kıyafetleri gönder, ödemeni al.'::text,
  contact_email text,
  contact_phone text,
  announcement text NOT NULL DEFAULT ''::text,
  maintenance_mode boolean NOT NULL DEFAULT false,
  maintenance_message text NOT NULL DEFAULT 'Şu anda bakım çalışması yapıyoruz.'::text,
  brand_primary text NOT NULL DEFAULT '#12382b'::text,
  brand_accent text NOT NULL DEFAULT '#d4af37'::text,
  logo_url text,
  shipping_provider text NOT NULL DEFAULT 'PTT Kargo'::text,
  shipping_fee numeric NOT NULL DEFAULT 0,
  shipping_conditions text NOT NULL DEFAULT ''::text,
  privacy_text text NOT NULL DEFAULT ''::text,
  terms_text text NOT NULL DEFAULT ''::text,
  kvkk_text text NOT NULL DEFAULT ''::text,
  star_member_info_title text NOT NULL DEFAULT 'Yıldız Üye nedir?'::text,
  star_member_info_text text NOT NULL DEFAULT 'Yıldız Üyelik, onaylanan gönderilerinizle yıldız biriktirmenizi ve üyelik durumunuzu takip etmenizi sağlayan programdır. Her yıldız için gereken onaylı gönderi sayısı uygulamadaki ilerleme çubuğunda gösterilir. Üyelik aktif olduğunda durumunuz ve varsa bitiş tarihi burada görünür.'::text,
  signup_contract_text text NOT NULL DEFAULT ''::text
);

alter table public.app_content add primary key (id);

alter table public.app_content enable row level security;

create table if not exists public.app_issue_reports (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  category text NOT NULL,
  description text NOT NULL,
  app_page text NOT NULL DEFAULT 'unknown'::text,
  device_info text,
  status text NOT NULL DEFAULT 'open'::text,
  admin_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);

alter table public.app_issue_reports add primary key (id);

alter table public.app_issue_reports enable row level security;

create table if not exists public.bank_recipients (
  user_id uuid NOT NULL DEFAULT auth.uid(),
  account_holder text NOT NULL,
  iban text NOT NULL
);

alter table public.bank_recipients add primary key (user_id);

alter table public.bank_recipients enable row level security;

create table if not exists public.business_admins (
  user_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

alter table public.business_admins add primary key (user_id);

alter table public.business_admins enable row level security;

create table if not exists public.business_finance_entries (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  entry_type text NOT NULL,
  description text NOT NULL,
  supplier text,
  quantity numeric NOT NULL DEFAULT 0,
  unit text NOT NULL DEFAULT 'adet'::text,
  unit_cost numeric NOT NULL DEFAULT 0,
  total_amount numeric NOT NULL,
  paid_amount numeric NOT NULL DEFAULT 0,
  payment_method text,
  entry_date date NOT NULL DEFAULT ((now() AT TIME ZONE 'Europe/Istanbul'::text))::date,
  notes text,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

alter table public.business_finance_entries add primary key (id);

alter table public.business_finance_entries enable row level security;

create table if not exists public.business_settings (
  id boolean NOT NULL DEFAULT true,
  minimum_kg numeric NOT NULL DEFAULT 3,
  maximum_kg numeric,
  women_price numeric NOT NULL DEFAULT 125,
  men_price numeric NOT NULL DEFAULT 125,
  children_price numeric NOT NULL DEFAULT 120,
  mixed_price numeric NOT NULL DEFAULT 150,
  accepting_shipments boolean NOT NULL DEFAULT true,
  bim_bonus numeric NOT NULL DEFAULT 100,
  bim_bonus_enabled boolean NOT NULL DEFAULT true,
  bim_bonus_min_kg numeric NOT NULL DEFAULT 3,
  bim_bonus_start timestamptz,
  bim_bonus_end timestamptz,
  photo_retention_days integer NOT NULL DEFAULT 7,
  star_shipments_per_star integer NOT NULL DEFAULT 2,
  fire_percentage numeric NOT NULL DEFAULT 10
);

alter table public.business_settings add primary key (id);

alter table public.business_settings enable row level security;

create table if not exists public.business_staff (
  user_id uuid NOT NULL,
  email text NOT NULL,
  permissions text[] NOT NULL,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  username text
);

alter table public.business_staff add primary key (user_id);

alter table public.business_staff enable row level security;

create table if not exists public.callback_requests (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  phone text NOT NULL,
  note text,
  status text NOT NULL DEFAULT 'pending'::text,
  admin_note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  due_at timestamptz NOT NULL DEFAULT (now() + '48:00:00'::interval),
  completed_at timestamptz,
  handled_by uuid
);

alter table public.callback_requests add primary key (id);

alter table public.callback_requests enable row level security;

create table if not exists public.clothing_categories (
  code text NOT NULL,
  label text NOT NULL,
  enabled boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL,
  unit_price numeric NOT NULL
);

alter table public.clothing_categories add primary key (code);

alter table public.clothing_categories enable row level security;

create table if not exists public.payment_issue_reports (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  shipment_id uuid NOT NULL,
  message text NOT NULL,
  status text NOT NULL DEFAULT 'open'::text,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  photo_path text
);

alter table public.payment_issue_reports add primary key (id);

alter table public.payment_issue_reports enable row level security;

create table if not exists public.payment_methods (
  code text NOT NULL,
  label text NOT NULL,
  enabled boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0
);

alter table public.payment_methods add primary key (code);

alter table public.payment_methods enable row level security;

create table if not exists public.profiles (
  user_id uuid NOT NULL,
  full_name text NOT NULL,
  phone text
);

alter table public.profiles add primary key (user_id);

alter table public.profiles enable row level security;

create table if not exists public.settings_audit (
  id bigint NOT NULL,
  actor uuid,
  changed_at timestamptz NOT NULL DEFAULT now(),
  old_values jsonb NOT NULL,
  new_values jsonb NOT NULL
);

alter table public.settings_audit add primary key (id);

alter table public.settings_audit enable row level security;

create table if not exists public.shipment_archive (
  shipment_id uuid NOT NULL,
  archived_at timestamptz NOT NULL DEFAULT now()
);

alter table public.shipment_archive add primary key (shipment_id);

alter table public.shipment_archive enable row level security;

create table if not exists public.shipment_bank_recipients (
  shipment_id uuid NOT NULL,
  account_holder text NOT NULL,
  iban text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

alter table public.shipment_bank_recipients add primary key (shipment_id);

alter table public.shipment_bank_recipients enable row level security;

create table if not exists public.shipment_items (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  shipment_id uuid NOT NULL,
  category_code text NOT NULL,
  category_label text NOT NULL,
  weight_kg numeric NOT NULL,
  unit_price numeric NOT NULL,
  line_total numeric
);

alter table public.shipment_items add primary key (id);

alter table public.shipment_items enable row level security;

create table if not exists public.shipment_operations (
  shipment_id uuid NOT NULL,
  stage text NOT NULL DEFAULT 'pending'::text,
  tracking_number text,
  actual_kg numeric,
  approved_amount numeric,
  payment_status text NOT NULL DEFAULT 'pending'::text,
  updated_at timestamptz NOT NULL DEFAULT now(),
  actual_items jsonb,
  paid_at timestamptz,
  photo_retention_hold boolean NOT NULL DEFAULT false,
  payment_reference text,
  payment_note text,
  gross_kg numeric,
  fire_kg numeric,
  fire_percentage numeric,
  weighed_items jsonb
);

alter table public.shipment_operations add primary key (shipment_id);

alter table public.shipment_operations enable row level security;

create table if not exists public.shipment_photos (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  shipment_id uuid NOT NULL,
  category_code text NOT NULL,
  object_path text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz
);

alter table public.shipment_photos add primary key (id);

alter table public.shipment_photos enable row level security;

create table if not exists public.shipment_rejected_dispositions (
  shipment_id uuid NOT NULL,
  user_id uuid NOT NULL,
  decision text NOT NULL,
  approved_kg numeric NOT NULL,
  rejected_kg numeric NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  return_scope text NOT NULL DEFAULT 'rejected'::text
);

alter table public.shipment_rejected_dispositions add primary key (shipment_id);

alter table public.shipment_rejected_dispositions enable row level security;

create table if not exists public.shipment_requests (
  user_id uuid NOT NULL,
  request_id uuid NOT NULL,
  payload jsonb NOT NULL,
  shipment_id uuid
);

alter table public.shipment_requests add primary key (user_id, request_id);

alter table public.shipment_requests enable row level security;

create table if not exists public.shipments (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL DEFAULT auth.uid(),
  address_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  women_kg numeric NOT NULL DEFAULT 0,
  men_kg numeric NOT NULL DEFAULT 0,
  children_kg numeric NOT NULL DEFAULT 0,
  mixed_kg numeric NOT NULL DEFAULT 0,
  payment_method text NOT NULL,
  cancelled boolean NOT NULL DEFAULT false,
  women_price numeric NOT NULL DEFAULT 125,
  men_price numeric NOT NULL DEFAULT 125,
  children_price numeric NOT NULL DEFAULT 120,
  mixed_price numeric NOT NULL DEFAULT 150,
  bonus_amount numeric NOT NULL DEFAULT 0,
  payment_label text NOT NULL,
  category_labels jsonb NOT NULL DEFAULT '{"men": "Erkek giyim", "mixed": "Karışık tekstil", "women": "Kadın giyim", "children": "Çocuk giyim"}'::jsonb,
  extra_items_total numeric NOT NULL DEFAULT 0,
  extra_items_kg numeric NOT NULL DEFAULT 0
);

alter table public.shipments add primary key (id);

alter table public.shipments enable row level security;

create table if not exists public.star_memberships (
  user_id uuid NOT NULL,
  enabled boolean NOT NULL DEFAULT true,
  expires_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now()
);

alter table public.star_memberships add primary key (user_id);

alter table public.star_memberships enable row level security;

create table if not exists public.star_reward_balances (
  user_id uuid NOT NULL,
  stars integer NOT NULL DEFAULT 0,
  consecutive_high_fire integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

alter table public.star_reward_balances add primary key (user_id);

alter table public.star_reward_balances enable row level security;

create table if not exists public.star_reward_events (
  id bigint NOT NULL,
  shipment_id uuid NOT NULL,
  user_id uuid NOT NULL,
  gross_kg numeric NOT NULL,
  fire_kg numeric NOT NULL,
  fire_percentage numeric NOT NULL,
  stars_delta integer NOT NULL,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

alter table public.star_reward_events add primary key (id);

alter table public.star_reward_events enable row level security;


-- Unique/non-pkey indexler
CREATE UNIQUE INDEX IF NOT EXISTS one_pending_suspension_request_per_user ON public.account_suspension_requests USING btree (user_id) WHERE (status = ANY (ARRAY['submitted'::text, 'under_review'::text]));
CREATE UNIQUE INDEX IF NOT EXISTS addresses_id_user_id_key ON public.addresses USING btree (id, user_id);
CREATE INDEX IF NOT EXISTS addresses_user_id_idx ON public.addresses USING btree (user_id);
CREATE INDEX IF NOT EXISTS app_issue_reports_status_created_idx ON public.app_issue_reports USING btree (status, created_at DESC);
CREATE INDEX IF NOT EXISTS app_issue_reports_user_created_idx ON public.app_issue_reports USING btree (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS business_finance_entries_date_idx ON public.business_finance_entries USING btree (entry_date DESC);
CREATE INDEX IF NOT EXISTS business_finance_entries_type_idx ON public.business_finance_entries USING btree (entry_type, entry_date DESC);
CREATE UNIQUE INDEX IF NOT EXISTS business_staff_username_unique ON public.business_staff USING btree (username) WHERE (username IS NOT NULL);
CREATE INDEX IF NOT EXISTS callback_requests_status_due_idx ON public.callback_requests USING btree (status, due_at);
CREATE INDEX IF NOT EXISTS callback_requests_user_created_idx ON public.callback_requests USING btree (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS shipment_items_category_code_idx ON public.shipment_items USING btree (category_code);
CREATE UNIQUE INDEX IF NOT EXISTS shipment_items_shipment_id_category_code_key ON public.shipment_items USING btree (shipment_id, category_code);
CREATE INDEX IF NOT EXISTS shipment_photos_category_code_idx ON public.shipment_photos USING btree (category_code);
CREATE UNIQUE INDEX IF NOT EXISTS shipment_photos_object_path_key ON public.shipment_photos USING btree (object_path);
CREATE INDEX IF NOT EXISTS shipment_photos_shipment_id_idx ON public.shipment_photos USING btree (shipment_id);
CREATE INDEX IF NOT EXISTS shipment_requests_shipment_id_idx ON public.shipment_requests USING btree (shipment_id) WHERE (shipment_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS shipments_address_id_user_id_idx ON public.shipments USING btree (address_id, user_id);
CREATE INDEX IF NOT EXISTS shipments_payment_method_idx ON public.shipments USING btree (payment_method);
CREATE INDEX IF NOT EXISTS shipments_user_id_idx ON public.shipments USING btree (user_id);
CREATE UNIQUE INDEX IF NOT EXISTS star_reward_events_shipment_id_key ON public.star_reward_events USING btree (shipment_id);

-- Tablo yetkileri (prod BLOK 6)
grant SELECT on public.app_content to anon;
grant SELECT on public.business_settings to anon;
grant SELECT on public.clothing_categories to anon;
grant SELECT on public.payment_methods to anon;
grant DELETE on public.account_suspension_requests to authenticated;
grant INSERT on public.account_suspension_requests to authenticated;
grant REFERENCES on public.account_suspension_requests to authenticated;
grant SELECT on public.account_suspension_requests to authenticated;
grant TRIGGER on public.account_suspension_requests to authenticated;
grant TRUNCATE on public.account_suspension_requests to authenticated;
grant DELETE on public.account_suspensions to authenticated;
grant INSERT on public.account_suspensions to authenticated;
grant REFERENCES on public.account_suspensions to authenticated;
grant SELECT on public.account_suspensions to authenticated;
grant TRIGGER on public.account_suspensions to authenticated;
grant TRUNCATE on public.account_suspensions to authenticated;
grant UPDATE on public.account_suspensions to authenticated;
grant INSERT on public.addresses to authenticated;
grant SELECT on public.addresses to authenticated;
grant UPDATE on public.addresses to authenticated;
grant SELECT on public.app_content to authenticated;
grant UPDATE on public.app_content to authenticated;
grant INSERT on public.app_issue_reports to authenticated;
grant SELECT on public.app_issue_reports to authenticated;
grant INSERT on public.bank_recipients to authenticated;
grant SELECT on public.bank_recipients to authenticated;
grant UPDATE on public.bank_recipients to authenticated;
grant SELECT on public.business_admins to authenticated;
grant DELETE on public.business_finance_entries to authenticated;
grant INSERT on public.business_finance_entries to authenticated;
grant SELECT on public.business_finance_entries to authenticated;
grant UPDATE on public.business_finance_entries to authenticated;
grant SELECT on public.business_settings to authenticated;
grant UPDATE on public.business_settings to authenticated;
grant SELECT on public.business_staff to authenticated;
grant DELETE on public.callback_requests to authenticated;
grant INSERT on public.callback_requests to authenticated;
grant REFERENCES on public.callback_requests to authenticated;
grant SELECT on public.callback_requests to authenticated;
grant TRIGGER on public.callback_requests to authenticated;
grant TRUNCATE on public.callback_requests to authenticated;
grant UPDATE on public.callback_requests to authenticated;
grant INSERT on public.clothing_categories to authenticated;
grant SELECT on public.clothing_categories to authenticated;
grant UPDATE on public.clothing_categories to authenticated;
grant DELETE on public.payment_issue_reports to authenticated;
grant INSERT on public.payment_issue_reports to authenticated;
grant REFERENCES on public.payment_issue_reports to authenticated;
grant SELECT on public.payment_issue_reports to authenticated;
grant TRIGGER on public.payment_issue_reports to authenticated;
grant TRUNCATE on public.payment_issue_reports to authenticated;
grant INSERT on public.payment_methods to authenticated;
grant SELECT on public.payment_methods to authenticated;
grant UPDATE on public.payment_methods to authenticated;
grant INSERT on public.profiles to authenticated;
grant SELECT on public.profiles to authenticated;
grant UPDATE on public.profiles to authenticated;
grant SELECT on public.settings_audit to authenticated;
grant DELETE on public.shipment_archive to authenticated;
grant INSERT on public.shipment_archive to authenticated;
grant SELECT on public.shipment_archive to authenticated;
grant SELECT on public.shipment_bank_recipients to authenticated;
grant SELECT on public.shipment_items to authenticated;
grant INSERT on public.shipment_operations to authenticated;
grant SELECT on public.shipment_operations to authenticated;
grant UPDATE on public.shipment_operations to authenticated;
grant SELECT on public.shipment_photos to authenticated;
grant SELECT on public.shipment_rejected_dispositions to authenticated;
grant SELECT on public.shipments to authenticated;
grant INSERT on public.star_memberships to authenticated;
grant SELECT on public.star_memberships to authenticated;
grant UPDATE on public.star_memberships to authenticated;
grant DELETE on public.star_reward_balances to authenticated;
grant INSERT on public.star_reward_balances to authenticated;
grant REFERENCES on public.star_reward_balances to authenticated;
grant SELECT on public.star_reward_balances to authenticated;
grant TRIGGER on public.star_reward_balances to authenticated;
grant TRUNCATE on public.star_reward_balances to authenticated;
grant UPDATE on public.star_reward_balances to authenticated;
grant DELETE on public.star_reward_events to authenticated;
grant INSERT on public.star_reward_events to authenticated;
grant REFERENCES on public.star_reward_events to authenticated;
grant SELECT on public.star_reward_events to authenticated;
grant TRIGGER on public.star_reward_events to authenticated;
grant TRUNCATE on public.star_reward_events to authenticated;
grant UPDATE on public.star_reward_events to authenticated;
