let dispositionStorageReady = true;
let dispositionBusy = false;

approvalBreakdown = function (order) {
  const items = order.items || [];
  const requestedKg = items.reduce((total, item) => total + Number(item.kg || 0), 0);
  const actualItems = order.operation?.actual_items;
  const approved = [];
  let approvedKg = 0;

  if (actualItems) {
    for (const item of items) {
      const actualKg = Math.max(0, Number(actualItems[item.code] || 0));
      const acceptedKg = Math.min(Number(item.kg), actualKg);
      if (acceptedKg > 0) approved.push({ label: item.label, kg: acceptedKg, price: item.price });
      approvedKg += acceptedKg;
    }
  } else if (order.operation?.actual_kg != null) {
    approvedKg = Math.min(requestedKg, Math.max(0, Number(order.operation.actual_kg)));
  }

  return {
    approved,
    approvedKg,
    rejectedKg: Math.max(0, requestedKg - approvedKg)
  };
};

const loadAccountOrdersBeforeDisposition = loadAccountOrders;
loadAccountOrders = async function () {
  await loadAccountOrdersBeforeDisposition();
  const uid = account?.id;
  if (!uid || !orders.length) return;

  const result = await db
    .from('shipment_rejected_dispositions')
    .select('shipment_id,decision,return_scope,approved_kg,rejected_kg,created_at')
    .in('shipment_id', orders.map(order => order.id));

  if (account?.id !== uid) return;
  if (result.error) {
    if (result.error.code === '42P01' || result.error.code === 'PGRST205' || result.error.code === 'PGRST204') {
      dispositionStorageReady = false;
      return;
    }
    throw result.error;
  }

  dispositionStorageReady = true;
  const decisions = new Map(result.data.map(item => [item.shipment_id, item]));
  orders = orders.map(order => ({ ...order, disposition: decisions.get(order.id) || null }));
};

async function submitRejectedDisposition(decision, returnScope = 'rejected') {
  const order = orders[selected];
  if (!account || !order || !['return', 'waive'].includes(decision) || dispositionBusy) return;

  const split = approvalBreakdown(order);
  if (order.disposition) return;
  if (split.rejectedKg <= 0) return alert('Bu gönderide onaylanmamış ürün bulunmuyor.');
  if (!['rejected', 'all'].includes(returnScope) || (decision === 'waive' && returnScope !== 'rejected')) return;
  if (!dispositionStorageReady) {
    return alert('İade/feragat özelliğinin veritabanı kurulumu henüz tamamlanmadı. Lütfen daha sonra tekrar deneyin.');
  }

  const message = decision === 'return' && returnScope === 'all'
    ? 'Tüm ' + (split.approvedKg + split.rejectedKg).toFixed(2) + ' kg gönderi için iade talebi oluşturulsun mu? Onaylanan ' + split.approvedKg.toFixed(2) + ' kg da talebe dahildir; işletme satış/ödeme ve iade işlemlerini bu talebe göre düzenleyecek.'
    : decision === 'return'
    ? 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg ürün satış/ödeme kapsamında kalacak. Yalnızca onaylanmayan ' + split.rejectedKg.toFixed(2) + ' kg için iade talebi oluşturulsun mu? Talep işletmeye iletilecek; ürünün gönderimini işletme düzenleyecek.'
    : 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg ürün satış/ödeme kapsamında kalacak. Yalnızca onaylanmayan ' + split.rejectedKg.toFixed(2) + ' kg üründen feragat etmek istediğinize emin misiniz? Bu tercih sonradan değiştirilemez.';
  if (decision === 'waive' && !confirm(message)) return false;

  dispositionBusy = true;
  try {
    const result = await db.rpc('submit_shipment_rejected_disposition', {
      p_shipment_id: order.id,
      p_decision: decision,
      p_scope: returnScope
    });
    if (result.error) throw result.error;
    await loadAccountOrders();
    render();
    return true;
  } catch (error) {
    alert('Tercihiniz kaydedilemedi: ' + (error.message || 'Bilinmeyen hata'));
    return false;
  } finally {
    dispositionBusy = false;
  }
}

