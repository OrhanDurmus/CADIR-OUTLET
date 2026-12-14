drop policy if exists "Staff can read app content" on public.app_content;
drop policy if exists "Staff can read business settings" on public.business_settings;
drop policy if exists "Staff can read clothing categories" on public.clothing_categories;

notify pgrst, 'reload schema';
