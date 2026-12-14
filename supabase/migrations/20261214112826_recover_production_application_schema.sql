-- CADIR-OUTLET application schema captured from the production catalog.
-- Fresh Supabase PostgreSQL 17 databases only. Existing deployments retain their migration history.
-- Contains schema and private bucket configuration. Auth, Storage objects and application rows are excluded.
DO $bootstrap$
BEGIN
  IF pg_catalog.to_regclass('public.business_settings') IS NOT NULL
     OR pg_catalog.to_regclass('public.profiles') IS NOT NULL
     OR pg_catalog.to_regclass('public.shipments') IS NOT NULL
     OR pg_catalog.to_regclass('private.photo_cleanup_audit') IS NOT NULL THEN
    RAISE EXCEPTION 'CADIR bootstrap is only for an empty local database';
  END IF;

  IF pg_catalog.to_regclass('supabase_migrations.schema_migrations') IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM supabase_migrations.schema_migrations) THEN
      RAISE EXCEPTION 'CADIR bootstrap refuses an existing migration history';
    END IF;
  END IF;
END
$bootstrap$;

SET search_path = public, extensions;
SET check_function_bodies = off;


-- Application schemas and extension dependencies
CREATE SCHEMA IF NOT EXISTS private;
ALTER SCHEMA private OWNER TO "postgres";
ALTER SCHEMA public OWNER TO "pg_database_owner";

-- Standalone sequences

