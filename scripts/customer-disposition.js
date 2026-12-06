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
    .select('shipment_id,decision,approved_kg,rejected_kg,created_at')
    .in('shipment_id', orders.map(order => order.id));

  if (account?.id !== uid) return;
  if (result.error) {
    if (result.error.code === '42P01' || result.error.code === 'PGRST205') {
      dispositionStorageReady = false;
      return;
    }
    throw result.error;
  }

  dispositionStorageReady = true;
  const decisions = new Map(result.data.map(item => [item.shipment_id, item]));
  orders = orders.map(order => ({ ...order, disposition: decisions.get(order.id) || null }));
};

async function submitRejectedDisposition(decision) {
  const order = orders[selected];
  if (!account || !order || !['return', 'waive'].includes(decision) || dispositionBusy) return;

  const split = approvalBreakdown(order);
  if (order.disposition) return;
  if (split.rejectedKg <= 0) return alert('Bu gönderide onaylanmamış ürün bulunmuyor.');
  if (!dispositionStorageReady) {
    return alert('İade/feragat özelliğinin veritabanı kurulumu henüz tamamlanmadı. Lütfen daha sonra tekrar deneyin.');
  }

  const message = decision === 'return'
    ? 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg ürün satış/ödeme kapsamında kalacak. Yalnızca onaylanmayan ' + split.rejectedKg.toFixed(2) + ' kg için iade talebi oluşturulsun mu? Talep işletmeye iletilecek; ürünün gönderimini işletme düzenleyecek.'
    : 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg ürün satış/ödeme kapsamında kalacak. Yalnızca onaylanmayan ' + split.rejectedKg.toFixed(2) + ' kg üründen feragat etmek istediğinize emin misiniz? Bu tercih sonradan değiştirilemez.';
  if (!confirm(message)) return;

  dispositionBusy = true;
  try {
    const result = await db.rpc('submit_shipment_rejected_disposition', {
      p_shipment_id: order.id,
      p_decision: decision
    });
    if (result.error) throw result.error;
    await loadAccountOrders();
    render();
  } catch (error) {
    alert('Tercihiniz kaydedilemedi: ' + (error.message || 'Bilinmeyen hata'));
  } finally {
    dispositionBusy = false;
  }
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
  approvedLine.textContent = 'Onaylanan: ' + split.approvedKg.toFixed(2) + ' kg — satış/ödeme kapsamında kalır.';
  const rejectedLine = document.createElement('p');
  rejectedLine.textContent = 'Onaylanmayan: ' + split.rejectedKg.toFixed(2) + ' kg — aşağıdaki tercih yalnızca bu miktar için geçerlidir.';
  panel.append(approvedLine, rejectedLine);

  if (order.disposition) {
    const message = document.createElement('p');
    message.textContent = order.disposition.decision === 'return'
      ? 'İade talebiniz oluşturuldu. İşletme talebi işleme alacak.'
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
    const summary = document.createElement('p');
    summary.textContent = 'Onaylanan ' + split.approvedKg.toFixed(2) + ' kg için satış/ödeme süreci devam eder. Onaylanmayan ' + split.rejectedKg.toFixed(2) + ' kg için iade talebi oluşturabilir veya üründen feragat edebilirsin.';
    const returnButton = document.createElement('button');
    returnButton.type = 'button';
    returnButton.textContent = 'İade talebi oluştur';
    returnButton.disabled = dispositionBusy;
    returnButton.onclick = () => submitRejectedDisposition('return');
    const waiveButton = document.createElement('button');
    waiveButton.type = 'button';
    waiveButton.textContent = 'Feragat et';
    waiveButton.disabled = dispositionBusy;
    waiveButton.onclick = () => submitRejectedDisposition('waive');
    panel.append(summary, returnButton, waiveButton);
  }

  approvalPanel.after(panel);
}

new MutationObserver(renderRejectedDisposition).observe(document.getElementById('app'), {
  childList: true,
  subtree: true
});
