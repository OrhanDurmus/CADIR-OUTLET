window.businessAdminMode = false;
window.adminStaffPermissions = [];

const staffPermissionOptions = [
  ['reports', 'Genel bakış ve finans raporları'],
  ['shipments', 'Gönderi yönetimi ve dekontlar'],
  ['customers', 'Müşteri görüntüleme'],
  ['memberships', 'Yıldızlı üyelik yönetimi'],
  ['catalog', 'Kategori ve fiyat yönetimi'],
  ['payments', 'Ödeme yöntemleri yönetimi'],
  ['settings', 'Kampanya ve gönderim ayarları'],
  ['branding', 'Marka ve içerik yönetimi']
];

const staffModulePermissions = {
  statistics: 'reports',
  finance: 'reports',
  shipments: 'shipments',
  customers: 'customers',
  stars: 'memberships',
  catalog: 'catalog',
  payments: 'payments',
  campaign: 'settings',
  branding: 'branding',
  pttIntegration: 'shipments',
  staff: 'admin'
};

if (!adminModules.some(([id]) => id === 'staff')) {
  adminModules.push(['staff', '♙ Personel ve yetkiler']);
  const staffSection = document.createElement('div');
  staffSection.id = 'staff';
  document.getElementById('adminContent').append(staffSection);
  const staffButton = document.createElement('button');
  staffButton.type = 'button';
  staffButton.id = 'nav-staff';
  staffButton.textContent = '♙ Personel ve yetkiler';
  staffButton.onclick = () => showAdminModule('staff');
  document.getElementById('adminNav').append(staffButton);
}

window.refreshBusinessStaffNavigation = function () {
  const allowed = adminModules.filter(([id]) => {
    const permission = staffModulePermissions[id];
    return permission === 'admin'
      ? window.businessAdminMode
      : window.businessAdminMode || window.adminStaffPermissions.includes(permission);
  });
  const allowedIds = new Set(allowed.map(([id]) => id));
  for (const [id] of adminModules) {
    const button = document.getElementById('nav-' + id);
    if (button) button.hidden = !allowedIds.has(id);
    const section = document.getElementById(id);
    if (section) section.hidden = true;
  }
  if (allowed.length) showAdminModule(allowed[0][0]);
};

window.resolveBusinessStaffAccess = async function () {
  const previous = JSON.stringify([window.businessAdminMode, window.adminStaffPermissions]);
  const admin = await db.rpc('is_business_admin_for_rejected_dispositions');
  if (admin.error) throw admin.error;

  window.businessAdminMode = admin.data === true;
  if (window.businessAdminMode) {
    window.adminStaffPermissions = [];
  } else {
    const result = await db.rpc('get_business_staff_access');
    if (result.error) throw result.error;
    window.adminStaffPermissions = Array.isArray(result.data) ? result.data.slice().sort() : [];
  }

  const allowed = window.businessAdminMode || window.adminStaffPermissions.length > 0;
  const changed = previous !== JSON.stringify([window.businessAdminMode, window.adminStaffPermissions]);
  if (allowed && changed) window.refreshBusinessStaffNavigation();
  return {
    allowed,
    changed
  };
};

const clearAdminDataBeforeStaff = clearAdminData;
clearAdminData = function () {
  window.businessAdminMode = false;
  window.adminStaffPermissions = [];
  clearAdminDataBeforeStaff();
};

window.loadAdminCustomerProfiles = async function ({ userIds, search, limit = 100 } = {}) {
  if (!window.businessAdminMode) {
    const result = await db.rpc('admin_list_customer_names', {
      p_user_ids: userIds ?? null,
      p_search: search ?? null,
      p_limit: limit
    });
    if (result.error) throw result.error;
    if (!Array.isArray(result.data)) throw new Error('Müşteri adları beklenen biçimde alınamadı.');
    return result.data;
  }

  let query = db.from('profiles').select('user_id,full_name,phone').order('full_name');
  if (userIds) query = query.in('user_id', userIds);
  if (search) query = query.or('full_name.ilike.%' + search + '%,phone.ilike.%' + search + '%');
  const result = await query.limit(limit);
  if (result.error) throw result.error;
  return result.data;
};

async function invokeStaffFunction(body) {
  const result = await db.functions.invoke('admin-create-staff', { body });
  if (result.error) {
    if (result.error.context instanceof Response) {
      const details = await result.error.context.clone().json();
      if (details && typeof details === 'object' && typeof details.error === 'string') {
        throw new Error(details.error);
      }
    }
    throw result.error;
  }
  if (result.data?.error) throw new Error(result.data.error);
  return result.data;
}