-- Tables, columns, constraints and indexes
CREATE TABLE private.photo_cleanup_audit (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME private.photo_cleanup_audit_id_seq INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE) NOT NULL,
  "object_path" text NOT NULL,
  "reason" text NOT NULL,
  "outcome" text NOT NULL,
  "attempted_at" timestamp with time zone DEFAULT now() NOT NULL,
  "error_code" text
);
CREATE TABLE private.photo_retention_checks (
  "checked_at" timestamp with time zone DEFAULT now() NOT NULL,
  "eligible_in_batch" integer NOT NULL,
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME private.photo_retention_checks_id_seq INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE) NOT NULL
);
CREATE TABLE public.account_suspension_requests (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid NOT NULL,
  "message" text NOT NULL,
  "status" text DEFAULT 'submitted'::text NOT NULL,
  "admin_note" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "reviewed_at" timestamp with time zone,
  "reviewed_by" uuid
);
CREATE TABLE public.account_suspensions (
  "user_id" uuid NOT NULL,
  "active" boolean DEFAULT true NOT NULL,
  "reason" text DEFAULT 'Ardışık iki reddedilen gönderi'::text NOT NULL,
  "suspended_at" timestamp with time zone DEFAULT now() NOT NULL,
  "lifted_at" timestamp with time zone,
  "lifted_by" uuid
);
CREATE TABLE public.addresses (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid DEFAULT auth.uid() NOT NULL,
  "label" text NOT NULL,
  "city" text NOT NULL,
  "district" text NOT NULL,
  "address" text NOT NULL
);
CREATE TABLE public.admin_action_audit (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME public.admin_action_audit_id_seq INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE) NOT NULL,
  "occurred_at" timestamp with time zone DEFAULT now() NOT NULL,
  "actor" uuid,
  "source_table" text NOT NULL,
  "record_id" text NOT NULL,
  "action" text NOT NULL,
  "changed_fields" text[] DEFAULT '{}'::text[] NOT NULL
);
CREATE TABLE public.app_content (
  "id" boolean DEFAULT true NOT NULL,
  "eyebrow" text DEFAULT 'YENİDEN HAYAT BULSUN'::text NOT NULL,
  "headline" text DEFAULT 'Her Kıyafetin Bir Değeri Var.'::text NOT NULL,
  "description" text DEFAULT 'Kullanmadığın kıyafetleri gönder, ödemeni al.'::text NOT NULL,
  "contact_email" text,
  "contact_phone" text,
  "announcement" text DEFAULT ''::text NOT NULL,
  "maintenance_mode" boolean DEFAULT false NOT NULL,
  "maintenance_message" text DEFAULT 'Şu anda bakım çalışması yapıyoruz.'::text NOT NULL,
  "brand_primary" text DEFAULT '#12382b'::text NOT NULL,
  "brand_accent" text DEFAULT '#d4af37'::text NOT NULL,
  "logo_url" text,
  "shipping_provider" text DEFAULT 'PTT Kargo'::text NOT NULL,
  "shipping_fee" numeric(10,2) DEFAULT 0 NOT NULL,
  "shipping_conditions" text DEFAULT ''::text NOT NULL,
  "privacy_text" text DEFAULT ''::text NOT NULL,
  "terms_text" text DEFAULT ''::text NOT NULL,
  "kvkk_text" text DEFAULT ''::text NOT NULL,
  "star_member_info_title" text DEFAULT 'Yıldız Üye nedir?'::text NOT NULL,
  "star_member_info_text" text DEFAULT 'Yıldız Üyelik, onaylanan gönderilerinizle yıldız biriktirmenizi ve üyelik durumunuzu takip etmenizi sağlayan programdır. Her yıldız için gereken onaylı gönderi sayısı uygulamadaki ilerleme çubuğunda gösterilir. Üyelik aktif olduğunda durumunuz ve varsa bitiş tarihi burada görünür.'::text NOT NULL,
  "signup_contract_text" text DEFAULT ''::text NOT NULL
);
CREATE TABLE public.app_issue_reports (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid NOT NULL,
  "category" text NOT NULL,
  "description" text NOT NULL,
  "app_page" text DEFAULT 'unknown'::text NOT NULL,
  "device_info" text,
  "status" text DEFAULT 'open'::text NOT NULL,
  "admin_note" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "resolved_at" timestamp with time zone
);
CREATE TABLE public.bank_recipients (
  "user_id" uuid DEFAULT auth.uid() NOT NULL,
  "account_holder" text NOT NULL,
  "iban" text NOT NULL
);
CREATE TABLE public.business_admins (
  "user_id" uuid NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.business_finance_entries (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "entry_type" text NOT NULL,
  "description" text NOT NULL,
  "supplier" text,
  "quantity" numeric(14,3) DEFAULT 0 NOT NULL,
  "unit" text DEFAULT 'adet'::text NOT NULL,
  "unit_cost" numeric(14,2) DEFAULT 0 NOT NULL,
  "total_amount" numeric(14,2) NOT NULL,
  "paid_amount" numeric(14,2) DEFAULT 0 NOT NULL,
  "payment_method" text,
  "entry_date" date DEFAULT ((now() AT TIME ZONE 'Europe/Istanbul'::text))::date NOT NULL,
  "notes" text,
  "created_by" uuid DEFAULT auth.uid() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.business_settings (
  "id" boolean DEFAULT true NOT NULL,
  "minimum_kg" numeric(8,2) DEFAULT 3 NOT NULL,
  "maximum_kg" numeric(8,2),
  "women_price" numeric(10,2) DEFAULT 125 NOT NULL,
  "men_price" numeric(10,2) DEFAULT 125 NOT NULL,
  "children_price" numeric(10,2) DEFAULT 120 NOT NULL,
  "mixed_price" numeric(10,2) DEFAULT 150 NOT NULL,
  "accepting_shipments" boolean DEFAULT true NOT NULL,
  "bim_bonus" numeric(10,2) DEFAULT 100 NOT NULL,
  "bim_bonus_enabled" boolean DEFAULT true NOT NULL,
  "bim_bonus_min_kg" numeric(8,2) DEFAULT 3 NOT NULL,
  "bim_bonus_start" timestamp with time zone,
  "bim_bonus_end" timestamp with time zone,
  "photo_retention_days" integer DEFAULT 7 NOT NULL,
  "star_shipments_per_star" integer DEFAULT 2 NOT NULL,
  "fire_percentage" numeric(5,2) DEFAULT 10 NOT NULL
);
CREATE TABLE public.business_staff (
  "user_id" uuid NOT NULL,
  "email" text NOT NULL,
  "permissions" text[] NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "username" text
);
CREATE TABLE public.callback_requests (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid NOT NULL,
  "phone" text NOT NULL,
  "note" text,
  "status" text DEFAULT 'pending'::text NOT NULL,
  "admin_note" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "due_at" timestamp with time zone DEFAULT (now() + '48:00:00'::interval) NOT NULL,
  "completed_at" timestamp with time zone,
  "handled_by" uuid
);
CREATE TABLE public.clothing_categories (
  "code" text NOT NULL,
  "label" text NOT NULL,
  "enabled" boolean DEFAULT true NOT NULL,
  "sort_order" integer NOT NULL,
  "unit_price" numeric(10,2) NOT NULL
);
CREATE TABLE public.payment_issue_reports (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid NOT NULL,
  "shipment_id" uuid NOT NULL,
  "message" text NOT NULL,
  "status" text DEFAULT 'open'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "resolved_at" timestamp with time zone,
  "photo_path" text
);
CREATE TABLE public.payment_methods (
  "code" text NOT NULL,
  "label" text NOT NULL,
  "enabled" boolean DEFAULT true NOT NULL,
  "sort_order" integer DEFAULT 0 NOT NULL
);
CREATE TABLE public.profiles (
  "user_id" uuid NOT NULL,
  "full_name" text NOT NULL,
  "phone" text
);
CREATE TABLE public.settings_audit (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME public.settings_audit_id_seq INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE) NOT NULL,
  "actor" uuid,
  "changed_at" timestamp with time zone DEFAULT now() NOT NULL,
  "old_values" jsonb NOT NULL,
  "new_values" jsonb NOT NULL
);
CREATE TABLE public.shipment_archive (
  "shipment_id" uuid NOT NULL,
  "archived_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.shipment_bank_recipients (
  "shipment_id" uuid NOT NULL,
  "account_holder" text NOT NULL,
  "iban" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.shipment_items (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "shipment_id" uuid NOT NULL,
  "category_code" text NOT NULL,
  "category_label" text NOT NULL,
  "weight_kg" numeric(8,2) NOT NULL,
  "unit_price" numeric(10,2) NOT NULL,
  "line_total" numeric GENERATED ALWAYS AS ((weight_kg * unit_price)) STORED
);
CREATE TABLE public.shipment_operations (
  "shipment_id" uuid NOT NULL,
  "stage" text DEFAULT 'pending'::text NOT NULL,
  "tracking_number" text,
  "actual_kg" numeric(10,2),
  "approved_amount" numeric(12,2),
  "payment_status" text DEFAULT 'pending'::text NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "actual_items" jsonb,
  "paid_at" timestamp with time zone,
  "photo_retention_hold" boolean DEFAULT false NOT NULL,
  "payment_reference" text,
  "payment_note" text,
  "gross_kg" numeric(10,2),
  "fire_kg" numeric(10,2),
  "fire_percentage" numeric(5,2),
  "weighed_items" jsonb
);
CREATE TABLE public.shipment_photos (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "shipment_id" uuid NOT NULL,
  "category_code" text NOT NULL,
  "object_path" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "deleted_at" timestamp with time zone
);
CREATE TABLE public.shipment_rejected_dispositions (
  "shipment_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "decision" text NOT NULL,
  "approved_kg" numeric(10,2) NOT NULL,
  "rejected_kg" numeric(10,2) NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "return_scope" text DEFAULT 'rejected'::text NOT NULL
);
CREATE TABLE public.shipment_requests (
  "user_id" uuid NOT NULL,
  "request_id" uuid NOT NULL,
  "payload" jsonb NOT NULL,
  "shipment_id" uuid
);
CREATE TABLE public.shipments (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid DEFAULT auth.uid() NOT NULL,
  "address_id" uuid,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "women_kg" numeric(8,2) DEFAULT 0 NOT NULL,
  "men_kg" numeric(8,2) DEFAULT 0 NOT NULL,
  "children_kg" numeric(8,2) DEFAULT 0 NOT NULL,
  "mixed_kg" numeric(8,2) DEFAULT 0 NOT NULL,
  "payment_method" text NOT NULL,
  "cancelled" boolean DEFAULT false NOT NULL,
  "women_price" numeric(10,2) DEFAULT 125 NOT NULL,
  "men_price" numeric(10,2) DEFAULT 125 NOT NULL,
  "children_price" numeric(10,2) DEFAULT 120 NOT NULL,
  "mixed_price" numeric(10,2) DEFAULT 150 NOT NULL,
  "bonus_amount" numeric(10,2) DEFAULT 0 NOT NULL,
  "payment_label" text NOT NULL,
  "category_labels" jsonb DEFAULT '{"men": "Erkek giyim", "mixed": "Karışık tekstil", "women": "Kadın giyim", "children": "Çocuk giyim"}'::jsonb NOT NULL,
  "extra_items_total" numeric DEFAULT 0 NOT NULL,
  "extra_items_kg" numeric DEFAULT 0 NOT NULL,
  "estimated_total" numeric GENERATED ALWAYS AS (((((((women_kg * women_price) + (men_kg * men_price)) + (children_kg * children_price)) + (mixed_kg * mixed_price)) + extra_items_total) + bonus_amount)) STORED,
  "bonus_min_kg_snapshot" numeric
);
CREATE TABLE public.star_memberships (
  "user_id" uuid NOT NULL,
  "enabled" boolean DEFAULT true NOT NULL,
  "expires_at" timestamp with time zone,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.star_reward_balances (
  "user_id" uuid NOT NULL,
  "stars" integer DEFAULT 0 NOT NULL,
  "consecutive_high_fire" integer DEFAULT 0 NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
CREATE TABLE public.star_reward_events (
  "id" bigint GENERATED ALWAYS AS IDENTITY (SEQUENCE NAME public.star_reward_events_id_seq INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE) NOT NULL,
  "shipment_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "gross_kg" numeric NOT NULL,
  "fire_kg" numeric NOT NULL,
  "fire_percentage" numeric NOT NULL,
  "stars_delta" integer NOT NULL,
  "reason" text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE ONLY private.photo_cleanup_audit ADD CONSTRAINT "photo_cleanup_audit_outcome_check" CHECK ((outcome = ANY (ARRAY['deleted'::text, 'failed'::text, 'skipped'::text])));
ALTER TABLE ONLY private.photo_cleanup_audit ADD CONSTRAINT "photo_cleanup_audit_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY private.photo_cleanup_audit ADD CONSTRAINT "photo_cleanup_audit_reason_check" CHECK ((reason = ANY (ARRAY['paid_retention'::text, 'abandoned_upload'::text])));
ALTER TABLE ONLY private.photo_retention_checks ADD CONSTRAINT "photo_retention_checks_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.account_suspension_requests ADD CONSTRAINT "account_suspension_requests_message_check" CHECK (((char_length(TRIM(BOTH FROM message)) >= 10) AND (char_length(TRIM(BOTH FROM message)) <= 1500)));
ALTER TABLE ONLY public.account_suspension_requests ADD CONSTRAINT "account_suspension_requests_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.account_suspension_requests ADD CONSTRAINT "account_suspension_requests_status_check" CHECK ((status = ANY (ARRAY['submitted'::text, 'under_review'::text, 'approved'::text, 'rejected'::text])));
ALTER TABLE ONLY public.account_suspensions ADD CONSTRAINT "account_suspensions_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.addresses ADD CONSTRAINT "addresses_address_check" CHECK (((char_length(address) >= 1) AND (char_length(address) <= 500)));
ALTER TABLE ONLY public.addresses ADD CONSTRAINT "addresses_id_user_id_key" UNIQUE (id, user_id);
ALTER TABLE ONLY public.addresses ADD CONSTRAINT "addresses_label_check" CHECK (((char_length(label) >= 1) AND (char_length(label) <= 80)));
ALTER TABLE ONLY public.addresses ADD CONSTRAINT "addresses_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.admin_action_audit ADD CONSTRAINT "admin_action_audit_action_check" CHECK ((action = ANY (ARRAY['INSERT'::text, 'UPDATE'::text])));
ALTER TABLE ONLY public.admin_action_audit ADD CONSTRAINT "admin_action_audit_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_announcement_check" CHECK ((char_length(announcement) <= 2000));
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_brand_accent_check" CHECK ((brand_accent ~ '^#[0-9A-Fa-f]{6}$'::text));
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_brand_primary_check" CHECK ((brand_primary ~ '^#[0-9A-Fa-f]{6}$'::text));
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_description_check" CHECK ((char_length(description) <= 1000));
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_headline_check" CHECK ((char_length(headline) <= 160));
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_id_check" CHECK (id);
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_logo_url_check" CHECK (((logo_url IS NULL) OR ((logo_url ~ '^https://'::text) AND (char_length(logo_url) <= 2048))));
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.app_content ADD CONSTRAINT "app_content_shipping_fee_check" CHECK ((shipping_fee >= (0)::numeric));
ALTER TABLE ONLY public.app_issue_reports ADD CONSTRAINT "app_issue_reports_category_check" CHECK ((category = ANY (ARRAY['technical'::text, 'account'::text, 'shipment'::text, 'payment'::text, 'photo_upload'::text, 'other'::text])));
ALTER TABLE ONLY public.app_issue_reports ADD CONSTRAINT "app_issue_reports_description_check" CHECK (((char_length(TRIM(BOTH FROM description)) >= 10) AND (char_length(TRIM(BOTH FROM description)) <= 2000)));
ALTER TABLE ONLY public.app_issue_reports ADD CONSTRAINT "app_issue_reports_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.app_issue_reports ADD CONSTRAINT "app_issue_reports_status_check" CHECK ((status = ANY (ARRAY['open'::text, 'resolved'::text])));
ALTER TABLE ONLY public.bank_recipients ADD CONSTRAINT "bank_recipients_account_holder_check" CHECK (((char_length(TRIM(BOTH FROM account_holder)) >= 2) AND (char_length(TRIM(BOTH FROM account_holder)) <= 150)));
ALTER TABLE ONLY public.bank_recipients ADD CONSTRAINT "bank_recipients_iban_check" CHECK ((iban ~ '^TR[0-9]{24}$'::text));
ALTER TABLE ONLY public.bank_recipients ADD CONSTRAINT "bank_recipients_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.bank_recipients ADD CONSTRAINT "iban_checksum" CHECK ((mod((((SUBSTRING(iban FROM 5) || '2927'::text) || SUBSTRING(iban FROM 3 FOR 2)))::numeric, (97)::numeric) = (1)::numeric));
ALTER TABLE ONLY public.business_admins ADD CONSTRAINT "business_admins_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_check" CHECK (((paid_amount >= (0)::numeric) AND (paid_amount <= total_amount)));
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_description_check" CHECK (((length(btrim(description)) >= 2) AND (length(btrim(description)) <= 240)));
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_entry_type_check" CHECK ((entry_type = ANY (ARRAY['purchase'::text, 'expense'::text])));
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_quantity_check" CHECK ((quantity >= (0)::numeric));
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_total_amount_check" CHECK ((total_amount >= (0)::numeric));
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_unit_check" CHECK (((length(unit) >= 1) AND (length(unit) <= 24)));
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_unit_cost_check" CHECK ((unit_cost >= (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_bim_bonus_check" CHECK ((bim_bonus >= (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_bim_bonus_min_kg_check" CHECK ((bim_bonus_min_kg >= (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_check" CHECK ((maximum_kg >= minimum_kg));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_check1" CHECK (((bim_bonus_end IS NULL) OR (bim_bonus_start IS NULL) OR (bim_bonus_end > bim_bonus_start)));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_children_price_check" CHECK ((children_price >= (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_fire_percentage_check" CHECK (((fire_percentage >= (0)::numeric) AND (fire_percentage <= (100)::numeric)));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_id_check" CHECK (id);
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_men_price_check" CHECK ((men_price >= (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_minimum_kg_check" CHECK ((minimum_kg > (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_mixed_price_check" CHECK ((mixed_price >= (0)::numeric));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_photo_retention_days_check" CHECK (((photo_retention_days >= 0) AND (photo_retention_days <= 365)));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_star_shipments_per_star_check" CHECK (((star_shipments_per_star >= 1) AND (star_shipments_per_star <= 100)));
ALTER TABLE ONLY public.business_settings ADD CONSTRAINT "business_settings_women_price_check" CHECK ((women_price >= (0)::numeric));
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_permissions_check" CHECK ((permissions <@ ARRAY['reports'::text, 'shipments'::text, 'customers'::text, 'memberships'::text, 'catalog'::text, 'payments'::text, 'settings'::text, 'branding'::text]));
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_permissions_no_null" CHECK ((array_position(permissions, NULL::text) IS NULL));
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_permissions_nonempty" CHECK ((cardinality(permissions) > 0));
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_username_format" CHECK (((username IS NULL) OR (username ~ '^[a-z0-9][a-z0-9._-]{2,31}$'::text)));
ALTER TABLE ONLY public.callback_requests ADD CONSTRAINT "callback_requests_note_check" CHECK (((note IS NULL) OR (char_length(note) <= 1000)));
ALTER TABLE ONLY public.callback_requests ADD CONSTRAINT "callback_requests_phone_check" CHECK (((char_length(TRIM(BOTH FROM phone)) >= 7) AND (char_length(TRIM(BOTH FROM phone)) <= 30)));
ALTER TABLE ONLY public.callback_requests ADD CONSTRAINT "callback_requests_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.callback_requests ADD CONSTRAINT "callback_requests_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'in_progress'::text, 'completed'::text])));
ALTER TABLE ONLY public.clothing_categories ADD CONSTRAINT "category_code_format" CHECK ((code ~ '^[a-z][a-z0-9_-]{0,63}$'::text));
ALTER TABLE ONLY public.clothing_categories ADD CONSTRAINT "clothing_categories_label_check" CHECK (((char_length(label) >= 1) AND (char_length(label) <= 120)));
ALTER TABLE ONLY public.clothing_categories ADD CONSTRAINT "clothing_categories_pkey" PRIMARY KEY (code);
ALTER TABLE ONLY public.clothing_categories ADD CONSTRAINT "clothing_categories_unit_price_check" CHECK ((unit_price >= (0)::numeric));
ALTER TABLE ONLY public.payment_issue_reports ADD CONSTRAINT "payment_issue_reports_message_check" CHECK (((char_length(TRIM(BOTH FROM message)) >= 5) AND (char_length(TRIM(BOTH FROM message)) <= 1000)));
ALTER TABLE ONLY public.payment_issue_reports ADD CONSTRAINT "payment_issue_reports_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.payment_issue_reports ADD CONSTRAINT "payment_issue_reports_status_check" CHECK ((status = ANY (ARRAY['open'::text, 'resolved'::text])));
ALTER TABLE ONLY public.payment_methods ADD CONSTRAINT "payment_code_length" CHECK (((char_length(code) >= 1) AND (char_length(code) <= 120)));
ALTER TABLE ONLY public.payment_methods ADD CONSTRAINT "payment_methods_label_check" CHECK (((char_length(label) >= 1) AND (char_length(label) <= 120)));
ALTER TABLE ONLY public.payment_methods ADD CONSTRAINT "payment_methods_pkey" PRIMARY KEY (code);
ALTER TABLE ONLY public.profiles ADD CONSTRAINT "profiles_full_name_check" CHECK (((char_length(full_name) >= 1) AND (char_length(full_name) <= 120)));
ALTER TABLE ONLY public.profiles ADD CONSTRAINT "profiles_phone_check" CHECK ((char_length(phone) <= 30));
ALTER TABLE ONLY public.profiles ADD CONSTRAINT "profiles_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.settings_audit ADD CONSTRAINT "settings_audit_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.shipment_archive ADD CONSTRAINT "shipment_archive_pkey" PRIMARY KEY (shipment_id);
ALTER TABLE ONLY public.shipment_bank_recipients ADD CONSTRAINT "shipment_bank_recipients_pkey" PRIMARY KEY (shipment_id);
ALTER TABLE ONLY public.shipment_items ADD CONSTRAINT "shipment_items_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.shipment_items ADD CONSTRAINT "shipment_items_shipment_id_category_code_key" UNIQUE (shipment_id, category_code);
ALTER TABLE ONLY public.shipment_items ADD CONSTRAINT "shipment_items_unit_price_check" CHECK ((unit_price >= (0)::numeric));
ALTER TABLE ONLY public.shipment_items ADD CONSTRAINT "shipment_items_weight_kg_check" CHECK ((weight_kg > (0)::numeric));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "completed_requires_paid" CHECK (((stage <> 'completed'::text) OR (payment_status = 'paid'::text)));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "paid_requires_valid_stage" CHECK (((payment_status <> 'paid'::text) OR (stage = ANY (ARRAY['weighed'::text, 'completed'::text]))));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_actual_items_check" CHECK (((actual_items IS NULL) OR (jsonb_typeof(actual_items) = 'object'::text)));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_actual_kg_check" CHECK ((actual_kg >= (0)::numeric));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_approved_amount_check" CHECK ((approved_amount >= (0)::numeric));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_check" CHECK (((payment_status <> 'paid'::text) OR ((approved_amount IS NOT NULL) AND (actual_kg IS NOT NULL))));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_payment_note_check" CHECK ((char_length(payment_note) <= 500));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_payment_reference_check" CHECK ((char_length(payment_reference) <= 150));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_payment_status_check" CHECK ((payment_status = ANY (ARRAY['pending'::text, 'paid'::text])));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_pkey" PRIMARY KEY (shipment_id);
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_stage_check" CHECK ((stage = ANY (ARRAY['pending'::text, 'in_transit'::text, 'received'::text, 'weighed'::text, 'completed'::text, 'rejected'::text])));
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_tracking_number_check" CHECK ((length(tracking_number) <= 120));
ALTER TABLE ONLY public.shipment_photos ADD CONSTRAINT "shipment_photos_object_path_key" UNIQUE (object_path);
ALTER TABLE ONLY public.shipment_photos ADD CONSTRAINT "shipment_photos_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_approved_kg_check" CHECK ((approved_kg >= (0)::numeric));
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_decision_check" CHECK ((decision = ANY (ARRAY['return'::text, 'waive'::text])));
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_pkey" PRIMARY KEY (shipment_id);
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_rejected_kg_check" CHECK ((rejected_kg > (0)::numeric));
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_return_scope_check" CHECK ((return_scope = ANY (ARRAY['rejected'::text, 'all'::text])));
ALTER TABLE ONLY public.shipment_requests ADD CONSTRAINT "shipment_requests_pkey" PRIMARY KEY (user_id, request_id);
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_bonus_amount_check" CHECK ((bonus_amount >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_bonus_min_kg_snapshot_check" CHECK ((bonus_min_kg_snapshot >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_children_kg_check" CHECK ((children_kg >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_extra_items_kg_check" CHECK ((extra_items_kg >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_extra_items_total_check" CHECK ((extra_items_total >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_men_kg_check" CHECK ((men_kg >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_mixed_kg_check" CHECK ((mixed_kg >= (0)::numeric));
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_women_kg_check" CHECK ((women_kg >= (0)::numeric));
ALTER TABLE ONLY public.star_memberships ADD CONSTRAINT "star_memberships_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.star_reward_balances ADD CONSTRAINT "star_reward_balances_consecutive_high_fire_check" CHECK (((consecutive_high_fire >= 0) AND (consecutive_high_fire <= 1)));
ALTER TABLE ONLY public.star_reward_balances ADD CONSTRAINT "star_reward_balances_pkey" PRIMARY KEY (user_id);
ALTER TABLE ONLY public.star_reward_balances ADD CONSTRAINT "star_reward_balances_stars_check" CHECK ((stars >= 0));
ALTER TABLE ONLY public.star_reward_events ADD CONSTRAINT "star_reward_events_pkey" PRIMARY KEY (id);
ALTER TABLE ONLY public.star_reward_events ADD CONSTRAINT "star_reward_events_shipment_id_key" UNIQUE (shipment_id);
ALTER TABLE ONLY public.account_suspension_requests ADD CONSTRAINT "account_suspension_requests_reviewed_by_fkey" FOREIGN KEY (reviewed_by) REFERENCES auth.users(id);
ALTER TABLE ONLY public.account_suspension_requests ADD CONSTRAINT "account_suspension_requests_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.account_suspensions ADD CONSTRAINT "account_suspensions_lifted_by_fkey" FOREIGN KEY (lifted_by) REFERENCES auth.users(id);
ALTER TABLE ONLY public.account_suspensions ADD CONSTRAINT "account_suspensions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.addresses ADD CONSTRAINT "addresses_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.app_issue_reports ADD CONSTRAINT "app_issue_reports_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.bank_recipients ADD CONSTRAINT "bank_recipients_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id);
ALTER TABLE ONLY public.business_admins ADD CONSTRAINT "business_admins_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.business_finance_entries ADD CONSTRAINT "business_finance_entries_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id);
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE ONLY public.business_staff ADD CONSTRAINT "business_staff_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.callback_requests ADD CONSTRAINT "callback_requests_handled_by_fkey" FOREIGN KEY (handled_by) REFERENCES auth.users(id);
ALTER TABLE ONLY public.callback_requests ADD CONSTRAINT "callback_requests_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.payment_issue_reports ADD CONSTRAINT "payment_issue_reports_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.payment_issue_reports ADD CONSTRAINT "payment_issue_reports_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.profiles ADD CONSTRAINT "profiles_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.shipment_archive ADD CONSTRAINT "shipment_archive_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id);
ALTER TABLE ONLY public.shipment_bank_recipients ADD CONSTRAINT "shipment_bank_recipients_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id);
ALTER TABLE ONLY public.shipment_items ADD CONSTRAINT "shipment_items_category_code_fkey" FOREIGN KEY (category_code) REFERENCES clothing_categories(code);
ALTER TABLE ONLY public.shipment_items ADD CONSTRAINT "shipment_items_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.shipment_operations ADD CONSTRAINT "shipment_operations_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.shipment_photos ADD CONSTRAINT "shipment_photos_category_code_fkey" FOREIGN KEY (category_code) REFERENCES clothing_categories(code);
ALTER TABLE ONLY public.shipment_photos ADD CONSTRAINT "shipment_photos_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id);
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.shipment_rejected_dispositions ADD CONSTRAINT "shipment_rejected_dispositions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.shipment_requests ADD CONSTRAINT "shipment_requests_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id);
ALTER TABLE ONLY public.shipment_requests ADD CONSTRAINT "shipment_requests_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id);
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipment_payment_catalog_fk" FOREIGN KEY (payment_method) REFERENCES payment_methods(code);
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_address_id_user_id_fkey" FOREIGN KEY (address_id, user_id) REFERENCES addresses(id, user_id);
ALTER TABLE ONLY public.shipments ADD CONSTRAINT "shipments_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.star_memberships ADD CONSTRAINT "star_memberships_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.star_reward_balances ADD CONSTRAINT "star_reward_balances_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.star_reward_events ADD CONSTRAINT "star_reward_events_shipment_id_fkey" FOREIGN KEY (shipment_id) REFERENCES shipments(id) ON DELETE CASCADE;
ALTER TABLE ONLY public.star_reward_events ADD CONSTRAINT "star_reward_events_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
CREATE INDEX account_suspension_requests_reviewed_by_idx ON public.account_suspension_requests USING btree (reviewed_by);
CREATE UNIQUE INDEX one_pending_suspension_request_per_user ON public.account_suspension_requests USING btree (user_id) WHERE (status = ANY (ARRAY['submitted'::text, 'under_review'::text]));
CREATE INDEX account_suspensions_lifted_by_idx ON public.account_suspensions USING btree (lifted_by);
CREATE INDEX addresses_user_id_idx ON public.addresses USING btree (user_id);
CREATE INDEX app_issue_reports_status_created_idx ON public.app_issue_reports USING btree (status, created_at DESC);
CREATE INDEX app_issue_reports_user_created_idx ON public.app_issue_reports USING btree (user_id, created_at DESC);
CREATE INDEX business_finance_entries_created_by_idx ON public.business_finance_entries USING btree (created_by);
CREATE INDEX business_finance_entries_date_idx ON public.business_finance_entries USING btree (entry_date DESC);
CREATE INDEX business_finance_entries_type_idx ON public.business_finance_entries USING btree (entry_type, entry_date DESC);
CREATE INDEX business_staff_created_by_idx ON public.business_staff USING btree (created_by);
CREATE UNIQUE INDEX business_staff_username_unique ON public.business_staff USING btree (username) WHERE (username IS NOT NULL);
CREATE INDEX callback_requests_handled_by_idx ON public.callback_requests USING btree (handled_by);
CREATE INDEX callback_requests_status_due_idx ON public.callback_requests USING btree (status, due_at);
CREATE INDEX callback_requests_user_created_idx ON public.callback_requests USING btree (user_id, created_at DESC);
CREATE INDEX payment_issue_reports_shipment_id_idx ON public.payment_issue_reports USING btree (shipment_id);
CREATE INDEX payment_issue_reports_user_id_idx ON public.payment_issue_reports USING btree (user_id);
CREATE INDEX shipment_items_category_code_idx ON public.shipment_items USING btree (category_code);
CREATE INDEX shipment_photos_category_code_idx ON public.shipment_photos USING btree (category_code);
CREATE INDEX shipment_photos_shipment_id_idx ON public.shipment_photos USING btree (shipment_id);
CREATE INDEX shipment_rejected_dispositions_user_id_idx ON public.shipment_rejected_dispositions USING btree (user_id);
CREATE INDEX shipment_requests_shipment_id_idx ON public.shipment_requests USING btree (shipment_id) WHERE (shipment_id IS NOT NULL);
CREATE INDEX shipments_address_id_user_id_idx ON public.shipments USING btree (address_id, user_id);
CREATE INDEX shipments_payment_method_idx ON public.shipments USING btree (payment_method);
CREATE INDEX shipments_user_id_idx ON public.shipments USING btree (user_id);
CREATE INDEX star_reward_events_user_id_idx ON public.star_reward_events USING btree (user_id);

-- Functions, triggers and row-level security
CREATE OR REPLACE FUNCTION private.calculate_shipment_weighing_for_operation(p_shipment uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  s public.shipments%rowtype;
  r record;
  w numeric;
  total_gross numeric := 0;
  total_net numeric := 0;
  amount numeric := 0;
  bonus numeric := 0;
  n integer := 0;
  rate numeric := 10;
  net_items jsonb := '{}'::jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_business_staff_permission('shipments') THEN
    RAISE EXCEPTION 'Yetkisiz';
  END IF;

  SELECT * INTO STRICT s
  FROM public.shipments
  WHERE id = p_shipment AND NOT cancelled;

  IF NOT public.staff_can_view_shipment(p_shipment) THEN
    RAISE EXCEPTION 'Gönderiye erişim yetkiniz yok';
  END IF;

  IF s.bonus_min_kg_snapshot IS NULL THEN
    RAISE EXCEPTION 'Eski gönderi: kampanya koşulu doğrulanmalı';
  END IF;

  SELECT COALESCE(fire_percentage, 10) INTO rate
  FROM public.business_settings WHERE id = true;

  IF rate < 0 OR rate > 100 THEN
    RAISE EXCEPTION 'Geçersiz fire oranı';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'object' THEN
    RAISE EXCEPTION 'Geçersiz tartım';
  END IF;

  FOR r IN SELECT * FROM public.shipment_items WHERE shipment_id = p_shipment LOOP
    IF jsonb_typeof(p_items -> r.category_code) IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'Kategori ağırlığı gerekli';
    END IF;

    w := (p_items ->> r.category_code)::numeric;
    IF w < 0 OR w > 999999 OR w <> round(w, 2) THEN
      RAISE EXCEPTION 'Geçersiz ağırlık';
    END IF;

    total_gross := total_gross + greatest(w, r.weight_kg);
    total_net := total_net + w;
    amount := amount + w * r.unit_price;
    net_items := net_items || jsonb_build_object(r.category_code, w);
    n := n + 1;
  END LOOP;

  IF n = 0 OR n <> (SELECT count(*) FROM jsonb_object_keys(p_items)) OR total_gross <= 0 THEN
    RAISE EXCEPTION 'Geçersiz kategori veya toplam';
  END IF;

  IF total_net >= s.bonus_min_kg_snapshot THEN
    bonus := s.bonus_amount;
  END IF;

  RETURN jsonb_build_object(
    'gross_kg', round(total_gross, 2),
    'fire_kg', round(total_gross - total_net, 2),
    'fire_percentage', CASE WHEN total_gross > 0 THEN round((total_gross-total_net)*100/total_gross,2) ELSE 0 END,
    'actual_kg', round(total_net, 2),
    'actual_items', net_items,
    'weighed_items', p_items,
    'approved_amount', round(amount + bonus, 2),
    'bonus', bonus
  );
END;
$function$;
CREATE OR REPLACE FUNCTION private.capture_bank_recipient()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin if new.payment_method='Banka havalesi' then insert into public.shipment_bank_recipients(shipment_id,account_holder,iban) select new.id,b.account_holder,b.iban from public.bank_recipients b where b.user_id=new.user_id; if not found then raise exception 'Banka havalesi için hesap sahibi ve IBAN kaydı zorunludur.' using errcode='23514'; end if; end if; return new; end $function$;
CREATE OR REPLACE FUNCTION private.customer_can_read_paid_receipt(p_shipment_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select auth.uid() is not null
     and exists (
       select 1
       from public.shipments s
       join public.shipment_operations o on o.shipment_id = s.id
       where s.id::text = p_shipment_id
         and s.user_id = (select auth.uid())
         and o.payment_status = 'paid'
     );
$function$;
CREATE OR REPLACE FUNCTION private.guard_payment_reference()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin if tg_op='UPDATE' then if old.payment_status='paid' and (new.payment_reference is distinct from old.payment_reference or new.payment_note is distinct from old.payment_note) then raise exception 'Tamamlanmış ödeme referansı değiştirilemez.'; end if; end if; return new; end $function$;
CREATE OR REPLACE FUNCTION private.has_business_staff_permission(p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
 SELECT COALESCE(auth.uid() IS NOT NULL AND CASE
   WHEN private.is_business_admin_for_rejected_dispositions() THEN COALESCE(auth.jwt() ->> 'aal','')='aal2'
   ELSE EXISTS (SELECT 1 FROM public.business_staff s WHERE s.user_id=auth.uid() AND p_permission=ANY(s.permissions))
 END,false);
$function$;
CREATE OR REPLACE FUNCTION private.is_business_admin_for_rejected_dispositions()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$ SELECT auth.uid() IS NOT NULL AND EXISTS (SELECT 1 FROM public.business_admins b WHERE b.user_id = auth.uid()); $function$;
CREATE OR REPLACE FUNCTION private.staff_can_view_shipment(p_shipment_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
 SET row_security TO 'off'
AS $function$
BEGIN
 IF auth.uid() IS NULL OR NOT (private.has_business_staff_permission('reports') OR private.has_business_staff_permission('shipments') OR private.has_business_staff_permission('customers')) THEN RETURN false; END IF;
 RETURN EXISTS (SELECT 1 FROM public.shipments s WHERE s.id=p_shipment_id AND NOT COALESCE(s.cancelled,false)
   AND NOT EXISTS (SELECT 1 FROM public.shipment_operations o WHERE o.shipment_id=s.id AND o.stage IN ('completed','rejected')));
END;
$function$;
CREATE OR REPLACE FUNCTION public.abandoned_photo_candidates()
 RETURNS TABLE(object_path text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select o.name from storage.objects o where o.bucket_id='garment-photos' and o.created_at < now()-interval '48 hours' and not exists(select 1 from public.shipment_photos p where p.object_path=o.name) order by o.created_at,o.name limit 100 $function$;
CREATE OR REPLACE FUNCTION public.admin_customer_profile_count()
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_count bigint;
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions()
     AND NOT public.has_business_staff_permission('reports') THEN
    RAISE EXCEPTION 'Müşteri sayısını görüntüleme yetkisi gerekli.';
  END IF;
  IF public.is_business_admin_for_rejected_dispositions()
     AND COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Müşteri sayısı için yönetici doğrulaması gerekli.';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.profiles;

  RETURN v_count;
END;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_business_staff()
 RETURNS TABLE(user_id uuid, username text, permissions text[], created_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF NOT public.is_business_admin_for_rejected_dispositions() THEN
    RAISE EXCEPTION 'Personel yönetimi yalnızca tam yetkili yöneticilere açıktır.';
  END IF;
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RAISE EXCEPTION 'Personel yönetimi için doğrulama uygulamasıyla oturum açın.';
  END IF;

  RETURN QUERY
  SELECT s.user_id, COALESCE(s.username, s.email), s.permissions, s.created_at
  FROM public.business_staff s
  ORDER BY s.created_at DESC;
END;
$function$;
CREATE OR REPLACE FUNCTION public.admin_list_customer_names(p_user_ids uuid[] DEFAULT NULL::uuid[], p_search text DEFAULT NULL::text, p_limit integer DEFAULT 100)
 RETURNS TABLE(user_id uuid, full_name text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_is_admin boolean := public.is_business_admin_for_rejected_dispositions();
  v_has_customers boolean := public.has_business_staff_permission('customers');
  v_has_reports boolean := public.has_business_staff_permission('reports');
  v_has_shipments boolean := public.has_business_staff_permission('shipments');
BEGIN
  IF v_is_admin THEN
    IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
      RAISE EXCEPTION 'Müşteri adları için yönetici doğrulaması gerekli.';
    END IF;
  ELSIF v_has_customers THEN
    NULL;
  ELSIF (v_has_reports OR v_has_shipments)
    AND p_user_ids IS NOT NULL
    AND cardinality(p_user_ids) BETWEEN 1 AND 100
    AND NULLIF(btrim(p_search), '') IS NULL
    AND NOT EXISTS (
      SELECT 1
      FROM unnest(p_user_ids) AS requested(user_id)
      WHERE NOT EXISTS (
        SELECT 1
        FROM public.shipments s
        WHERE s.user_id = requested.user_id
          AND public.staff_can_view_shipment(s.id)
      )
    ) THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'Müşteri adlarını görüntüleme yetkisi gerekli.';
  END IF;

  RETURN QUERY
  SELECT p.user_id, p.full_name::text
  FROM public.profiles p
  WHERE (p_user_ids IS NULL OR p.user_id = ANY(p_user_ids))
    AND (
      NULLIF(btrim(p_search), '') IS NULL
      OR (v_is_admin OR v_has_customers)
        AND p.full_name ILIKE '%' || btrim(p_search) || '%'
    )
  ORDER BY p.full_name NULLS LAST
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 500);
END;
$function$;
CREATE OR REPLACE FUNCTION public.admin_photo_storage_usage()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare result jsonb; begin if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins where user_id=auth.uid()) then raise exception 'Yetkisiz'; end if; select jsonb_build_object('files',count(*),'bytes',coalesce(sum(case when metadata->>'size' ~ '^[0-9]+$' then (metadata->>'size')::numeric else 0 end),0)) into result from storage.objects where bucket_id='garment-photos'; return result; end $function$;
CREATE OR REPLACE FUNCTION public.admin_shipment_operations()
 RETURNS SETOF shipment_operations
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is null
     or (auth.jwt() ->> 'aal') is distinct from 'aal2'
     or not public.is_business_admin_for_rejected_dispositions() then
    raise exception 'AAL2 business administrator access required' using errcode = '42501';
  end if;
  return query select o.* from public.shipment_operations o;
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_update_business_staff_permissions(p_user_id uuid, p_permissions text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_permissions text[];
  v_allowed_permissions text[] := ARRAY[
    'reports',
    'shipments',
    'customers',
    'memberships',
    'catalog',
    'payments',
    'settings',
    'branding'
  ]::text[];
begin
  if not public.is_business_admin_for_rejected_dispositions()
     or coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Personel yetkisini yalnızca AAL2 doğrulamalı tam yetkili yönetici değiştirebilir.';
  end if;

  if p_permissions is null
     or cardinality(p_permissions) = 0
     or array_position(p_permissions, null) is not null
     or not p_permissions <@ v_allowed_permissions then
    raise exception 'Geçersiz personel yetkisi seçimi.';
  end if;

  select coalesce(array_agg(distinct permission_name), '{}'::text[])
    into v_permissions
  from unnest(p_permissions) as permissions(permission_name);

  update public.business_staff
  set permissions = v_permissions
  where user_id = p_user_id;

  if not found then
    raise exception 'Personel kaydı bulunamadı.';
  end if;
end;
$function$;
CREATE OR REPLACE FUNCTION public.admin_upsert_shipment_operation(p_operation jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v public.shipment_operations;
  v_existing boolean;
  v_existing_payment_status text;
  v_resulting_payment_status text;
  v_payment_method text;
  v_key text;
  v_proof_path text;
  v_allowed constant text[] := array[
    'shipment_id','stage','tracking_number','actual_kg','approved_amount',
    'payment_status','actual_items','photo_retention_hold','payment_reference',
    'payment_note','gross_kg','fire_kg','fire_percentage','weighed_items'
  ];
begin
  if auth.uid() is null
     or (auth.jwt() ->> 'aal') is distinct from 'aal2'
     or not public.is_business_admin_for_rejected_dispositions() then
    raise exception 'AAL2 business administrator access required' using errcode = '42501';
  end if;
  if p_operation is null or pg_catalog.jsonb_typeof(p_operation) <> 'object'
     or not (p_operation ? 'shipment_id') then
    raise exception 'A shipment operation object and shipment_id are required' using errcode = '22023';
  end if;
  for v_key in select pg_catalog.jsonb_object_keys(p_operation) loop
    if not (v_key = any(v_allowed)) then
      raise exception 'Unsupported shipment operation field: %', v_key using errcode = '22023';
    end if;
  end loop;
  v := pg_catalog.jsonb_populate_record(null::public.shipment_operations, p_operation);
  if v.shipment_id is null then
    raise exception 'shipment_id is required' using errcode = '22023';
  end if;

  select s.payment_method
    into v_payment_method
    from public.shipments s
   where s.id = v.shipment_id
     and s.cancelled = false;
  if not found then
    raise exception 'Active shipment not found' using errcode = 'P0002';
  end if;

  select exists(select 1 from public.shipment_operations o where o.shipment_id = v.shipment_id),
         (select o.payment_status from public.shipment_operations o where o.shipment_id = v.shipment_id)
    into v_existing, v_existing_payment_status;

  v_resulting_payment_status := case
    when p_operation ? 'payment_status' then v.payment_status
    when v_existing then v_existing_payment_status
    else 'pending'
  end;

  if v_resulting_payment_status = 'paid'
     and (not v_existing or v_existing_payment_status is distinct from 'paid') then
    if v_payment_method = 'BİM alışveriş kartı' then
      if nullif(pg_catalog.btrim(v.payment_reference), '') is not null
         and pg_catalog.btrim(v.payment_reference) !~ '^[0-9]{8,20}$' then
        raise exception 'BİM kart numarası yalnızca 8-20 rakamdan oluşmalıdır' using errcode = '22023';
      end if;
      if nullif(pg_catalog.btrim(v.payment_reference), '') is null then
        v_proof_path := v.shipment_id::text || '/bim-card';
        if not exists (
          select 1 from storage.objects so
          where so.bucket_id = 'payment-receipts' and so.name = v_proof_path
            and coalesce(so.metadata->>'mimetype','') in ('image/jpeg','image/png')
        ) then
          raise exception 'BİM ödemesi için kart fotoğrafı veya geçerli kart numarası gereklidir' using errcode = '23514';
        end if;
      end if;
    elsif v_payment_method in ('Banka havalesi','PTT havale') then
      v_proof_path := v.shipment_id::text || '/receipt';
      if not exists (
        select 1 from storage.objects so
        where so.bucket_id = 'payment-receipts' and so.name = v_proof_path
          and coalesce(so.metadata->>'mimetype','') in ('application/pdf','image/jpeg','image/png')
      ) then
        raise exception 'Banka veya PTT ödemesi için dekont yüklenmelidir' using errcode = '23514';
      end if;
    else
      raise exception 'Bu gönderinin ödeme yöntemi tanınmıyor; ödeme onaylanamaz' using errcode = '23514';
    end if;
  end if;

  if v_existing then
    update public.shipment_operations o set
      stage = case when p_operation ? 'stage' then v.stage else o.stage end,
      tracking_number = case when p_operation ? 'tracking_number' then v.tracking_number else o.tracking_number end,
      actual_kg = case when p_operation ? 'actual_kg' then v.actual_kg else o.actual_kg end,
      approved_amount = case when p_operation ? 'approved_amount' then v.approved_amount else o.approved_amount end,
      payment_status = case when p_operation ? 'payment_status' then v.payment_status else o.payment_status end,
      actual_items = case when p_operation ? 'actual_items' then v.actual_items else o.actual_items end,
      photo_retention_hold = case when p_operation ? 'photo_retention_hold' then v.photo_retention_hold else o.photo_retention_hold end,
      payment_reference = case when p_operation ? 'payment_reference' then v.payment_reference else o.payment_reference end,
      payment_note = case when p_operation ? 'payment_note' then v.payment_note else o.payment_note end,
      gross_kg = case when p_operation ? 'gross_kg' then v.gross_kg else o.gross_kg end,
      fire_kg = case when p_operation ? 'fire_kg' then v.fire_kg else o.fire_kg end,
      fire_percentage = case when p_operation ? 'fire_percentage' then v.fire_percentage else o.fire_percentage end,
      weighed_items = case when p_operation ? 'weighed_items' then v.weighed_items else o.weighed_items end
    where o.shipment_id = v.shipment_id;
  else
    insert into public.shipment_operations (
      shipment_id, stage, tracking_number, actual_kg, approved_amount, payment_status,
      actual_items, photo_retention_hold, payment_reference, payment_note,
      gross_kg, fire_kg, fire_percentage, weighed_items
    ) values (
      v.shipment_id, coalesce(v.stage,'pending'), v.tracking_number, v.actual_kg,
      v.approved_amount, coalesce(v.payment_status,'pending'), v.actual_items,
      coalesce(v.photo_retention_hold,false), v.payment_reference, v.payment_note,
      v.gross_kg, v.fire_kg, v.fire_percentage, v.weighed_items
    );
  end if;
  return v.shipment_id;
end;
$function$;
CREATE OR REPLACE FUNCTION public.apply_shipment_settings()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ declare s public.business_settings%rowtype; w numeric; begin select * into strict s from public.business_settings where id=true; w:=new.women_kg+new.men_kg+new.children_kg+new.mixed_kg+new.extra_items_kg; if not s.accepting_shipments or w<s.minimum_kg or (s.maximum_kg is not null and w>s.maximum_kg) then raise exception 'Gönderim koşulları karşılanmadı'; end if; new.women_price:=s.women_price;new.men_price:=s.men_price;new.children_price:=s.children_price;new.mixed_price:=s.mixed_price;new.bonus_min_kg_snapshot:=s.bim_bonus_min_kg;new.bonus_amount:=case when new.payment_method='BİM alışveriş kartı' and s.bim_bonus_enabled and w>=s.bim_bonus_min_kg and (s.bim_bonus_start is null or now()>=s.bim_bonus_start) and (s.bim_bonus_end is null or now()<s.bim_bonus_end) then s.bim_bonus else 0 end;return new;end $function$;
CREATE OR REPLACE FUNCTION public.apply_star_reward_for_completed_shipment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid;
  v_gross numeric;
  v_fire numeric;
  v_pct numeric;
  v_delta integer := 0;
  v_reason text;
  v_stars integer;
  v_streak integer;
begin
  if new.stage <> 'completed' or (tg_op = 'UPDATE' and old.stage = 'completed') then
    return new;
  end if;
  select s.user_id into v_user from public.shipments s where s.id = new.shipment_id and s.cancelled = false;
  if v_user is null then return new; end if;
  v_gross := coalesce(new.gross_kg, new.actual_kg, 0);
  v_fire := coalesce(new.fire_kg, 0);
  if v_gross <= 0 then return new; end if;
  v_pct := case when new.fire_percentage is not null then new.fire_percentage
                else (v_fire / v_gross) * 100 end;
  insert into public.star_reward_balances(user_id) values (v_user)
  on conflict (user_id) do nothing;
  select stars, consecutive_high_fire into v_stars, v_streak
  from public.star_reward_balances where user_id = v_user for update;
  if v_pct > 5 then
    if v_streak = 1 then
      v_delta := case when v_stars > 0 then -1 else 0 end;
      v_streak := 0;
      v_reason := 'Arka arkaya iki gönderide %5 üzeri fire';
    else
      v_streak := 1;
      v_reason := 'İlk %5 üzeri fire gönderisi; ardışık takip';
    end if;
  else
    v_streak := 0;
    if v_gross >= 10 and v_fire = 0 then
      v_delta := 1;
      v_reason := 'En az 10 kg ve firesiz gönderi';
    else
      v_reason := 'Yıldız kazanma koşulu sağlanmadı; yüksek fire serisi sıfırlandı';
    end if;
  end if;
  update public.star_reward_balances
  set stars = greatest(0, stars + v_delta),
      consecutive_high_fire = v_streak,
      updated_at = now()
  where user_id = v_user returning stars into v_stars;
  insert into public.star_reward_events(shipment_id,user_id,gross_kg,fire_kg,fire_percentage,stars_delta,reason)
  values(new.shipment_id,v_user,v_gross,v_fire,v_pct,v_delta,v_reason)
  on conflict (shipment_id) do nothing;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.apply_two_failed_shipments_suspension()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user uuid; v_failed integer;
begin
 if new.stage<>'rejected' or (tg_op='UPDATE' and old.stage='rejected') then return new; end if;
 select s.user_id into v_user from public.shipments s where s.id=new.shipment_id and not s.cancelled;
 if v_user is null then return new; end if;
 select count(*) into v_failed from (
  select so.stage from public.shipment_operations so join public.shipments sh on sh.id=so.shipment_id
  where sh.user_id=v_user and not sh.cancelled and so.stage in ('rejected','completed')
  order by sh.created_at desc,sh.id desc limit 2
 ) recent where stage='rejected';
 if v_failed=2 then
  insert into public.account_suspensions(user_id,active,reason,suspended_at,lifted_at,lifted_by)
  values(v_user,true,'Ardışık iki reddedilen gönderi',now(),null,null)
  on conflict(user_id) do update set active=true,reason=excluded.reason,suspended_at=excluded.suspended_at,lifted_at=null,lifted_by=null;
 end if;
 return new;
end $function$;
CREATE OR REPLACE FUNCTION public.audit_business_settings()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin if old is distinct from new then insert into public.settings_audit(actor,old_values,new_values) values(auth.uid(),to_jsonb(old),to_jsonb(new)); end if;return new;end $function$;
CREATE OR REPLACE FUNCTION public.audit_payment_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin insert into public.settings_audit(actor,old_values,new_values) values(auth.uid(),'{}'::jsonb,to_jsonb(new));return new;end $function$;
CREATE OR REPLACE FUNCTION public.audit_shipment_operation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin new.updated_at:=now();insert into public.settings_audit(actor,old_values,new_values) values(auth.uid(),case when TG_OP='INSERT' then '{}'::jsonb else to_jsonb(old) end,to_jsonb(new));return new;end $function$;
CREATE OR REPLACE FUNCTION public.audit_star_membership()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin new.updated_at:=now();insert into public.settings_audit(actor,old_values,new_values) values(auth.uid(),case when TG_OP='INSERT' then '{}'::jsonb else to_jsonb(old) end,to_jsonb(new));return new;end $function$;
CREATE OR REPLACE FUNCTION public.calculate_shipment_weighing(p_shipment uuid, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s public.shipments%rowtype; r record; w numeric; total_gross numeric:=0; total_net numeric:=0; amount numeric:=0; bonus numeric:=0; n integer:=0; rate numeric:=10; net_items jsonb:='{}'::jsonb;
begin
if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins where user_id=auth.uid()) then raise exception 'Yetkisiz'; end if;
select * into strict s from public.shipments where id=p_shipment and not cancelled;
if s.bonus_min_kg_snapshot is null then raise exception 'Eski gönderi: kampanya koşulu doğrulanmalı'; end if;
select coalesce(fire_percentage,10) into rate from public.business_settings where id=true;
if rate<0 or rate>100 then raise exception 'Geçersiz fire oranı'; end if;
if p_items is null or jsonb_typeof(p_items)<>'object' then raise exception 'Geçersiz tartım'; end if;
for r in select * from public.shipment_items where shipment_id=p_shipment loop
 if jsonb_typeof(p_items->r.category_code) is distinct from 'number' then raise exception 'Kategori ağırlığı gerekli'; end if;
 w:=(p_items->>r.category_code)::numeric;
 if w<0 or w>999999 or w<>round(w,2) then raise exception 'Geçersiz ağırlık'; end if;
 total_gross := total_gross + greatest(w, r.weight_kg);
 total_net:=total_net+w;
 amount:=amount+w*r.unit_price;
 net_items:=net_items||jsonb_build_object(r.category_code,w);
 n:=n+1;
end loop;
if n=0 or n<>(select count(*) from jsonb_object_keys(p_items)) or total_gross<=0 then raise exception 'Geçersiz kategori veya toplam'; end if;
if total_net>=s.bonus_min_kg_snapshot then bonus:=s.bonus_amount; end if;
return jsonb_build_object('gross_kg',round(total_gross,2),'fire_kg',round(total_gross-total_net,2),'fire_percentage', CASE WHEN total_gross > 0 THEN round((total_gross-total_net)*100/total_gross,2) ELSE 0 END,'actual_kg',round(total_net,2),'actual_items',net_items,'weighed_items',p_items,'approved_amount',round(amount+bonus,2),'bonus',bonus);
end $function$;
CREATE OR REPLACE FUNCTION public.capture_admin_action_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_old jsonb := '{}'::jsonb;
  v_new jsonb := to_jsonb(new);
  v_record_id text;
  v_changed text[];
begin
  if tg_op = 'UPDATE' then
    v_old := to_jsonb(old);
    select coalesce(array_agg(k order by k), '{}'::text[])
      into v_changed
    from jsonb_object_keys(v_new) as keys(k)
    where v_old -> k is distinct from v_new -> k;
  else
    select coalesce(array_agg(k order by k), '{}'::text[])
      into v_changed
    from jsonb_object_keys(v_new) as keys(k);
  end if;

  if tg_table_name = 'business_staff' then
    v_record_id := v_new ->> 'user_id';
  else
    v_record_id := coalesce(v_new ->> 'id', v_new ->> 'user_id', v_new ->> 'shipment_id');
  end if;

  insert into public.admin_action_audit(actor, source_table, record_id, action, changed_fields)
  values (auth.uid(), tg_table_name, coalesce(v_record_id, 'unknown'), tg_op, coalesce(v_changed, '{}'::text[]));
  return new;
end
$function$;
CREATE OR REPLACE FUNCTION public.capture_legacy_items()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin insert into public.shipment_items(shipment_id,category_code,category_label,weight_kg,unit_price) select new.id,v.code,new.category_labels->>v.code,v.kg,v.price from (values ('women',new.women_kg,new.women_price),('men',new.men_kg,new.men_price),('children',new.children_kg,new.children_price),('mixed',new.mixed_kg,new.mixed_price)) v(code,kg,price) where v.kg>0;return new;end $function$;
CREATE OR REPLACE FUNCTION public.check_maintenance()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin if exists(select 1 from public.app_content where maintenance_mode) then raise exception 'Bakım nedeniyle gönderi kabul edilmiyor';end if;return new;end $function$;
CREATE OR REPLACE FUNCTION public.create_callback_request(p_phone text, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
 if auth.uid() is null then raise exception 'Aranma talebi için giriş yapmalısınız'; end if;
 if length(trim(coalesce(p_phone,'')))<7 or length(trim(p_phone))>30 then raise exception 'Geçerli telefon numarası girin'; end if;
 if length(coalesce(p_note,''))>1000 then raise exception 'Not en fazla 1000 karakter olabilir'; end if;
 if exists(select 1 from public.callback_requests where user_id=auth.uid() and status<>'completed' and created_at>now()-interval '48 hours') then raise exception 'Zaten sonuçlanmamış bir aranma talebiniz var'; end if;
 insert into public.callback_requests(user_id,phone,note) values(auth.uid(),trim(p_phone),nullif(trim(coalesce(p_note,'')),'')) returning id into v_id;
 return v_id;
end $function$;
CREATE OR REPLACE FUNCTION public.create_shipment_operation_on_shipment_insert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO public.shipment_operations (shipment_id, stage, payment_status, photo_retention_hold, updated_at)
  VALUES (NEW.id, 'pending', 'pending', false, now())
  ON CONFLICT (shipment_id) DO NOTHING;
  RETURN NEW;
END;
$function$;
CREATE OR REPLACE FUNCTION public.customer_shipment_operations()
 RETURNS TABLE(shipment_id uuid, stage text, tracking_number text, actual_kg numeric, approved_amount numeric, payment_status text, updated_at timestamp with time zone, actual_items jsonb, paid_at timestamp with time zone, photo_retention_hold boolean, payment_reference text, payment_note text, gross_kg numeric, fire_kg numeric, fire_percentage numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select
    o.shipment_id, o.stage, o.tracking_number, o.actual_kg,
    o.approved_amount, o.payment_status, o.updated_at, o.actual_items,
    o.paid_at, o.photo_retention_hold, o.payment_reference, o.payment_note,
    o.gross_kg, o.fire_kg, o.fire_percentage
  from public.shipment_operations o
  join public.shipments s on s.id = o.shipment_id
  where auth.uid() is not null
    and s.user_id = auth.uid();
$function$;
CREATE OR REPLACE FUNCTION public.delete_own_account()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Hesap silme için oturum gerekli.';
  END IF;

  IF EXISTS (SELECT 1 FROM public.business_admins WHERE user_id = v_uid)
     OR EXISTS (SELECT 1 FROM public.business_staff WHERE user_id = v_uid) THEN
    RAISE EXCEPTION 'Yönetici veya personel hesabı bu yöntemle silinemez.';
  END IF;

  IF EXISTS (SELECT 1 FROM public.business_finance_entries WHERE created_by = v_uid) THEN
    RAISE EXCEPTION 'Hesabınız finans kayıtlarında işlem sahibi olarak yer aldığı için destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipments s
    WHERE s.user_id = v_uid AND s.address_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Gönderi geçmişiniz kayıtlı adreslerinize bağlı. Bu kayıtlar korunarak hesap silme işlemi destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipments s
    JOIN public.shipment_archive a ON a.shipment_id = s.id
    WHERE s.user_id = v_uid
  ) OR EXISTS (
    SELECT 1 FROM public.shipments s
    JOIN public.shipment_bank_recipients br ON br.shipment_id = s.id
    WHERE s.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Gönderilerinize bağlı arşiv veya ödeme alıcısı kayıtları bulundu. Hesap silme işlemi veri ve finans geçmişi korunarak destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipments s
    JOIN public.shipment_requests sr ON sr.shipment_id = s.id
    WHERE s.user_id = v_uid AND sr.user_id <> v_uid
  ) THEN
    RAISE EXCEPTION 'Gönderilerinize bağlı başka kullanıcılara ait talep kayıtları bulundu. Hesap silme işlemi destek ekibi tarafından incelenmelidir.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.shipment_photos p
    JOIN public.shipments s ON s.id = p.shipment_id
    WHERE s.user_id = v_uid
  ) THEN
    RAISE EXCEPTION 'Gönderilerinize ait fotoğraflar güvenli biçimde temizlenmeden hesap silinemez. Lütfen destek ekibiyle iletişime geçin.';
  END IF;

  -- Storage objects are not guaranteed to cascade with auth.users.
  -- Block deletion while any object is still owned by this account.
  IF EXISTS (
    SELECT 1
    FROM storage.objects o
    WHERE o.owner_id::text = v_uid::text
  ) THEN
    RAISE EXCEPTION 'Hesabınıza ait depolama dosyaları bulundu. Dosyalar güvenli biçimde temizlenmeden hesap silinemez; lütfen destek ekibiyle iletişime geçin.';
  END IF;

  UPDATE public.account_suspension_requests SET reviewed_by = NULL WHERE reviewed_by = v_uid;
  UPDATE public.account_suspensions SET lifted_by = NULL WHERE lifted_by = v_uid;
  UPDATE public.callback_requests SET handled_by = NULL WHERE handled_by = v_uid;

  DELETE FROM public.shipment_requests WHERE user_id = v_uid;
  DELETE FROM public.profiles WHERE user_id = v_uid;
  DELETE FROM public.addresses WHERE user_id = v_uid;
  DELETE FROM public.bank_recipients WHERE user_id = v_uid;
  DELETE FROM public.star_memberships WHERE user_id = v_uid;

  DELETE FROM auth.users WHERE id = v_uid;
END;
$function$;
CREATE OR REPLACE FUNCTION public.enforce_catalog_weighing()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  snapshot numeric;
  result jsonb;
BEGIN
  SELECT bonus_min_kg_snapshot INTO snapshot
  FROM public.shipments WHERE id = NEW.shipment_id;

  IF snapshot IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.actual_items IS NOT DISTINCT FROM OLD.actual_items AND NEW.actual_kg IS NOT DISTINCT FROM OLD.actual_kg AND NEW.stage NOT IN ('weighed','completed') AND NEW.payment_status IS DISTINCT FROM 'paid' THEN RETURN NEW; END IF;
    IF OLD.payment_status = 'paid' AND NEW.actual_items IS DISTINCT FROM OLD.actual_items THEN
      RAISE EXCEPTION 'Ödenmiş tartım değiştirilemez';
    END IF;
    IF OLD.payment_status = 'paid' THEN
      RETURN NEW;
    END IF;
  END IF;

  IF NEW.actual_items IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM public.business_staff s WHERE s.user_id = auth.uid()) THEN
      result := private.calculate_shipment_weighing_for_operation(NEW.shipment_id, NEW.actual_items);
    ELSE
      result := public.calculate_shipment_weighing(NEW.shipment_id, NEW.actual_items);
    END IF;

    NEW.actual_kg := (result ->> 'actual_kg')::numeric;
    NEW.approved_amount := (result ->> 'approved_amount')::numeric;
  ELSIF NEW.stage IN ('weighed', 'completed')
     OR NEW.payment_status = 'paid'
     OR NEW.actual_kg IS NOT NULL
     OR NEW.approved_amount IS NOT NULL THEN
    RAISE EXCEPTION 'Kategori bazlı tartım gerekli';
  END IF;

  RETURN NEW;
END;
$function$;
CREATE OR REPLACE FUNCTION public.enforce_staff_shipment_operation_limits()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
begin
  if exists (select 1 from public.business_staff s where s.user_id = auth.uid())
     and not (
       coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
       and public.is_business_admin_for_rejected_dispositions()
     ) then
    if new.stage is null
       or new.stage not in ('pending', 'in_transit', 'received', 'weighed') then
      raise exception 'Personel gönderi durumunu yalnızca Tartıldı aşamasına kadar güncelleyebilir.';
    end if;

    if tg_op = 'UPDATE' and (
      new.shipment_id is distinct from old.shipment_id
      or new.photo_retention_hold is distinct from old.photo_retention_hold
      or new.payment_status is distinct from old.payment_status
      or nullif(btrim(new.payment_reference), '') is distinct from nullif(btrim(old.payment_reference), '')
      or nullif(btrim(new.payment_note), '') is distinct from nullif(btrim(old.payment_note), '')
      or new.paid_at is distinct from old.paid_at
      or new.approved_amount is distinct from old.approved_amount
      or new.gross_kg is distinct from old.gross_kg
      or new.fire_kg is distinct from old.fire_kg
      or new.fire_percentage is distinct from old.fire_percentage
    ) then
      raise exception 'Gönderi bağlantısı, saklama ve finansal/türetilmiş alanları yalnızca yönetici değiştirebilir.';
    end if;

    if tg_op = 'INSERT' and (
      coalesce(new.payment_status, 'pending') <> 'pending'
      or nullif(btrim(new.payment_reference), '') is not null
      or nullif(btrim(new.payment_note), '') is not null
      or new.paid_at is not null
      or coalesce(new.approved_amount, 0) <> 0
      or new.photo_retention_hold is distinct from false
      or new.gross_kg is not null
      or new.fire_kg is not null
      or new.fire_percentage is not null
    ) then
      raise exception 'Ödeme, saklama ve türetilmiş alanları yalnızca yönetici kaydedebilir.';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.get_business_staff_access()
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  select coalesce(
    (select s.permissions from public.business_staff s where s.user_id = auth.uid()),
    '{}'::text[]
  );
$function$;
CREATE OR REPLACE FUNCTION public.guard_operation_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare is_cancelled boolean;begin select cancelled into is_cancelled from public.shipments where id=new.shipment_id for update;if is_cancelled is distinct from false then raise exception 'İptal edilmiş gönderi işleme alınamaz';end if;return new;end $function$;
CREATE OR REPLACE FUNCTION public.guard_paid_shipment()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if old.payment_status = 'paid' and (
    new.payment_status is distinct from old.payment_status
    or new.approved_amount is distinct from old.approved_amount
    or new.actual_kg is distinct from old.actual_kg
    or new.actual_items is distinct from old.actual_items
    or new.gross_kg is distinct from old.gross_kg
    or new.fire_kg is distinct from old.fire_kg
    or new.fire_percentage is distinct from old.fire_percentage
    or new.weighed_items is distinct from old.weighed_items
  ) then
    raise exception 'Ödenmiş gönderinin finansal ve tartım bilgileri değiştirilemez';
  end if;

  if old.stage = 'completed' and new.stage is distinct from old.stage then
    raise exception 'Tamamlanmış gönderinin durumu değiştirilemez';
  end if;

  return new;
end
$function$;
CREATE OR REPLACE FUNCTION public.guard_shipment_cancellation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin if new.cancelled and not old.cancelled and exists(select 1 from public.shipment_operations o where o.shipment_id=old.id and (o.stage<>'pending' or o.payment_status='paid' or nullif(trim(o.tracking_number),'') is not null)) then raise exception 'İşleme alınmış gönderi iptal edilemez'; end if;return new;end $function$;
CREATE OR REPLACE FUNCTION public.has_business_staff_permission(p_permission text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT COALESCE(
    auth.uid() IS NOT NULL
    AND CASE
      WHEN public.is_business_admin_for_rejected_dispositions()
        THEN COALESCE(auth.jwt() ->> 'aal', '') = 'aal2'
      ELSE EXISTS (
        SELECT 1
        FROM public.business_staff s
        WHERE s.user_id = auth.uid()
          AND p_permission = ANY(s.permissions)
      )
    END,
    false
  );
$function$;
CREATE OR REPLACE FUNCTION public.is_business_admin_for_rejected_dispositions()
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  select auth.uid() is not null
    and private.is_business_admin_for_rejected_dispositions();
$function$;
CREATE OR REPLACE FUNCTION public.photo_retention_candidates()
 RETURNS TABLE(photo_id uuid, object_path text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select p.id,p.object_path from public.shipment_photos p join public.shipment_operations o on o.shipment_id=p.shipment_id cross join public.business_settings s where s.id=true and p.deleted_at is null and o.payment_status='paid' and o.paid_at is not null and not o.photo_retention_hold and o.paid_at+make_interval(days=>s.photo_retention_days)<=now() order by o.paid_at,p.id limit 100 $function$;
CREATE OR REPLACE FUNCTION public.record_photo_cleanup(p_path text, p_reason text, p_outcome text, p_error text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin if p_path is null or p_reason not in ('paid_retention','abandoned_upload') or p_outcome not in ('deleted','failed','skipped') then raise exception 'Invalid cleanup result'; end if; if p_outcome='deleted' then if exists(select 1 from storage.objects where bucket_id='garment-photos' and name=p_path) then raise exception 'Object still exists'; end if; if p_reason='paid_retention' then update public.shipment_photos set deleted_at=coalesce(deleted_at,now()) where object_path=p_path; end if; end if; insert into private.photo_cleanup_audit(object_path,reason,outcome,error_code) values(p_path,p_reason,p_outcome,left(p_error,120)); end $function$;
CREATE OR REPLACE FUNCTION public.require_payment_proof_for_paid_shipment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'storage'
AS $function$
declare
  v_payment_method text;
  v_card_number text;
  v_proof_path text;
begin
  if new.payment_status = 'paid'
     and (tg_op = 'INSERT' or old.payment_status is distinct from 'paid') then
    select s.payment_method into v_payment_method
    from public.shipments s
    where s.id = new.shipment_id and s.cancelled = false;

    if v_payment_method = 'BİM alışveriş kartı' then
      v_card_number := nullif(btrim(new.payment_reference), '');
      if v_card_number is not null and v_card_number !~ '^[0-9]{8,20}$' then
        raise exception 'BİM kart numarası yalnızca 8-20 rakamdan oluşmalıdır.';
      end if;
      if v_card_number is null then
        v_proof_path := new.shipment_id::text || '/bim-card';
        if not exists (
          select 1 from storage.objects so
          where so.bucket_id = 'payment-receipts'
            and so.name = v_proof_path
            and coalesce(so.metadata->>'mimetype','') in ('image/jpeg','image/png')
        ) then
          raise exception 'BİM ödemesi için kart fotoğrafı veya geçerli kart numarası gereklidir.';
        end if;
      end if;
    elsif v_payment_method in ('Banka havalesi','PTT havale') then
      v_proof_path := new.shipment_id::text || '/receipt';
      if not exists (
        select 1 from storage.objects so
        where so.bucket_id = 'payment-receipts'
          and so.name = v_proof_path
          and coalesce(so.metadata->>'mimetype','') in ('application/pdf','image/jpeg','image/png')
      ) then
        raise exception 'Banka veya PTT ödemesi için dekont yüklenmelidir.';
      end if;
    else
      raise exception 'Ödeme yöntemi tanınmıyor; ödeme onaylanamaz.';
    end if;
  end if;
  return new;
end;
$function$;
CREATE OR REPLACE FUNCTION public.review_account_suspension_request(p_request uuid, p_decision text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_user uuid;
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins a where a.user_id=auth.uid()) then raise exception 'AAL2 yönetici yetkisi gerekli'; end if;
 if p_decision not in ('under_review','approved','rejected') then raise exception 'Geçersiz karar'; end if;
 select user_id into v_user from public.account_suspension_requests where id=p_request and status in ('submitted','under_review') for update;
 if v_user is null then raise exception 'Bekleyen talep bulunamadı'; end if;
 update public.account_suspension_requests set status=p_decision,admin_note=nullif(left(trim(coalesce(p_note,'')),1500),''),reviewed_at=case when p_decision in ('approved','rejected') then now() else null end,reviewed_by=auth.uid() where id=p_request;
 if p_decision='approved' then update public.account_suspensions set active=false,lifted_at=now(),lifted_by=auth.uid() where user_id=v_user; end if;
end $function$;
CREATE OR REPLACE FUNCTION public.set_shipment_paid_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin if tg_op='UPDATE' then new.paid_at:=old.paid_at; else new.paid_at:=null; end if; if new.payment_status='paid' and new.paid_at is null then new.paid_at:=now(); end if; return new; end $function$;
CREATE OR REPLACE FUNCTION public.staff_can_view_shipment(p_shipment_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
 SET row_security TO 'off'
AS $function$
BEGIN
  IF auth.uid() IS NULL
     OR NOT (
       public.has_business_staff_permission('reports')
       OR public.has_business_staff_permission('shipments')
       OR public.has_business_staff_permission('customers')
     ) THEN
    RETURN false;
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.shipments s
    WHERE s.id = p_shipment_id
      AND NOT COALESCE(s.cancelled, false)
      AND NOT EXISTS (
        SELECT 1
        FROM public.shipment_operations o
        WHERE o.shipment_id = s.id
          AND o.stage IN ('completed', 'rejected')
      )
  );
END;
$function$;
CREATE OR REPLACE FUNCTION public.submit_catalog_shipment(p_address uuid, p_payment text, p_items jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  sid uuid;
  r record;
  c public.clothing_categories%rowtype;
  extra_total numeric := 0;
  extra_kg numeric := 0;
  w numeric := 0;
  m numeric := 0;
  ch numeric := 0;
  mx numeric := 0;
begin
  if uid is null then raise exception 'Giriş gerekli'; end if;
  if exists(select 1 from public.account_suspensions s where s.user_id=uid and s.active) then
    raise exception 'Hesabınız iki ardışık reddedilen gönderi nedeniyle askıya alınmıştır. Askıdan kaldırma talebi gönderebilirsiniz.';
  end if;
  if jsonb_typeof(p_items) is distinct from 'object' or p_items='{}'::jsonb then raise exception 'Kategori seçin'; end if;
  if p_address is not null and not exists(select 1 from public.addresses where id=p_address and user_id=uid) then raise exception 'Adres geçersiz'; end if;

  -- Prevent new shipments from using payment methods disabled by an administrator.
  if p_payment is null or not exists(
    select 1 from public.payment_methods where code=p_payment and enabled=true
  ) then
    raise exception 'Ödeme yöntemi kullanılamıyor';
  end if;

  for r in select key,value from jsonb_each_text(p_items) loop
    select * into c from public.clothing_categories where code=r.key and enabled for share;
    if not found or r.value::numeric<=0 or r.value::numeric>999999 or round(r.value::numeric,2)<>r.value::numeric then
      raise exception 'Kategori veya ağırlık geçersiz';
    end if;
    case r.key
      when 'women' then w:=r.value::numeric;
      when 'men' then m:=r.value::numeric;
      when 'children' then ch:=r.value::numeric;
      when 'mixed' then mx:=r.value::numeric;
      else extra_kg:=extra_kg+r.value::numeric; extra_total:=extra_total+r.value::numeric*c.unit_price;
    end case;
  end loop;
  insert into public.shipments(user_id,address_id,payment_method,women_kg,men_kg,children_kg,mixed_kg,extra_items_total,extra_items_kg)
  values(uid,p_address,p_payment,w,m,ch,mx,extra_total,extra_kg) returning id into sid;
  insert into public.shipment_items(shipment_id,category_code,category_label,weight_kg,unit_price)
  select sid,cat.code,cat.label,j.value::numeric,cat.unit_price
  from jsonb_each_text(p_items) j join public.clothing_categories cat on cat.code=j.key
  where cat.code not in ('women','men','children','mixed');
  return sid;
end
$function$;
CREATE OR REPLACE FUNCTION public.submit_catalog_shipment_once(p_request uuid, p_address uuid, p_payment text, p_items jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare uid uuid:=auth.uid(); sid uuid; saved jsonb; payload_value jsonb:=jsonb_build_array(p_address,p_payment,p_items);begin if uid is null or p_request is null then raise exception 'Geçersiz işlem';end if;insert into public.shipment_requests(user_id,request_id,payload) values(uid,p_request,payload_value) on conflict do nothing;select r.shipment_id,r.payload into sid,saved from public.shipment_requests r where r.user_id=uid and r.request_id=p_request for update;if saved is distinct from payload_value then raise exception 'İşlem anahtarı farklı gönderiye ait';end if;if sid is not null then return sid;end if;sid:=public.submit_catalog_shipment(p_address,p_payment,p_items);update public.shipment_requests set shipment_id=sid where user_id=uid and request_id=p_request;return sid;end $function$;
CREATE OR REPLACE FUNCTION public.submit_photo_shipment(p_request uuid, p_address uuid, p_payment text, p_items jsonb, p_counts jsonb, p_photos jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  uid uuid := auth.uid();
  sid uuid;
  saved jsonb;
  payload_value jsonb := jsonb_build_array(p_address,p_payment,p_items,p_counts,p_photos);
  c text;
  n integer;
  paths jsonb;
  path text;
  expected_prefix text;
begin
  if uid is null or p_request is null
     or jsonb_typeof(p_items) is distinct from 'object'
     or jsonb_typeof(p_counts) is distinct from 'object'
     or jsonb_typeof(p_photos) is distinct from 'object'
     or p_items='{}'::jsonb then
    raise exception 'Geçersiz gönderi';
  end if;

  if (select array_agg(k order by k) from jsonb_object_keys(p_items) k)
       is distinct from (select array_agg(k order by k) from jsonb_object_keys(p_counts) k)
     or (select array_agg(k order by k) from jsonb_object_keys(p_items) k)
       is distinct from (select array_agg(k order by k) from jsonb_object_keys(p_photos) k) then
    raise exception 'Kategori bilgileri eşleşmiyor';
  end if;

  insert into public.shipment_requests(user_id,request_id,payload)
  values(uid,p_request,payload_value)
  on conflict do nothing;

  select r.shipment_id,r.payload into sid,saved
  from public.shipment_requests r
  where r.user_id=uid and r.request_id=p_request
  for update;

  if saved is distinct from payload_value then
    raise exception 'İşlem anahtarı farklı gönderiye ait';
  end if;

  if sid is not null then
    return sid;
  end if;

  for c in select jsonb_object_keys(p_items) loop
    if jsonb_typeof(p_counts->c) is distinct from 'number'
       or (p_counts->>c) !~ '^[0-9]{1,3}$' then
      raise exception 'Geçersiz adet';
    end if;

    n := (p_counts->>c)::integer;
    paths := p_photos->c;

    if n<1 or n>100 or jsonb_typeof(paths) is distinct from 'array' then
      raise exception 'Geçersiz fotoğraf adedi';
    end if;

    if jsonb_array_length(paths)<>n
       or (select count(distinct v) from jsonb_array_elements_text(paths) v)<>n then
      raise exception 'Her kıyafet için ayrı fotoğraf gerekli';
    end if;

    expected_prefix := uid::text||'/'||p_request::text||'/'||c||'/';

    for path in select jsonb_array_elements_text(paths) loop
      if path is null
         or left(path,length(expected_prefix)) <> expected_prefix
         or not exists (
           select 1 from storage.objects o
           where o.bucket_id='garment-photos' and o.name=path
         ) then
        raise exception 'Fotoğraf bulunamadı';
      end if;
    end loop;
  end loop;

  sid := public.submit_catalog_shipment(p_address,p_payment,p_items);

  for c in select jsonb_object_keys(p_items) loop
    insert into public.shipment_photos(shipment_id,category_code,object_path)
    select sid,c,v from jsonb_array_elements_text(p_photos->c) v;
  end loop;

  update public.shipment_requests
  set shipment_id=sid
  where user_id=uid and request_id=p_request;

  return sid;
end
$function$;
CREATE OR REPLACE FUNCTION public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  select public.submit_shipment_rejected_disposition(p_shipment_id, p_decision, 'rejected');
$function$;
CREATE OR REPLACE FUNCTION public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text, p_scope text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_user_id uuid := auth.uid();
  v_shipment_user_id uuid;
  v_cancelled boolean;
  v_stage text;
  v_actual_kg numeric;
  v_actual_items jsonb;
  v_requested_kg numeric;
  v_approved_kg numeric;
  v_rejected_kg numeric;
  v_result public.shipment_rejected_dispositions%rowtype;
begin
  if v_user_id is null then
    raise exception 'Giriş yapmanız gerekiyor.';
  end if;
  if p_decision is null or p_decision not in ('return', 'waive') then
    raise exception 'Geçersiz tercih.';
  end if;
  if p_scope is null or p_scope not in ('rejected', 'all') then
    raise exception 'Geçersiz iade kapsamı.';
  end if;
  if p_decision = 'waive' and p_scope <> 'rejected' then
    raise exception 'Feragat yalnızca onaylanmayan ürünler için yapılabilir.';
  end if;

  select s.user_id, s.cancelled, o.stage, o.actual_kg, o.actual_items
    into v_shipment_user_id, v_cancelled, v_stage, v_actual_kg, v_actual_items
    from public.shipments s
    left join public.shipment_operations o on o.shipment_id = s.id
    where s.id = p_shipment_id;

  if not found or v_shipment_user_id <> v_user_id then
    raise exception 'Gönderi bulunamadı.';
  end if;
  if v_cancelled or v_stage not in ('weighed', 'completed') or v_actual_kg is null then
    raise exception 'Gönderi tartım ve kontrolü henüz tamamlanmadı.';
  end if;

  select coalesce(sum(i.weight_kg), 0)
    into v_requested_kg
    from public.shipment_items i
    where i.shipment_id = p_shipment_id;

  if v_actual_items is null then
    v_approved_kg := least(v_requested_kg, v_actual_kg);
  else
    select coalesce(sum(least(i.weight_kg, greatest(coalesce((v_actual_items ->> i.category_code)::numeric, 0), 0))), 0)
      into v_approved_kg
      from public.shipment_items i
      where i.shipment_id = p_shipment_id;
  end if;
  v_rejected_kg := greatest(v_requested_kg - v_approved_kg, 0);
  if v_rejected_kg <= 0 then
    raise exception 'Bu gönderide onaylanmamış ürün bulunmuyor.';
  end if;

  insert into public.shipment_rejected_dispositions (
    shipment_id, user_id, decision, return_scope, approved_kg, rejected_kg
  ) values (
    p_shipment_id, v_user_id, p_decision, p_scope, v_approved_kg, v_rejected_kg
  )
  on conflict (shipment_id) do nothing;

  select *
    into v_result
    from public.shipment_rejected_dispositions
    where shipment_id = p_shipment_id;

  if v_result.user_id <> v_user_id then
    raise exception 'Gönderi bulunamadı.';
  end if;
  if v_result.decision <> p_decision or v_result.return_scope <> p_scope then
    raise exception 'Bu gönderi için daha önce farklı bir tercih kaydedilmiş.';
  end if;

  return to_jsonb(v_result);
end;
$function$;
CREATE OR REPLACE FUNCTION public.sync_legacy_category_prices()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ begin if new.unit_price is distinct from old.unit_price then update public.business_settings set women_price=case when new.code='women' then new.unit_price else women_price end,men_price=case when new.code='men' then new.unit_price else men_price end,children_price=case when new.code='children' then new.unit_price else children_price end,mixed_price=case when new.code='mixed' then new.unit_price else mixed_price end where id=true and new.code in ('women','men','children','mixed');end if;return new;end $function$;
CREATE OR REPLACE FUNCTION public.update_callback_request(p_id uuid, p_status text, p_admin_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if auth.uid() is null or coalesce(auth.jwt()->>'aal','')<>'aal2' or not exists(select 1 from public.business_admins a where a.user_id=auth.uid()) then raise exception 'AAL2 yönetici yetkisi gerekli'; end if;
 if p_status not in ('pending','in_progress','completed') then raise exception 'Geçersiz durum'; end if;
 update public.callback_requests set status=p_status,admin_note=nullif(left(trim(coalesce(p_admin_note,'')),1000),''),completed_at=case when p_status='completed' then now() else null end,handled_by=auth.uid() where id=p_id;
 if not found then raise exception 'Aranma talebi bulunamadı'; end if;
end $function$;
CREATE OR REPLACE FUNCTION public.validate_categories()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin if exists(select 1 from public.clothing_categories c where not c.enabled and case c.code when 'women' then new.women_kg when 'men' then new.men_kg when 'children' then new.children_kg when 'mixed' then new.mixed_kg end >0) then raise exception 'Pasif kategori ile gönderim yapılamaz'; end if; select jsonb_object_agg(code,label) into new.category_labels from public.clothing_categories;return new;end $function$;
CREATE OR REPLACE FUNCTION public.validate_payment_method()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin select label into new.payment_label from public.payment_methods where code=new.payment_method and enabled; if not found then raise exception 'Ödeme yöntemi aktif değil'; end if; return new;end $function$;
CREATE TRIGGER audit_account_suspension_request_changes AFTER UPDATE ON public.account_suspension_requests FOR EACH ROW EXECUTE FUNCTION capture_admin_action_audit();
CREATE TRIGGER audit_content AFTER UPDATE ON public.app_content FOR EACH ROW EXECUTE FUNCTION audit_business_settings();
CREATE TRIGGER audit_business_finance_entry_changes AFTER INSERT OR UPDATE ON public.business_finance_entries FOR EACH ROW EXECUTE FUNCTION capture_admin_action_audit();
CREATE TRIGGER audit_settings AFTER UPDATE ON public.business_settings FOR EACH ROW EXECUTE FUNCTION audit_business_settings();
CREATE TRIGGER audit_business_staff_admin_changes AFTER UPDATE ON public.business_staff FOR EACH ROW EXECUTE FUNCTION capture_admin_action_audit();
CREATE TRIGGER audit_callback_request_changes AFTER INSERT OR UPDATE ON public.callback_requests FOR EACH ROW EXECUTE FUNCTION capture_admin_action_audit();
CREATE TRIGGER audit_categories AFTER UPDATE ON public.clothing_categories FOR EACH ROW EXECUTE FUNCTION audit_business_settings();
CREATE TRIGGER audit_category_creation AFTER INSERT ON public.clothing_categories FOR EACH ROW EXECUTE FUNCTION audit_payment_insert();
CREATE TRIGGER sync_legacy_prices AFTER UPDATE OF unit_price ON public.clothing_categories FOR EACH ROW EXECUTE FUNCTION sync_legacy_category_prices();
CREATE TRIGGER audit_payment_issue_report_changes AFTER INSERT OR UPDATE ON public.payment_issue_reports FOR EACH ROW EXECUTE FUNCTION capture_admin_action_audit();
CREATE TRIGGER audit_payment AFTER UPDATE ON public.payment_methods FOR EACH ROW EXECUTE FUNCTION audit_business_settings();
CREATE TRIGGER audit_payment_creation AFTER INSERT ON public.payment_methods FOR EACH ROW EXECUTE FUNCTION audit_payment_insert();
CREATE TRIGGER a_00_shipment_operations_staff_limits BEFORE INSERT OR UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION enforce_staff_shipment_operation_limits();
CREATE TRIGGER a_enforce_catalog_weighing BEFORE INSERT OR UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION enforce_catalog_weighing();
CREATE TRIGGER a_set_shipment_paid_at BEFORE INSERT OR UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION set_shipment_paid_at();
CREATE TRIGGER apply_star_reward_on_completion AFTER INSERT OR UPDATE OF stage ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION apply_star_reward_for_completed_shipment();
CREATE TRIGGER audit_shipment_operation BEFORE INSERT OR UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION audit_shipment_operation();
CREATE TRIGGER guard_operation_cancelled BEFORE INSERT OR UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION guard_operation_cancelled();
CREATE TRIGGER guard_paid_shipment BEFORE UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION guard_paid_shipment();
CREATE TRIGGER guard_payment_reference BEFORE UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION private.guard_payment_reference();
CREATE TRIGGER shipment_operations_require_payment_proof BEFORE INSERT OR UPDATE ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION require_payment_proof_for_paid_shipment();
CREATE TRIGGER suspend_after_two_failed_shipments AFTER INSERT OR UPDATE OF stage ON public.shipment_operations FOR EACH ROW EXECUTE FUNCTION apply_two_failed_shipments_suspension();
CREATE TRIGGER capture_bank_recipient AFTER INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION private.capture_bank_recipient();
CREATE TRIGGER capture_legacy_items AFTER INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION capture_legacy_items();
CREATE TRIGGER check_maintenance BEFORE INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION check_maintenance();
CREATE TRIGGER create_shipment_operation_after_insert AFTER INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION create_shipment_operation_on_shipment_insert();
CREATE TRIGGER guard_shipment_cancellation BEFORE UPDATE OF cancelled ON public.shipments FOR EACH ROW EXECUTE FUNCTION guard_shipment_cancellation();
CREATE TRIGGER shipment_settings BEFORE INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION apply_shipment_settings();
CREATE TRIGGER validate_categories BEFORE INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION validate_categories();
CREATE TRIGGER validate_payment BEFORE INSERT ON public.shipments FOR EACH ROW EXECUTE FUNCTION validate_payment_method();
CREATE TRIGGER audit_star_membership BEFORE INSERT OR UPDATE ON public.star_memberships FOR EACH ROW EXECUTE FUNCTION audit_star_membership();
ALTER TABLE private.photo_cleanup_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.photo_retention_checks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.account_suspension_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.account_suspensions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.addresses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_action_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_content ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_issue_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bank_recipients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_finance_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_staff ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.callback_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clothing_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_issue_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_methods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings_audit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_archive ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_bank_recipients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_operations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_photos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_rejected_dispositions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipment_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shipments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.star_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.star_reward_balances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.star_reward_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "AAL2 admins update suspension requests" ON "public"."account_suspension_requests" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))))
  WITH CHECK ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "Customers request own suspension review" ON "public"."account_suspension_requests" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((user_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM account_suspensions s
  WHERE ((s.user_id = ( SELECT auth.uid() AS uid)) AND s.active)))));
CREATE POLICY "suspension_requests_combined_read" ON "public"."account_suspension_requests" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "account_suspensions_combined_read" ON "public"."account_suspensions" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "own_address" ON "public"."addresses" AS PERMISSIVE FOR ALL TO "authenticated"
  USING ((( SELECT auth.uid() AS uid) = user_id))
  WITH CHECK ((( SELECT auth.uid() AS uid) = user_id));
CREATE POLICY "admin_action_audit_read_aal2" ON "public"."admin_action_audit" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((( SELECT (COALESCE((( SELECT auth.jwt() AS jwt) ->> 'aal'::text), ''::text) = 'aal2'::text)) AND ( SELECT private.is_business_admin_for_rejected_dispositions() AS is_business_admin_for_rejected_dispositions)));
CREATE POLICY "app_content_combined_update" ON "public"."app_content" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('branding'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))))
  WITH CHECK ((( SELECT private.has_business_staff_permission('branding'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "content_read" ON "public"."app_content" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
  USING (true);
CREATE POLICY "AAL2 report-authorized staff update app issue reports" ON "public"."app_issue_reports" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING (private.has_business_staff_permission('reports'::text))
  WITH CHECK (private.has_business_staff_permission('reports'::text));
CREATE POLICY "Customers create own app issue reports" ON "public"."app_issue_reports" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "app_issue_reports_combined_read" ON "public"."app_issue_reports" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((private.has_business_staff_permission('reports'::text) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "bank_owner_insert" ON "public"."bank_recipients" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "bank_owner_update" ON "public"."bank_recipients" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "bank_recipients_combined_read" ON "public"."bank_recipients" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "own_admin_membership" ON "public"."business_admins" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "Admins manage business finance entries" ON "public"."business_finance_entries" AS PERMISSIVE FOR ALL TO "authenticated"
  USING ((( SELECT private.is_business_admin_for_rejected_dispositions() AS is_business_admin_for_rejected_dispositions) AND (COALESCE((( SELECT auth.jwt() AS jwt) ->> 'aal'::text), ''::text) = 'aal2'::text)))
  WITH CHECK ((( SELECT private.is_business_admin_for_rejected_dispositions() AS is_business_admin_for_rejected_dispositions) AND (COALESCE((( SELECT auth.jwt() AS jwt) ->> 'aal'::text), ''::text) = 'aal2'::text) AND (created_by = ( SELECT auth.uid() AS uid))));
CREATE POLICY "business_settings_combined_update" ON "public"."business_settings" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('settings'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))))
  WITH CHECK ((( SELECT private.has_business_staff_permission('settings'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "read_settings" ON "public"."business_settings" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
  USING (true);
CREATE POLICY "Admins and staff can read business staff access" ON "public"."business_staff" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR (( SELECT private.is_business_admin_for_rejected_dispositions() AS is_business_admin_for_rejected_dispositions) AND ((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text))));
CREATE POLICY "AAL2 admins update callback requests" ON "public"."callback_requests" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))))
  WITH CHECK ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "Customers create own callback requests" ON "public"."callback_requests" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((user_id = ( SELECT auth.uid() AS uid)) AND (status = 'pending'::text) AND (completed_at IS NULL) AND (handled_by IS NULL) AND ((due_at >= (now() + '47:00:00'::interval)) AND (due_at <= (now() + '49:00:00'::interval)))));
CREATE POLICY "callback_requests_combined_read" ON "public"."callback_requests" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid))))) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "category_read" ON "public"."clothing_categories" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
  USING (true);
CREATE POLICY "clothing_categories_combined_insert" ON "public"."clothing_categories" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((( SELECT private.has_business_staff_permission('catalog'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "clothing_categories_combined_update" ON "public"."clothing_categories" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('catalog'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))))
  WITH CHECK ((( SELECT private.has_business_staff_permission('catalog'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "Admins resolve payment issue reports" ON "public"."payment_issue_reports" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND ( SELECT private.has_business_staff_permission('payments'::text) AS has_business_staff_permission)))
  WITH CHECK ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND ( SELECT private.has_business_staff_permission('payments'::text) AS has_business_staff_permission)));
CREATE POLICY "Customers create own payment issue reports" ON "public"."payment_issue_reports" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((user_id = ( SELECT auth.uid() AS uid)) AND (status = 'open'::text) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = payment_issue_reports.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) AND ((photo_path IS NULL) OR (photo_path ~ (((('^'::text || (( SELECT auth.uid() AS uid))::text) || '/'::text) || (shipment_id)::text) || '/[0-9a-f-]{36}[.](jpg|png|webp)$'::text)))));
CREATE POLICY "payment_issue_reports_combined_read" ON "public"."payment_issue_reports" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND ( SELECT private.has_business_staff_permission('payments'::text) AS has_business_staff_permission)) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "payment_admin_insert" ON "public"."payment_methods" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "payment_admin_update" ON "public"."payment_methods" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))))
  WITH CHECK ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "payment_read" ON "public"."payment_methods" AS PERMISSIVE FOR SELECT TO "anon", "authenticated"
  USING (true);
CREATE POLICY "own_profile_delete" ON "public"."profiles" AS PERMISSIVE FOR DELETE TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "own_profile_insert" ON "public"."profiles" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "own_profile_update" ON "public"."profiles" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));
CREATE POLICY "profiles_combined_read" ON "public"."profiles" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "admin_audit_read" ON "public"."settings_audit" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "archive_delete" ON "public"."shipment_archive" AS PERMISSIVE FOR DELETE TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "archive_insert" ON "public"."shipment_archive" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_archive.shipment_id) AND (s.cancelled OR (EXISTS ( SELECT 1
           FROM shipment_operations o
          WHERE ((o.shipment_id = s.id) AND (o.stage = 'completed'::text))))))))));