function openRejectedReturnDialog() {
  const order = orders[selected];
  if (!order || dispositionBusy) return;
  const split = approvalBreakdown(order);
  if (split.rejectedKg <= 0) return;

  const totalKg = split.approvedKg + split.rejectedKg;
  let scope = 'rejected';
  const dialog = document.createElement('dialog');
  dialog.setAttribute('aria-labelledby', 'returnDialogTitle');
  dialog.style.cssText = 'max-width:min(520px,calc(100vw - 32px));width:100%;border:1px solid #52694f;border-radius:16px;background:#192820;color:#f8f4e9;padding:20px';
  const title = document.createElement('h2');
  title.id = 'returnDialogTitle';
  title.textContent = 'İade kapsamını seç';

  const tabs = document.createElement('div');
  tabs.setAttribute('role', 'tablist');
  tabs.style.cssText = 'display:grid;grid-template-columns:1fr 1fr;gap:8px';
  const rejectedTab = document.createElement('button');
  rejectedTab.type = 'button';
  rejectedTab.setAttribute('role', 'tab');
  rejectedTab.textContent = 'Onaylanmayanlar (' + split.rejectedKg.toFixed(2) + ' kg)';
  const allTab = document.createElement('button');
  allTab.type = 'button';
  allTab.setAttribute('role', 'tab');
  allTab.textContent = 'Tüm gönderi (' + totalKg.toFixed(2) + ' kg)';
  tabs.append(rejectedTab, allTab);

  const summary = document.createElement('p');
  const note = document.createElement('p');
  const confirmButton = document.createElement('button');
  confirmButton.type = 'button';
  const cancelButton = document.createElement('button');
  cancelButton.type = 'button';
  cancelButton.textContent = 'Vazgeç';
  cancelButton.style.cssText = 'background:transparent;color:#e5bd65;border:1px solid #826d45';

  const chooseScope = nextScope => {
    scope = nextScope;
    rejectedTab.classList.toggle('active', scope === 'rejected');
    allTab.classList.toggle('active', scope === 'all');
    rejectedTab.setAttribute('aria-selected', String(scope === 'rejected'));
    allTab.setAttribute('aria-selected', String(scope === 'all'));
    for (const [tab, active] of [[rejectedTab, scope === 'rejected'], [allTab, scope === 'all']]) {
      tab.style.background = active ? '#e5bd65' : '#25352b';
      tab.style.color = active ? '#101a15' : '#f8f4e9';
      tab.style.border = active ? '0' : '1px solid #52694f';
    }
    if (scope === 'rejected') {
      summary.textContent = 'İade talebi yalnızca onaylanmayan ' + split.rejectedKg.toFixed(2) + ' kg ürünü kapsar.';
      note.textContent = 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg ürün satış/ödeme kapsamında kalır.';
    } else {
      summary.textContent = 'İade talebi gönderinin tamamını, toplam ' + totalKg.toFixed(2) + ' kg ürünü kapsar.';
      note.textContent = 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg da iade talebine dahildir. İşletmeden bu miktar için satış/ödeme akışını durdurup iade sürecini düzenlemesini talep etmiş olursun.';
    }
    confirmButton.textContent = scope === 'all'
      ? 'Tüm gönderi için iade talebi oluştur'
      : 'Onaylanmayanlar için iade talebi oluştur';
  };

  rejectedTab.onclick = () => chooseScope('rejected');
  allTab.onclick = () => chooseScope('all');
  cancelButton.onclick = () => dialog.close();
  confirmButton.onclick = async () => {
    confirmButton.disabled = true;
    rejectedTab.disabled = true;
    allTab.disabled = true;
    const saved = await submitRejectedDisposition('return', scope);
    if (saved) {
      dialog.close();
      dialog.remove();
    } else {
      confirmButton.disabled = false;
      rejectedTab.disabled = false;
      allTab.disabled = false;
    }
  };

  dialog.addEventListener('click', event => {
    if (event.target === dialog) dialog.close();
  });
  dialog.addEventListener('close', () => dialog.remove(), { once: true });
  const shippingNotice = document.createElement('p');
  shippingNotice.className = 'notice';
  shippingNotice.textContent = 'İade kargo ücreti müşteriye aittir. Kesin masraf ve iade yöntemi için işletmeden bilgi alın. Bu talep otomatik ücret tahsilatı veya kargo işlemi başlatmaz.';
  dialog.append(title, tabs, summary, note, shippingNotice, confirmButton, cancelButton);
  document.body.append(dialog);
  chooseScope(scope);
  dialog.showModal();
  rejectedTab.focus();
}