async function loadBusinessStaff() {
  const root = document.getElementById('staff');
  root.replaceChildren();

  const heading = document.createElement('h2');
  heading.textContent = 'Personel ve yetkiler';
  root.append(heading);

  const notice = document.createElement('p');
  notice.textContent = 'Yönetici burada personel kullanıcı adı ve şifresi oluşturur; personelin ayrı bir Supabase Auth hesabı açması gerekmez. Şifreler yalnızca güvenli Auth servisine gönderilir. Personel ilk girişte doğrulama uygulamasıyla MFA kurar.';
  root.append(notice);

  const form = document.createElement('form');
  const usernameLabel = document.createElement('label');
  usernameLabel.textContent = 'Kullanıcı adı (3–32 karakter)';
  const username = document.createElement('input');
  username.type = 'text';
  username.required = true;
  username.pattern = '[a-zA-Z0-9][a-zA-Z0-9._\\-]{2,31}';
  username.autocomplete = 'username';
  usernameLabel.append(username);
  form.append(usernameLabel);

  const passwordLabel = document.createElement('label');
  passwordLabel.textContent = 'Şifre (12–128 karakter)';
  const password = document.createElement('input');
  password.type = 'password';
  password.minLength = 12;
  password.maxLength = 128;
  password.required = true;
  password.autocomplete = 'new-password';
  passwordLabel.append(password);
  form.append(passwordLabel);

  const permissionHeading = document.createElement('h3');
  permissionHeading.textContent = 'Verilecek yetkiler';
  form.append(permissionHeading);
  const permissionInputs = new Map();
  for (const [permission, label] of staffPermissionOptions) {
    const wrapper = document.createElement('label');
    const input = document.createElement('input');
    input.type = 'checkbox';
    input.value = permission;
    permissionInputs.set(permission, input);
    wrapper.append(input, document.createTextNode(label));
    form.append(wrapper);
  }

  let editingUserId = null;
  const save = document.createElement('button');
  const cancelEdit = document.createElement('button');
  cancelEdit.type = 'button';
  cancelEdit.textContent = 'Düzenlemeyi iptal et';
  cancelEdit.hidden = true;
  function setCreateMode() {
    editingUserId = null;
    username.disabled = false;
    password.required = true;
    password.value = '';
    passwordLabel.firstChild.textContent = 'Şifre (12–128 karakter)';
    save.textContent = 'Personel oluştur';
    cancelEdit.hidden = true;
  }
  cancelEdit.onclick = setCreateMode;
  save.textContent = 'Personel oluştur';
  form.append(save, cancelEdit);

  form.onsubmit = event => {
    event.preventDefault();
    run(async () => {
      const wasEditing = Boolean(editingUserId);
      const permissions = [...permissionInputs]
        .filter(([, input]) => input.checked)
        .map(([permission]) => permission);
      if (!permissions.length) throw new Error('En az bir yetki seçin.');

      if (editingUserId) {
        const updated = await db.rpc('admin_update_business_staff_permissions', {
          p_user_id: editingUserId,
          p_permissions: permissions
        });
        if (updated.error) throw updated.error;
        if (password.value) {
          await invokeStaffFunction({
            action: 'set-password',
            user_id: editingUserId,
            password: password.value
          });
        }
      } else {
        await invokeStaffFunction({
          action: 'create',
          username: username.value.trim(),
          password: password.value,
          permissions
        });
      }

      form.reset();
      setCreateMode();
      await loadBusinessStaff();
      status(wasEditing ? 'Personel yetkileri güncellendi.' : 'Personel hesabı oluşturuldu.');
    });
  };
  root.append(form);

  const listHeading = document.createElement('h3');
  listHeading.textContent = 'Yetkili personel';
  root.append(listHeading);
  const list = document.createElement('div');
  root.append(list);

  const result = await db.rpc('admin_list_business_staff');
  if (result.error) {
    if (['PGRST202', 'PGRST205', '42P01'].includes(result.error.code)) {
      const setup = document.createElement('p');
      setup.textContent = 'Personel yetki migration dosyalarını ve admin-create-staff Edge Function servisini Supabase projesine kurun.';
      list.append(setup);
      return;
    }
    throw result.error;
  }
  if (!Array.isArray(result.data)) throw new Error('Personel listesi beklenen biçimde alınamadı.');
  if (!result.data.length) {
    const empty = document.createElement('p');
    empty.textContent = 'Henüz personel eklenmedi.';
    list.append(empty);
    return;
  }

  for (const person of result.data) {
    const entry = document.createElement('section');
    const name = document.createElement('strong');
    name.textContent = person.username;
    const grants = document.createElement('p');
    grants.textContent = staffPermissionOptions
      .filter(([permission]) => person.permissions.includes(permission))
      .map(([, label]) => label)
      .join(' · ');
    const edit = document.createElement('button');
    edit.type = 'button';
    edit.textContent = 'Yetkileri / şifreyi düzenle';
    edit.onclick = () => {
      editingUserId = person.user_id;
      username.value = person.username;
      username.disabled = true;
      password.required = false;
      password.value = '';
      passwordLabel.firstChild.textContent = 'Yeni şifre (boş bırakılırsa değişmez)';
      save.textContent = 'Değişiklikleri kaydet';
      cancelEdit.hidden = false;
      for (const [permission, input] of permissionInputs) {
        input.checked = person.permissions.includes(permission);
      }
      username.focus();
    };
    const remove = document.createElement('button');
    remove.type = 'button';
    remove.textContent = 'Personeli kaldır';
    remove.onclick = () => run(async () => {
      if (!confirm(person.username + ' personelinin erişimi kaldırılsın mı? Uygulama tarafından oluşturulan hesaplarda Auth hesabı da silinir.')) return;
      await invokeStaffFunction({ action: 'remove', user_id: person.user_id });
      await loadBusinessStaff();
      status('Personel hesabı ve erişimi kaldırıldı.');
    });
    entry.append(name, grants, edit, remove);
    list.append(entry);
  }
}