CREATE POLICY "archive_read" ON "public"."shipment_archive" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid))))));
CREATE POLICY "shipment_bank_recipients_combined_read" ON "public"."shipment_bank_recipients" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_bank_recipients.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "shipment_items_unified_read" ON "public"."shipment_items" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((private.staff_can_view_shipment(shipment_id) AND private.has_business_staff_permission('shipments'::text)) OR (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_items.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "shipment_operations_combined_insert" ON "public"."shipment_operations" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((private.has_business_staff_permission('shipments'::text) AND private.staff_can_view_shipment(shipment_id)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_operations.shipment_id) AND (NOT s.cancelled)))))));
CREATE POLICY "shipment_operations_combined_update" ON "public"."shipment_operations" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING (((private.has_business_staff_permission('shipments'::text) AND private.staff_can_view_shipment(shipment_id)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))))
  WITH CHECK (((private.has_business_staff_permission('shipments'::text) AND private.staff_can_view_shipment(shipment_id)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_operations.shipment_id) AND (NOT s.cancelled)))))));
CREATE POLICY "shipment_operations_unified_read" ON "public"."shipment_operations" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((private.staff_can_view_shipment(shipment_id) AND (private.has_business_staff_permission('reports'::text) OR private.has_business_staff_permission('shipments'::text) OR private.has_business_staff_permission('customers'::text))) OR (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_operations.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "shipment_photos_unified_read" ON "public"."shipment_photos" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((private.has_business_staff_permission('shipments'::text) AND private.staff_can_view_shipment(shipment_id)) OR (EXISTS ( SELECT 1
   FROM shipments s
  WHERE ((s.id = shipment_photos.shipment_id) AND (s.user_id = ( SELECT auth.uid() AS uid))))) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "shipment_rejected_dispositions_combined_read" ON "public"."shipment_rejected_dispositions" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR ((COALESCE((( SELECT auth.jwt() AS jwt) ->> 'aal'::text), ''::text) = 'aal2'::text) AND ( SELECT private.is_business_admin_for_rejected_dispositions() AS is_business_admin_for_rejected_dispositions)) OR ( SELECT private.has_business_staff_permission('shipments'::text) AS has_business_staff_permission)));
CREATE POLICY "own_shipment_cancel" ON "public"."shipments" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING (((( SELECT auth.uid() AS uid) = user_id) AND (NOT cancelled)))
  WITH CHECK (((( SELECT auth.uid() AS uid) = user_id) AND cancelled));
CREATE POLICY "own_shipment_create" ON "public"."shipments" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((( SELECT auth.uid() AS uid) = user_id) AND (NOT cancelled)));
CREATE POLICY "shipments_unified_read" ON "public"."shipments" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((private.staff_can_view_shipment(id) AND (private.has_business_staff_permission('reports'::text) OR private.has_business_staff_permission('shipments'::text) OR private.has_business_staff_permission('customers'::text))) OR (user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "star_memberships_combined_insert" ON "public"."star_memberships" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK ((( SELECT private.has_business_staff_permission('memberships'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "star_memberships_combined_update" ON "public"."star_memberships" AS PERMISSIVE FOR UPDATE TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('memberships'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))))
  WITH CHECK ((( SELECT private.has_business_staff_permission('memberships'::text) AS has_business_staff_permission) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "star_memberships_unified_read" ON "public"."star_memberships" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('reports'::text) AS has_business_staff_permission) OR ( SELECT private.has_business_staff_permission('customers'::text) AS has_business_staff_permission) OR ( SELECT private.has_business_staff_permission('memberships'::text) AS has_business_staff_permission) OR (user_id = ( SELECT auth.uid() AS uid)) OR (((( SELECT auth.jwt() AS jwt) ->> 'aal'::text) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))))));
