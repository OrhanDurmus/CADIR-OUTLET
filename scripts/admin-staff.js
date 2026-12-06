window.adminStaffMode = false;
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
      ? window.adminStaffMode
      : window.adminStaffMode || window.adminStaffPermissions.includes(permission);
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
  const previous = JSON.stringify([window.adminStaffMode, window.adminStaffPermissions]);
  const admin = await db.rpc('is_business_admin_for_rejected_dispositions');
  if (admin.error) throw admin.error;

  window.adminStaffMode = admin.data === true;
  if (window.adminStaffMode) {
    window.adminStaffPermissions = [];
  } else {
    const result = await db.rpc('get_business_staff_access');
    if (result.error) throw result.error;
    window.adminStaffPermissions = Array.isArray(result.data) ? result.data.slice().sort() : [];
  }

  const allowed = window.adminStaffMode || window.adminStaffPermissions.length > 0;
  const changed = previous !== JSON.stringify([window.adminStaffMode, window.adminStaffPermissions]);
  if (allowed && changed) window.refreshBusinessStaffNavigation();
  return {
    allowed,
    changed
  };
};

const clearAdminDataBeforeStaff = clearAdminData;
clearAdminData = function () {
  window.adminStaffMode = false;
  window.adminStaffPermissions = [];
  clearAdminDataBeforeStaff();
};

async function loadBusinessStaff() {
  const root = document.getElementById('staff');
  root.replaceChildren();

  const heading = document.createElement('h2');
  heading.textContent = 'Personel ve yetkiler';
  root.append(heading);

  const notice = document.createElement('p');
  notice.textContent = 'Bu ekran, Supabase Auth’ta hesabı bulunan ve e-posta adresini doğrulamış personele panel erişimi verir. Personel hesabı önce oluşturmalıdır; bu ekran davet veya parola oluşturmaz. Her personelin girişte doğrulama uygulaması kurması gerekir.';
  root.append(notice);

  const form = document.createElement('form');
  const emailLabel = document.createElement('label');
  emailLabel.textContent = 'Personelin kayıtlı e-posta adresi';
  const email = document.createElement('input');
  email.type = 'email';
  email.required = true;
  email.autocomplete = 'email';
  emailLabel.append(email);
  form.append(emailLabel);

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

  const save = document.createElement('button');
  save.textContent = 'Personel ekle / yetkileri güncelle';
  form.append(save);
  form.onsubmit = event => {
    event.preventDefault();
    run(async () => {
      const permissions = [...permissionInputs]
        .filter(([, input]) => input.checked)
        .map(([permission]) => permission);
      if (!permissions.length) throw new Error('En az bir yetki seçin.');
      const result = await db.rpc('admin_upsert_business_staff_by_email', {
        p_email: email.value.trim(),
        p_permissions: permissions
      });
      if (result.error) throw result.error;
      form.reset();
      await loadBusinessStaff();
      status('Personel yetkileri kaydedildi.');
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
      setup.textContent = 'Personel yönetimini açmak için supabase/migrations/20261206102000_business_staff_permissions.sql migration dosyasını çalıştırın.';
      list.append(setup);
      return;
    }
    throw result.error;
  }
  if (!result.data.length) {
    const empty = document.createElement('p');
    empty.textContent = 'Henüz personel eklenmedi.';
    list.append(empty);
    return;
  }

  for (const person of result.data) {
    const entry = document.createElement('section');
    const name = document.createElement('strong');
    name.textContent = person.email;
    const grants = document.createElement('p');
    grants.textContent = staffPermissionOptions
      .filter(([permission]) => person.permissions.includes(permission))
      .map(([, label]) => label)
      .join(' · ');
    const edit = document.createElement('button');
    edit.type = 'button';
    edit.textContent = 'Yetkileri düzenle';
    edit.onclick = () => {
      email.value = person.email;
      for (const [permission, input] of permissionInputs) {
        input.checked = person.permissions.includes(permission);
      }
      email.focus();
    };
    const remove = document.createElement('button');
    remove.type = 'button';
    remove.textContent = 'Erişimi kaldır';
    remove.onclick = () => run(async () => {
      if (!confirm(person.email + ' personelinin yönetim paneli erişimi kaldırılsın mı?')) return;
      const removed = await db.rpc('admin_remove_business_staff', { p_user_id: person.user_id });
      if (removed.error) throw removed.error;
      await loadBusinessStaff();
      status('Personel erişimi kaldırıldı.');
    });
    entry.append(name, grants, edit, remove);
    list.append(entry);
  }
}
