(async () => {
  const contact = document.getElementById('deletion-contact');
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 10000);
  try {
    const config = window.cadirConfig;
    const url = new URL('/rest/v1/app_content', config.url);
    url.search = new URLSearchParams({ select: 'contact_email,contact_phone', id: 'eq.true', limit: '1' });
    const response = await fetch(url, {
      headers: { apikey: config.key }, cache: 'no-store', signal: controller.signal
    });
    if (!response.ok) throw new Error('Support configuration unavailable');
    const [details] = await response.json();
    const email = String(details?.contact_email || '').trim();
    const phone = String(details?.contact_phone || '').trim();
    const links = [];
    if (/^[A-Za-z0-9._+%-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$/.test(email)) {
      const mail = document.createElement('a');
      mail.href = 'mailto:' + encodeURIComponent(email).replace('%40', '@')
        + '?subject=' + encodeURIComponent('Çadır Outlet hesap silme talebi');
      mail.textContent = 'Hesap silme talebi e-postası aç';
      links.push(mail);
    }
    if (/^\+?[0-9 ()-]{7,25}$/.test(phone) && phone.replace(/\D/g, '').length >= 7) {
      const call = document.createElement('a');
      call.href = 'tel:' + phone.replace(/[ ()-]/g, '');
      call.textContent = 'Destek hattını ara';
      if (links.length) links.push(document.createTextNode(' · '));
      links.push(call);
    }
    if (!links.length) {
      contact.textContent = 'Hesap silme destek kanalı henüz yapılandırılmadı.';
      return;
    }
    contact.replaceChildren(...links);
  } catch {
    contact.textContent = 'Destek bilgisi şu anda alınamadı. Bağlantınızı kontrol edip sayfayı yenileyin.';
  } finally {
    clearTimeout(timeout);
  }
})();