CREATE POLICY "star_reward_balances_combined_read" ON "public"."star_reward_balances" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('memberships'::text) AS has_business_staff_permission) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "star_reward_events_combined_read" ON "public"."star_reward_events" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING ((( SELECT private.has_business_staff_permission('memberships'::text) AS has_business_staff_permission) OR (user_id = ( SELECT auth.uid() AS uid))));
CREATE POLICY "AAL2 admins can read payment receipts" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'payment-receipts'::text) AND (name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(receipt|bim-card)$'::text) AND (COALESCE((auth.jwt() ->> 'aal'::text), ''::text) = 'aal2'::text) AND ( SELECT private.is_business_admin_for_rejected_dispositions() AS is_business_admin_for_rejected_dispositions)));
CREATE POLICY "Admins read payment evidence" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'payment-issue-evidence'::text) AND (COALESCE((auth.jwt() ->> 'aal'::text), ''::text) = 'aal2'::text) AND private.has_business_staff_permission('payments'::text)));
CREATE POLICY "Customers read own payment evidence" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'payment-issue-evidence'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text) AND (EXISTS ( SELECT 1
   FROM (payment_issue_reports r
     JOIN shipments s ON ((s.id = r.shipment_id)))
  WHERE ((r.photo_path = objects.name) AND (r.user_id = auth.uid()) AND (s.user_id = auth.uid()))))));
