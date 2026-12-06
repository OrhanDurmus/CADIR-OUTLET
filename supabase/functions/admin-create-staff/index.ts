import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.120.0';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS'
};

const allowedPermissions = new Set([
  'reports',
  'shipments',
  'customers',
  'memberships',
  'catalog',
  'payments',
  'settings',
  'branding'
]);

const usernamePattern = /^[a-z0-9][a-z0-9._-]{2,31}$/;
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' }
  });
}

Deno.serve(async request => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (request.method !== 'POST') return respond(405, { error: 'Yalnızca POST isteği kabul edilir.' });

  const authorization = request.headers.get('Authorization');
  if (!authorization?.startsWith('Bearer ')) {
    return respond(401, { error: 'Yönetici oturumu gerekli.' });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    console.error('Staff function is missing Supabase environment configuration.');
    return respond(500, { error: 'Personel oluşturma servisi yapılandırılmamış.' });
  }

  try {
    const token = authorization.slice('Bearer '.length);
    const caller = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { autoRefreshToken: false, persistSession: false }
    });
    const { data: claimsData, error: claimsError } = await caller.auth.getClaims(token);
    if (claimsError || claimsData?.claims?.aal !== 'aal2') {
      return respond(403, { error: 'İşlem için doğrulama uygulamasıyla oturum açın.' });
    }

    const { data: userData, error: userError } = await caller.auth.getUser(token);
    if (userError || !userData.user) {
      return respond(401, { error: 'Yönetici oturumu doğrulanamadı.' });
    }

    const { data: isAdmin, error: roleError } = await caller.rpc(
      'is_business_admin_for_rejected_dispositions'
    );
    if (roleError) {
      console.error('Staff manager authorization check failed:', roleError.message);
      return respond(500, { error: 'Yönetici yetkisi doğrulanamadı.' });
    }
    if (isAdmin !== true) return respond(403, { error: 'Personel işlemi tam yetkili yönetici gerektirir.' });

    let payload: Record<string, unknown>;
    try {
      payload = await request.json();
    } catch {
      return respond(400, { error: 'Geçersiz JSON isteği.' });
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false }
    });

    if (payload.action === 'create') {
      const username = typeof payload.username === 'string' ? payload.username.trim().toLowerCase() : '';
      const password = typeof payload.password === 'string' ? payload.password : '';
      const permissions = payload.permissions;
      const validPermissions = Array.isArray(permissions)
        ? permissions.filter((permission): permission is string =>
          typeof permission === 'string' && allowedPermissions.has(permission))
        : [];
      if (!usernamePattern.test(username)) {
        return respond(400, { error: 'Kullanıcı adı 3–32 karakter olmalı; harf, rakam, nokta, alt çizgi veya tire içerebilir.' });
      }
      if (password.length < 12 || password.length > 128) {
        return respond(400, { error: 'Şifre 12–128 karakter arasında olmalıdır.' });
      }
      if (!Array.isArray(permissions) || permissions.length === 0 || validPermissions.length !== permissions.length) {
        return respond(400, { error: 'En az bir geçerli personel yetkisi seçin.' });
      }

      const existing = await admin
        .from('business_staff')
        .select('user_id')
        .eq('username', username)
        .maybeSingle();
      if (existing.error) {
        console.error('Could not check the staff username:', existing.error.message);
        return respond(500, { error: 'Kullanıcı adı kontrol edilemedi.' });
      }
      if (existing.data) return respond(409, { error: 'Bu kullanıcı adı zaten kullanımda.' });

      const email = `${username}@staff.invalid`;
      const created = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        app_metadata: { staff_managed: true, staff_username: username }
      });
      if (created.error || !created.data.user) {
        return respond(400, { error: created.error?.message || 'Supabase Auth hesabı oluşturulamadı.' });
      }

      const inserted = await admin.from('business_staff').insert({
        user_id: created.data.user.id,
        username,
        email,
        permissions: [...new Set(validPermissions)],
        created_by: userData.user.id
      }).select('user_id').single();

      if (inserted.error) {
        const cleanup = await admin.auth.admin.deleteUser(created.data.user.id);
        if (cleanup.error) {
          console.error('Could not remove the incomplete staff account:', cleanup.error.message);
        }
        return respond(500, { error: 'Personel yetkisi kaydedilemedi; hesap oluşturma geri alındı.' });
      }

      return respond(201, { user_id: inserted.data.user_id, username });
    }

    if (payload.action === 'set-password') {
      const userId = typeof payload.user_id === 'string' ? payload.user_id : '';
      const password = typeof payload.password === 'string' ? payload.password : '';
      if (!uuidPattern.test(userId)) return respond(400, { error: 'Geçersiz personel kimliği.' });
      if (password.length < 12 || password.length > 128) {
        return respond(400, { error: 'Şifre 12–128 karakter arasında olmalıdır.' });
      }
      const staff = await admin.from('business_staff').select('user_id').eq('user_id', userId).maybeSingle();
      if (staff.error) return respond(500, { error: 'Personel kaydı doğrulanamadı.' });
      if (!staff.data) return respond(404, { error: 'Personel kaydı bulunamadı.' });
      const updated = await admin.auth.admin.updateUserById(userId, { password });
      if (updated.error) return respond(400, { error: updated.error.message });
      return respond(200, { user_id: userId, password_updated: true });
    }

    if (payload.action === 'remove') {
      const userId = typeof payload.user_id === 'string' ? payload.user_id : '';
      if (!uuidPattern.test(userId)) return respond(400, { error: 'Geçersiz personel kimliği.' });
      const staff = await admin.from('business_staff').select('user_id').eq('user_id', userId).maybeSingle();
      if (staff.error) return respond(500, { error: 'Personel kaydı doğrulanamadı.' });
      if (!staff.data) return respond(404, { error: 'Personel kaydı bulunamadı.' });
      const adminRecord = await admin.from('business_admins').select('user_id').eq('user_id', userId).maybeSingle();
      if (adminRecord.error) return respond(500, { error: 'Yönetici hesabı doğrulanamadı.' });
      if (adminRecord.data) return respond(403, { error: 'Tam yetkili yönetici hesabı personel olarak kaldırılamaz.' });

      const authUser = await admin.auth.admin.getUserById(userId);
      if (authUser.error || !authUser.data.user) {
        return respond(500, { error: 'Personel Auth hesabı doğrulanamadı.' });
      }
      if (authUser.data.user.app_metadata?.staff_managed === true) {
        const removed = await admin.auth.admin.deleteUser(userId);
        if (removed.error) return respond(500, { error: 'Personel hesabı kaldırılamadı: ' + removed.error.message });
      } else {
        const removed = await admin
          .from('business_staff')
          .delete()
          .eq('user_id', userId)
          .select('user_id')
          .single();
        if (removed.error) return respond(500, { error: 'Personel erişimi kaldırılamadı.' });
      }
      return respond(200, { user_id: userId, removed: true });
    }

    return respond(400, { error: 'Bilinmeyen personel işlemi.' });
  } catch (error) {
    const message = error instanceof Error ? error.message : 'Bilinmeyen hata';
    console.error('Staff management request failed:', message);
    return respond(500, { error: 'Personel işlemi tamamlanamadı: ' + message });
  }
});