function renderRejectedDisposition() {
  if (page !== 'detail' || !account) return;
  const order = orders[selected];
  const approvalPanel = document.querySelector('#app .approval-tabs');
  if (!order || !approvalPanel || document.getElementById('rejectedDisposition')) return;

  const split = approvalBreakdown(order);
  if (split.rejectedKg <= 0) return;

  const panel = document.createElement('section');
  panel.id = 'rejectedDisposition';
  panel.className = 'panel';
  const heading = document.createElement('h3');
  heading.textContent = 'Onaylanmayan ürünler için tercih';
  panel.append(heading);

  const approvedLine = document.createElement('p');
  approvedLine.textContent = order.disposition?.decision === 'return' && order.disposition.return_scope === 'all'
    ? 'Onaylanan: ' + split.approvedKg.toFixed(2) + ' kg — tüm gönderi iade talebine dahil; işletme satış/ödeme akışını düzenleyecek.'
    : 'Onaylanan: ' + split.approvedKg.toFixed(2) + ' kg — satış/ödeme kapsamında kalır.';
  const rejectedLine = document.createElement('p');
  rejectedLine.textContent = order.disposition?.decision === 'return' && order.disposition.return_scope === 'all'
    ? 'Onaylanmayan: ' + split.rejectedKg.toFixed(2) + ' kg — tüm gönderi iade talebine dahil.'
    : 'Onaylanmayan: ' + split.rejectedKg.toFixed(2) + ' kg — aşağıdaki tercih yalnızca bu miktar için geçerlidir.';
  panel.append(approvedLine, rejectedLine);
  const consentNotice = document.createElement('p');
  consentNotice.textContent = 'İade kargo ücreti müşteriye aittir. Tercih bildirmemeniz feragat anlamına gelmez.';
  panel.append(consentNotice);

  if (order.disposition) {
    const message = document.createElement('p');
    message.textContent = order.disposition.decision === 'return'
      ? order.disposition.return_scope === 'all'
        ? 'Tüm gönderi için iade talebiniz oluşturuldu. Onaylanan miktar da talebe dahildir; işletme talebi işleme alacak.'
        : 'Onaylanmayan ürünler için iade talebiniz oluşturuldu. Onaylanan miktar satış/ödeme kapsamında kalır.'
      : 'Onaylanmayan ürünler için feragat tercihiniz kaydedildi.';
    panel.append(message);
  } else if (!['weighed', 'completed'].includes(order.operation?.stage)) {
    const message = document.createElement('p');
    message.textContent = 'Tercih oluşturmak için gönderinin tartım ve kontrolünün tamamlanması gerekiyor.';
    panel.append(message);
  } else if (!dispositionStorageReady) {
    const message = document.createElement('p');
    message.textContent = 'İade/feragat işlemi veritabanı kurulumu tamamlandıktan sonra kullanılabilir.';
    panel.append(message);
  } else {
    const returnButton = document.createElement('button');
    returnButton.type = 'button';
    returnButton.textContent = 'İade kapsamını seç';
    returnButton.disabled = dispositionBusy;
    returnButton.onclick = openRejectedReturnDialog;
    const waiveButton = document.createElement('button');
    waiveButton.type = 'button';
    waiveButton.textContent = 'Onaylanmayanlardan feragat et';
    waiveButton.disabled = dispositionBusy;
    waiveButton.onclick = () => submitRejectedDisposition('waive');
    panel.append(returnButton, waiveButton);
  }

  approvalPanel.after(panel);
}

new MutationObserver(renderRejectedDisposition).observe(document.getElementById('app'), {
  childList: true,
  subtree: true
});