CREATE POLICY "Customers remove own unreferenced garment photos" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated"
  USING (((bucket_id = 'garment-photos'::text) AND (name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[a-z][a-z0-9_-]{0,63}/[0-9a-f-]{36}[.]jpg$'::text) AND (split_part(name, '/'::text, 1) = (( SELECT auth.uid() AS uid))::text) AND (NOT (EXISTS ( SELECT 1
   FROM shipment_photos p
  WHERE (p.object_path = objects.name))))));
CREATE POLICY "Customers remove own unreferenced payment evidence" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated"
  USING (((bucket_id = 'payment-issue-evidence'::text) AND (name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|png|webp)$'::text) AND (split_part(name, '/'::text, 1) = (( SELECT auth.uid() AS uid))::text) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE (((s.id)::text = split_part(objects.name, '/'::text, 2)) AND (s.user_id = ( SELECT auth.uid() AS uid))))) AND (NOT (EXISTS ( SELECT 1
   FROM payment_issue_reports r
  WHERE (r.photo_path = objects.name))))));
CREATE POLICY "Customers upload own payment evidence" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((bucket_id = 'payment-issue-evidence'::text) AND (name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](jpg|png|webp)$'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE (((s.id)::text = (storage.foldername(objects.name))[2]) AND (s.user_id = auth.uid()))))));
CREATE POLICY "Staff can read assigned shipment garment photos" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'garment-photos'::text) AND private.has_business_staff_permission('shipments'::text) AND (EXISTS ( SELECT 1
   FROM shipment_photos p
  WHERE ((p.object_path = objects.name) AND (p.deleted_at IS NULL) AND private.staff_can_view_shipment(p.shipment_id))))));
