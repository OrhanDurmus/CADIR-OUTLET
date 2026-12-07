/* CADIR-OUTLET customer request center. Loaded after the legacy customer application script. */
(() => {
  // Keep the customer-facing experience disabled until the business explicitly approves launch.
  const CUSTOMER_EXPERIENCE_ENABLED = false;
  if (!CUSTOMER_EXPERIENCE_ENABLED) return;

  const escHtml = value => String(value ?? '').replace(/[&<>"']/g, c => ({
    '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'
  }[c]));
  const openStatuses = new Set(['new','queued','in_progress']);
  const statusLabels = {
    new:'Yeni talep', queued:'İşlem sırası bekliyor', in_progress:'İnceleniyor',
    resolved:'Çözüldü', rejected:'Reddedildi', approved:'Onaylandı', cancelled:'İptal edildi'
  };
  const typeLabels = {
    call:'Beni arayın', payment_issue:'Ödeme sorunu', app_issue:'Uygulama sorunu',
    suspension_appeal:'Askı kaldırma başvurusu', general:'Genel talep'
  };
  let customerStatus = null;
  let membership = null;
  let minimumMembershipKg = 10;
  let requestRows = [];
  let requestLoading = false;
  let requestError = '';
  let requestBusy = false;
  let preferredRequestType = null;

  async function loadCustomerMeta() {
    if (!account?.id) { customerStatus = null; membership = null; return; }
    const uid = account.id;
    const [statusResult, membershipResult, settingsResult] = await Promise.all([
      db.from('customer_account_status').select('status,reason,suspended_at').maybeSingle(),
      db.from('star_memberships').select('enabled,expires_at,star_count,eligible_kg').maybeSingle(),
      db.from('business_settings').select('star_membership_min_kg').eq('id', true).maybeSingle()
    ]);
    if (account?.id !== uid) return;
    if (statusResult.error && !['42P01','PGRST205','PGRST204'].includes(statusResult.error.code)) throw statusResult.error;
    if (membershipResult.error && !['42703','PGRST204','42P01','PGRST205'].includes(membershipResult.error.code)) throw membershipResult.error;
    customerStatus = statusResult.data || null;
    membership = membershipResult.data || null;
    minimumMembershipKg = Number(settingsResult.data?.star_membership_min_kg || 10);
  }

  async function loadCustomerRequests() {
    if (!account?.id || requestLoading) return;
    const uid = account.id;
    requestLoading = true;
    requestError = '';
    try {
      const result = await db.from('customer_requests')
        .select('id,request_type,subject,message,status,admin_note,created_at,updated_at,closed_at')
        .eq('user_id', uid)
        .order('created_at', { ascending: false });
      if (account?.id !== uid) return;
      if (result.error) throw result.error;
      requestRows = result.data || [];
    } catch (error) {
      requestError = error.message || 'Talepler yüklenemedi.';
      requestRows = [];
    } finally {
      requestLoading = false;
    }
  }

  function membershipCard() {
    if (!account) return '';
    const active = Boolean(membership?.enabled && (!membership.expires_at || Date.parse(membership.expires_at) > Date.now()));
    const earned = Math.max(0, Number(membership?.eligible_kg || 0));
    const pct = active ? 100 : Math.min(100, earned / Math.max(0.01, minimumMembershipKg) * 100);
    const label = active ? '★ Yıldızlı Üye' : earned.toFixed(2).replace('.', ',') + ' / ' + minimumMembershipKg + ' kg firesiz gönderim';
    return '<section class="panel" id="customerMembershipCard" style="border-color:#8c7341">' +
      '<h3 style="margin:0 0 8px;color:#e5bd65">Yıldız üyelik</h3>' +
      '<p style="margin:0 0 8px">' + escHtml(label) + '</p>' +
      '<progress max="100" value="' + pct.toFixed(1) + '" style="width:100%;accent-color:#d4af37"></progress>' +
      '<small>' + (active ? 'Yıldız üyeliğiniz aktif.' : 'Toplam firesiz gönderim kilogramınız birikimli hesaplanır.') + '</small>' +
      '</section>';
  }

  function requestStatusProgress(row) {
    if (row.request_type !== 'suspension_appeal') return '';
    const steps = [
      ['new','Başvuru alındı'],['queued','İşlem sırası'],['in_progress','İnceleniyor'],
      ['approved','Onaylandı']
    ];
    const rejected = row.status === 'rejected';
    const index = row.status === 'approved' ? 3 : row.status === 'rejected' ? 3 : Math.max(0, steps.findIndex(s => s[0] === row.status));
    return '<div style="margin-top:10px"><div style="display:flex;justify-content:space-between;gap:6px;font-size:11px;color:#b9c2b8">' +
      steps.map((s,i) => '<span style="flex:1;text-align:center;color:' + (i <= index ? '#e5bd65' : '#89948a') + '">' + escHtml(s[1]) + '</span>').join('') +
      '</div><div style="height:7px;background:#394239;border-radius:99px;overflow:hidden;margin-top:7px"><div style="height:100%;width:' + (row.status === 'rejected' ? '100' : (index / 3 * 100)) + '%;background:' + (rejected ? '#c46b5b' : '#d4af37') + '"></div></div>' +
      (rejected ? '<small style="color:#ffb1a1">Başvurunuz reddedildi.</small>' : '') + '</div>';
  }

  function requestCard(row) {
    return '<section class="panel"><div class="line" style="padding-top:0"><b>' +
      escHtml(typeLabels[row.request_type] || 'Genel talep') + '</b><small>' +
      escHtml(statusLabels[row.status] || row.status) + '</small></div><h3 style="margin:8px 0">' +
      escHtml(row.subject) + '</h3><p style="white-space:pre-wrap">' + escHtml(row.message) + '</p>' +
      '<small>' + new Date(row.created_at).toLocaleString('tr-TR') + '</small>' +
      (row.admin_note ? '<div style="border-top:1px solid #414b40;margin-top:10px;padding-top:10px"><b>Yönetici notu</b><p>' + escHtml(row.admin_note) + '</p></div>' : '') +
      requestStatusProgress(row) + '</section>';
  }

  function requestCenterMarkup() {
    if (!account) return '<h1>Destek ve taleplerim</h1><section class="panel">Talep oluşturmak için giriş yapın.</section>';
    const openCount = requestRows.filter(row => openStatuses.has(row.status)).length;
    const suspended = customerStatus?.status === 'suspended';
    const options = (suspended
      ? '<option value="suspension_appeal" ' + (preferredRequestType === 'suspension_appeal' ? 'selected' : '') + '>Askı kaldırma başvurusu</option>'
      : '') + '<option value="call" ' + (preferredRequestType === 'call' ? 'selected' : '') + '>Beni arayın</option><option value="payment_issue">Ödeme sorunu</option><option value="app_issue">Uygulama sorunu</option><option value="general">Genel talep</option>';
    return '<h1>Destek ve taleplerim</h1>' +
      (suspended ? '<section class="panel" id="customerSuspensionNotice" style="border-color:#b56a50"><b style="color:#ffb1a1">Hesabınız askıya alınmış</b><p>' + escHtml(customerStatus.reason || 'Gönderi işlemleriniz geçici olarak durduruldu.') + '</p><small>Yeni gönderi oluşturamazsınız. Askı kaldırma başvurusu yapabilir ve diğer destek taleplerinizi iletebilirsiniz.</small></section>' : '') +
      '<section class="panel"><div class="line"><b>Açık talepler</b><b class="gold">' + openCount + ' / 2</b></div>' +
      '<progress max="2" value="' + openCount + '" style="width:100%;accent-color:#d4af37"></progress>' +
      '<p>' + (openCount >= 2 ? 'İki açık talep sınırına ulaştınız. Yeni talep oluşturmak için mevcut taleplerinizden biri kapatılmalıdır.' : 'Aranma, ödeme, uygulama sorunu ve genel talepler aynı limite dahildir.') + '</p>' +
      '<form id="customerRequestForm"><label>Talep türü<select id="customerRequestType" required style="display:block;width:100%;padding:12px;margin-top:7px;border-radius:10px;background:#101511;color:#f8f4e9;border:1px solid #647263">' + options + '</select></label>' +
      '<label>Başlık<input id="customerRequestSubject" maxlength="120" minlength="3" required placeholder="Talebinizin konusu" style="display:block;width:100%;padding:12px;margin-top:7px;border-radius:10px;background:#101511;color:#f8f4e9;border:1px solid #647263"></label>' +
      '<label>Açıklama<textarea id="customerRequestMessage" maxlength="3000" minlength="3" required rows="4" placeholder="Talebinizi açıklayın" style="display:block;width:100%;padding:12px;margin-top:7px;border-radius:10px;background:#101511;color:#f8f4e9;border:1px solid #647263"></textarea></label>' +
      '<button type="submit" ' + (openCount >= 2 || requestBusy ? 'disabled' : '') + '>Talep oluştur</button><p id="customerRequestFeedback" role="status"></p></form></section>' +
      '<h2>Talep geçmişim</h2>' +
      (requestError ? '<section class="panel"><p>' + escHtml(requestError) + '</p><button id="customerRequestRetry">Tekrar dene</button></section>' : '') +
      (requestLoading ? '<section class="panel">Talepler yükleniyor…</section>' : requestRows.length ? requestRows.map(requestCard).join('') : '<section class="panel">Henüz talebiniz bulunmuyor.</section>') +
      '<button type="button" id="customerRequestBack" style="background:transparent;color:#e5bd65;border:1px solid #8c7341">Hesabıma dön</button>';
  }

  async function refreshRequestCenter() {
    await Promise.all([loadCustomerMeta(), loadCustomerRequests()]);
    if (page !== 'requests') return;
    const main = document.querySelector('#app main');
    if (!main) return;
    main.innerHTML = requestCenterMarkup();
    const form = document.getElementById('customerRequestForm');
    if (form) form.onsubmit = async event => {
      event.preventDefault();
      if (requestBusy || !account) return;
      const feedback = document.getElementById('customerRequestFeedback');
      const type = document.getElementById('customerRequestType').value;
      const subject = document.getElementById('customerRequestSubject').value.trim();
      const message = document.getElementById('customerRequestMessage').value.trim();
      if (subject.length < 3 || message.length < 3) { feedback.textContent = 'Başlık ve açıklama en az 3 karakter olmalı.'; return; }
      requestBusy = true;
      feedback.textContent = 'Talebiniz kaydediliyor…';
      try {
        const result = await db.from('customer_requests').insert({
          user_id: account.id, request_type: type, subject, message
        }).select('id').single();
        if (result.error) throw result.error;
        requestBusy = false;
        await refreshRequestCenter();
      } catch (error) {
        requestBusy = false;
        feedback.textContent = error.message || 'Talep oluşturulamadı.';
      }
    };
    document.getElementById('customerRequestRetry')?.addEventListener('click', refreshRequestCenter);
    document.getElementById('customerRequestBack')?.addEventListener('click', () => go('profile'));
  }

  const originalProfileView = profileView;
  profileView = function () {
    return membershipCard() +
      (customerStatus?.status === 'suspended'
        ? '<section class="panel" style="border-color:#b56a50"><b style="color:#ffb1a1">Hesabınız askıya alınmış</b><p>' + escHtml(customerStatus.reason || '') + '</p><button onclick="openCustomerRequestCenter()">Askı kaldırma başvurusu</button></section>'
        : '') +
      '<section class="panel"><h3>Destek merkezi</h3><p>Aranma, ödeme, uygulama ve diğer taleplerinizi buradan takip edin.</p><button onclick="openCustomerCallRequest()">Beni arayın</button><button onclick="openCustomerRequestCenter()">Taleplerim / Destek →</button></section>' +
      originalProfileView();
  };

  const originalRender = render;
  render = function () {
    const currentPage = page;
    if (currentPage === 'requests') {
      page = 'home';
      originalRender();
      page = currentPage;
      const main = document.querySelector('#app main');
      if (main) main.innerHTML = '<h1>Destek ve taleplerim</h1><section class="panel">Talepler yükleniyor…</section>';
      refreshRequestCenter().catch(error => {
        requestError = error.message || 'Talepler yüklenemedi.';
        const mainNode = document.querySelector('#app main');
        if (mainNode) mainNode.innerHTML = requestCenterMarkup();
      });
    } else {
      originalRender();
    }

    const nav = document.querySelector('#app nav');
    if (nav && !document.getElementById('customerRequestsNav')) {
      const button = document.createElement('button');
      button.id = 'customerRequestsNav';
      button.type = 'button';
      button.innerHTML = '<span aria-hidden="true">☷</span><span>Destek</span>';
      button.onclick = () => go('requests');
      nav.append(button);
    }
    const requestNav = document.getElementById('customerRequestsNav');
    if (requestNav) requestNav.classList.toggle('active', currentPage === 'requests');
  };

  const originalGo = go;
  go = function (nextPage) {
    if (nextPage === 'requests' && !account) {
      alert('Taleplerinizi görüntülemek için önce giriş yapın.');
      return;
    }
    if (nextPage === 'sell' && customerStatus?.status === 'suspended') {
      alert('Hesabınız askıya alınmış. Yeni gönderi oluşturmak için askı kaldırma başvurusu yapın.');
      return;
    }
    return originalGo(nextPage);
  };

  window.openCustomerRequestCenter = () => go('requests');
  window.openCustomerCallRequest = () => { preferredRequestType = 'call'; go('requests'); };

  const originalLoadAccountData = loadAccountData;
  loadAccountData = async function (options) {
    await originalLoadAccountData(options);
    try {
      await loadCustomerMeta();
      if (page === 'profile') render();
    } catch (error) {
      console.warn('Müşteri destek/üyelik özeti yüklenemedi:', error);
    }
  };

  db.auth.onAuthStateChange((_event, session) => {
    if (!session?.user) {
      customerStatus = null;
      membership = null;
      requestRows = [];
    }
  });
  db.auth.getUser().then(({data}) => {
    if (data?.user && account?.id === data.user.id) {
      loadCustomerMeta().then(() => { if (page === 'profile') render(); }).catch(console.warn);
    }
  }).catch(console.warn);
  setInterval(async () => {
    if (!account?.id) return;
    try {
      if (page === 'requests') {
        await refreshRequestCenter();
        return;
      }
      if (page !== 'profile') return;
      await loadCustomerMeta();
      const card = document.getElementById('customerMembershipCard');
      if (card) card.outerHTML = membershipCard();
      let notice = document.getElementById('customerSuspensionNotice');
      if (customerStatus?.status === 'suspended') {
        if (!notice) {
          notice = document.createElement('section');
          notice.id = 'customerSuspensionNotice';
          notice.className = 'panel';
          notice.style.borderColor = '#b56a50';
          const title = document.createElement('b');
          title.style.color = '#ffb1a1';
          title.textContent = 'Hesabınız askıya alınmış';
          const message = document.createElement('p');
          message.textContent = customerStatus.reason || 'Gönderi işlemleriniz geçici olarak durduruldu.';
          const appeal = document.createElement('button');
          appeal.textContent = 'Askı kaldırma başvurusu';
          appeal.onclick = () => openCustomerRequestCenter();
          notice.append(title, message, appeal);
          document.getElementById('customerMembershipCard')?.after(notice);
        } else {
          const message = notice.querySelector('p');
          if (message) message.textContent = customerStatus.reason || 'Gönderi işlemleriniz geçici olarak durduruldu.';
        }
      } else if (notice) {
        notice.remove();
      }
    } catch (error) {
      console.warn('Müşteri talep/üyelik durumu yenilenemedi:', error);
    }
  }, 30000);
})();