CREATE POLICY "garment_read_admin" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'garment-photos'::text) AND (( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins a
  WHERE (a.user_id = ( SELECT auth.uid() AS uid)))) AND (EXISTS ( SELECT 1
   FROM shipment_photos p
  WHERE ((p.object_path = objects.name) AND (p.deleted_at IS NULL))))));
CREATE POLICY "garment_read_own" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'garment-photos'::text) AND ((storage.foldername(name))[1] = (auth.uid())::text) AND (EXISTS ( SELECT 1
   FROM (shipment_photos p
     JOIN shipments s ON ((s.id = p.shipment_id)))
  WHERE ((p.object_path = objects.name) AND (p.deleted_at IS NULL) AND (s.user_id = auth.uid()))))));
CREATE POLICY "garment_upload_own" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((bucket_id = 'garment-photos'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) AND (name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[a-z][a-z0-9_-]{0,63}/[0-9a-f-]{36}[.]jpg$'::text)));
CREATE POLICY "receipt_admin_upload" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated"
  WITH CHECK (((bucket_id = 'payment-receipts'::text) AND (( SELECT (auth.jwt() ->> 'aal'::text)) = 'aal2'::text) AND (EXISTS ( SELECT 1
   FROM business_admins
  WHERE (business_admins.user_id = ( SELECT auth.uid() AS uid)))) AND (name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/(receipt|bim-card)$'::text) AND (((split_part(name, '/'::text, 2) = 'receipt'::text) AND (COALESCE((metadata ->> 'mimetype'::text), ''::text) = ANY (ARRAY['application/pdf'::text, 'image/jpeg'::text, 'image/png'::text]))) OR ((split_part(name, '/'::text, 2) = 'bim-card'::text) AND (COALESCE((metadata ->> 'mimetype'::text), ''::text) = ANY (ARRAY['image/jpeg'::text, 'image/png'::text])))) AND (EXISTS ( SELECT 1
   FROM shipments s
  WHERE (((s.id)::text = split_part(objects.name, '/'::text, 1)) AND (s.cancelled = false))))));
CREATE POLICY "receipt_customer_read" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated"
  USING (((bucket_id = 'payment-receipts'::text) AND (name ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/receipt$'::text) AND ( SELECT private.customer_can_read_paid_receipt(split_part(objects.name, '/'::text, 1)) AS customer_can_read_paid_receipt)));

-- Database privileges
REVOKE ALL ON SCHEMA private FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT CREATE, USAGE ON SCHEMA private TO "postgres";
GRANT USAGE ON SCHEMA private TO "authenticated";
REVOKE ALL ON SCHEMA public FROM PUBLIC, "anon", "authenticated", "authenticator", "pg_database_owner", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT CREATE, USAGE ON SCHEMA public TO "pg_database_owner";
GRANT USAGE ON SCHEMA public TO PUBLIC, "anon", "authenticated", "postgres", "service_role";
REVOKE ALL ON SEQUENCE public.admin_action_audit_id_seq, public.settings_audit_id_seq, public.star_reward_events_id_seq FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT SELECT, UPDATE, USAGE ON SEQUENCE public.admin_action_audit_id_seq, public.settings_audit_id_seq, public.star_reward_events_id_seq TO "anon", "authenticated", "postgres", "service_role";
REVOKE ALL ON SEQUENCE private.photo_cleanup_audit_id_seq, private.photo_retention_checks_id_seq FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT SELECT, UPDATE, USAGE ON SEQUENCE private.photo_cleanup_audit_id_seq, private.photo_retention_checks_id_seq TO "postgres";
REVOKE ALL ON TABLE public.clothing_categories, public.payment_methods FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.clothing_categories, public.payment_methods TO "postgres", "service_role";
GRANT INSERT, SELECT, UPDATE ON TABLE public.clothing_categories, public.payment_methods TO "authenticated";
GRANT SELECT ON TABLE public.clothing_categories, public.payment_methods TO "anon";
REVOKE ALL ON TABLE public.app_content, public.business_settings FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.app_content, public.business_settings TO "postgres", "service_role";
GRANT SELECT ON TABLE public.app_content, public.business_settings TO "anon";
GRANT SELECT, UPDATE ON TABLE public.app_content, public.business_settings TO "authenticated";
REVOKE ALL ON TABLE public.business_finance_entries FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.business_finance_entries TO "postgres", "service_role";
GRANT DELETE, INSERT, SELECT, UPDATE ON TABLE public.business_finance_entries TO "authenticated";
REVOKE ALL ON TABLE public.shipment_archive FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.shipment_archive TO "postgres", "service_role";
GRANT DELETE, INSERT, SELECT ON TABLE public.shipment_archive TO "authenticated";
REVOKE ALL ON TABLE public.callback_requests FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.callback_requests TO "postgres", "service_role";
GRANT INSERT, MAINTAIN, SELECT, UPDATE ON TABLE public.callback_requests TO "authenticated";
REVOKE ALL ON TABLE public.account_suspension_requests, public.payment_issue_reports FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.account_suspension_requests, public.payment_issue_reports TO "postgres", "service_role";
GRANT INSERT, MAINTAIN, SELECT ON TABLE public.account_suspension_requests, public.payment_issue_reports TO "authenticated";
REVOKE ALL ON TABLE public.addresses, public.bank_recipients, public.profiles, public.star_memberships FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.addresses, public.bank_recipients, public.profiles, public.star_memberships TO "postgres", "service_role";
GRANT INSERT, SELECT, UPDATE ON TABLE public.addresses, public.bank_recipients, public.profiles, public.star_memberships TO "authenticated";
REVOKE ALL ON TABLE public.app_issue_reports FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.app_issue_reports TO "postgres", "service_role";
GRANT INSERT, SELECT ON TABLE public.app_issue_reports TO "authenticated";
REVOKE ALL ON TABLE public.account_suspensions, public.admin_action_audit, public.star_reward_balances, public.star_reward_events FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.account_suspensions, public.admin_action_audit, public.star_reward_balances, public.star_reward_events TO "postgres", "service_role";
GRANT MAINTAIN, SELECT ON TABLE public.account_suspensions, public.admin_action_audit, public.star_reward_balances, public.star_reward_events TO "authenticated";
REVOKE ALL ON TABLE public.business_admins, public.business_staff, public.settings_audit, public.shipment_bank_recipients, public.shipment_items, public.shipment_photos, public.shipment_rejected_dispositions, public.shipments FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.business_admins, public.business_staff, public.settings_audit, public.shipment_bank_recipients, public.shipment_items, public.shipment_photos, public.shipment_rejected_dispositions, public.shipments TO "postgres", "service_role";
GRANT SELECT ON TABLE public.business_admins, public.business_staff, public.settings_audit, public.shipment_bank_recipients, public.shipment_items, public.shipment_photos, public.shipment_rejected_dispositions, public.shipments TO "authenticated";
REVOKE ALL ON TABLE private.photo_cleanup_audit, private.photo_retention_checks FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE private.photo_cleanup_audit, private.photo_retention_checks TO "postgres";
REVOKE ALL ON TABLE public.shipment_operations, public.shipment_requests FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE public.shipment_operations, public.shipment_requests TO "postgres", "service_role";
REVOKE ALL ON FUNCTION private.customer_can_read_paid_receipt(p_shipment_id text), private.has_business_staff_permission(p_permission text), private.is_business_admin_for_rejected_dispositions(), private.staff_can_view_shipment(p_shipment_id uuid) FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT EXECUTE ON FUNCTION private.customer_can_read_paid_receipt(p_shipment_id text), private.has_business_staff_permission(p_permission text), private.is_business_admin_for_rejected_dispositions(), private.staff_can_view_shipment(p_shipment_id uuid) TO "authenticated", "postgres";
REVOKE ALL ON FUNCTION public.admin_customer_profile_count(), public.admin_list_business_staff(), public.admin_list_customer_names(p_user_ids uuid[], p_search text, p_limit integer), public.admin_shipment_operations(), public.admin_update_business_staff_permissions(p_user_id uuid, p_permissions text[]), public.admin_upsert_shipment_operation(p_operation jsonb), public.calculate_shipment_weighing(p_shipment uuid, p_items jsonb), public.create_callback_request(p_phone text, p_note text), public.customer_shipment_operations(), public.delete_own_account(), public.get_business_staff_access(), public.is_business_admin_for_rejected_dispositions(), public.review_account_suspension_request(p_request uuid, p_decision text, p_note text), public.submit_photo_shipment(p_request uuid, p_address uuid, p_payment text, p_items jsonb, p_counts jsonb, p_photos jsonb), public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text), public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text, p_scope text), public.update_callback_request(p_id uuid, p_status text, p_admin_note text) FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT EXECUTE ON FUNCTION public.admin_customer_profile_count(), public.admin_list_business_staff(), public.admin_list_customer_names(p_user_ids uuid[], p_search text, p_limit integer), public.admin_shipment_operations(), public.admin_update_business_staff_permissions(p_user_id uuid, p_permissions text[]), public.admin_upsert_shipment_operation(p_operation jsonb), public.calculate_shipment_weighing(p_shipment uuid, p_items jsonb), public.create_callback_request(p_phone text, p_note text), public.customer_shipment_operations(), public.delete_own_account(), public.get_business_staff_access(), public.is_business_admin_for_rejected_dispositions(), public.review_account_suspension_request(p_request uuid, p_decision text, p_note text), public.submit_photo_shipment(p_request uuid, p_address uuid, p_payment text, p_items jsonb, p_counts jsonb, p_photos jsonb), public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text), public.submit_shipment_rejected_disposition(p_shipment_id uuid, p_decision text, p_scope text), public.update_callback_request(p_id uuid, p_status text, p_admin_note text) TO "authenticated", "postgres", "service_role";
REVOKE ALL ON FUNCTION private.calculate_shipment_weighing_for_operation(p_shipment uuid, p_items jsonb), private.capture_bank_recipient(), private.guard_payment_reference() FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT EXECUTE ON FUNCTION private.calculate_shipment_weighing_for_operation(p_shipment uuid, p_items jsonb), private.capture_bank_recipient(), private.guard_payment_reference() TO "postgres";
REVOKE ALL ON FUNCTION public.abandoned_photo_candidates(), public.admin_photo_storage_usage(), public.apply_shipment_settings(), public.apply_star_reward_for_completed_shipment(), public.apply_two_failed_shipments_suspension(), public.audit_business_settings(), public.audit_payment_insert(), public.audit_shipment_operation(), public.audit_star_membership(), public.capture_admin_action_audit(), public.capture_legacy_items(), public.check_maintenance(), public.create_shipment_operation_on_shipment_insert(), public.enforce_catalog_weighing(), public.enforce_staff_shipment_operation_limits(), public.guard_operation_cancelled(), public.guard_paid_shipment(), public.guard_shipment_cancellation(), public.has_business_staff_permission(p_permission text), public.photo_retention_candidates(), public.record_photo_cleanup(p_path text, p_reason text, p_outcome text, p_error text), public.require_payment_proof_for_paid_shipment(), public.set_shipment_paid_at(), public.staff_can_view_shipment(p_shipment_id uuid), public.submit_catalog_shipment(p_address uuid, p_payment text, p_items jsonb), public.submit_catalog_shipment_once(p_request uuid, p_address uuid, p_payment text, p_items jsonb), public.sync_legacy_category_prices(), public.validate_categories(), public.validate_payment_method() FROM PUBLIC, "anon", "authenticated", "authenticator", "postgres", "service_role", "supabase_admin", "supabase_auth_admin", "supabase_storage_admin";
GRANT EXECUTE ON FUNCTION public.abandoned_photo_candidates(), public.admin_photo_storage_usage(), public.apply_shipment_settings(), public.apply_star_reward_for_completed_shipment(), public.apply_two_failed_shipments_suspension(), public.audit_business_settings(), public.audit_payment_insert(), public.audit_shipment_operation(), public.audit_star_membership(), public.capture_admin_action_audit(), public.capture_legacy_items(), public.check_maintenance(), public.create_shipment_operation_on_shipment_insert(), public.enforce_catalog_weighing(), public.enforce_staff_shipment_operation_limits(), public.guard_operation_cancelled(), public.guard_paid_shipment(), public.guard_shipment_cancellation(), public.has_business_staff_permission(p_permission text), public.photo_retention_candidates(), public.record_photo_cleanup(p_path text, p_reason text, p_outcome text, p_error text), public.require_payment_proof_for_paid_shipment(), public.set_shipment_paid_at(), public.staff_can_view_shipment(p_shipment_id uuid), public.submit_catalog_shipment(p_address uuid, p_payment text, p_items jsonb), public.submit_catalog_shipment_once(p_request uuid, p_address uuid, p_payment text, p_items jsonb), public.sync_legacy_category_prices(), public.validate_categories(), public.validate_payment_method() TO "postgres", "service_role";
GRANT UPDATE ("announcement", "brand_accent", "brand_primary", "contact_email", "contact_phone", "description", "eyebrow", "headline", "kvkk_text", "logo_url", "maintenance_message", "maintenance_mode", "privacy_text", "shipping_conditions", "shipping_fee", "shipping_provider", "terms_text") ON TABLE public.app_content TO "authenticated";
GRANT UPDATE ("admin_note", "resolved_at", "status") ON TABLE public.app_issue_reports TO "authenticated";
GRANT INSERT ("account_holder", "iban") ON TABLE public.bank_recipients TO "authenticated";
GRANT UPDATE ("account_holder", "iban") ON TABLE public.bank_recipients TO "authenticated";
GRANT UPDATE ("accepting_shipments", "bim_bonus", "bim_bonus_enabled", "bim_bonus_end", "bim_bonus_min_kg", "bim_bonus_start", "maximum_kg", "minimum_kg", "photo_retention_days") ON TABLE public.business_settings TO "authenticated";
GRANT INSERT ("code", "enabled", "label", "sort_order", "unit_price") ON TABLE public.clothing_categories TO "authenticated";
GRANT UPDATE ("enabled", "label", "sort_order", "unit_price") ON TABLE public.clothing_categories TO "authenticated";
GRANT UPDATE ("resolved_at", "status") ON TABLE public.payment_issue_reports TO "authenticated";
GRANT INSERT ("code", "enabled", "label", "sort_order") ON TABLE public.payment_methods TO "authenticated";
GRANT UPDATE ("enabled", "label", "sort_order") ON TABLE public.payment_methods TO "authenticated";
GRANT INSERT ("shipment_id") ON TABLE public.shipment_archive TO "authenticated";
GRANT INSERT ("actual_items", "actual_kg", "shipment_id", "stage", "tracking_number", "updated_at", "weighed_items") ON TABLE public.shipment_operations TO "authenticated";
GRANT SELECT ("actual_items", "actual_kg", "photo_retention_hold", "shipment_id", "stage", "tracking_number", "updated_at") ON TABLE public.shipment_operations TO "authenticated";
GRANT UPDATE ("actual_items", "actual_kg", "stage", "tracking_number", "updated_at", "weighed_items") ON TABLE public.shipment_operations TO "authenticated";
GRANT UPDATE ("cancelled") ON TABLE public.shipments TO "authenticated";
GRANT INSERT ("enabled", "expires_at", "user_id") ON TABLE public.star_memberships TO "authenticated";
GRANT UPDATE ("enabled", "expires_at") ON TABLE public.star_memberships TO "authenticated";

-- Private Storage bucket declarations
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('garment-photos', 'garment-photos', false, 1048576, ARRAY['image/jpeg', 'image/webp']);
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('payment-issue-evidence', 'payment-issue-evidence', false, 8388608, ARRAY['image/jpeg', 'image/png', 'image/webp']);
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('payment-receipts', 'payment-receipts', false, 2097152, ARRAY['application/pdf', 'image/jpeg', 'image/png']);

-- Restore the default validation settings
RESET check_function_bodies;
RESET search_path;
