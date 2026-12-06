const loadShipmentsBeforeDisposition = loadShipments;
const paymentProofForms = new WeakSet();

function attachPaymentProofGate(form) {
  if (paymentProofForms.has(form)) return;
  const statusField = form.querySelector('[data-payment-field="payment_status"]');
  const referenceField = form.querySelector('[data-payment-field="payment_reference"]');
  const saveButton = form.querySelector('button');
  const shipmentId = form.dataset.shipmentId;
  if (!statusField || !referenceField || !saveButton || !shipmentId) return;
  paymentProofForms.add(form);

  const hint = document.createElement('small');
  hint.setAttribute('role', 'status');
  form.insertBefore(hint, saveButton);
  const receiptDetails = [...form.parentElement.querySelectorAll('details')]
    .find(item => item.querySelector('summary')?.textContent === 'Ödeme dekontu');
  let hasReceipt = receiptDetails?.dataset.hasProof === 'true';
  let checking = false;
  let receiptCheckError = '';

  const update = () => {
    const paid = statusField.value === 'paid';
    const hasCardReference = !!referenceField.value.trim();
    saveButton.disabled = paid && (checking || (!hasReceipt && !hasCardReference));
    hint.textContent = !paid
      ? 'Ödeme durumunu “Ödendi” yaparsanız dekont yükleyin veya işlem referansı/BİM kart numarası girin.'
      : hasReceipt || hasCardReference
        ? 'Ödeme kanıtı hazır: ' + (hasReceipt ? 'dekont' : 'işlem referansı / BİM kart numarası') + '.'
        : checking
          ? 'Ödeme dekontu kontrol ediliyor…'
          : receiptCheckError
            ? 'Dekont kontrol edilemedi: ' + receiptCheckError + '. BİM kart numarası veya işlem referansı girebilirsiniz.'
          : 'Ödendi kaydı için dekont yükleyin veya işlem referansı/BİM kart numarası girin.';
  };

  const checkReceipt = async () => {
    checking = true;
    update();
    try {
      const result = await db.storage.from('payment-receipts').list(shipmentId);
      if (result.error) throw result.error;
      hasReceipt = result.data.some(file => file.name === 'receipt');
      receiptCheckError = '';
    } catch (error) {
      hasReceipt = false;
      receiptCheckError = error.message || 'Bilinmeyen hata';
    } finally {
      checking = false;
      update();
    }
  };

  statusField.addEventListener('change', update);
  referenceField.addEventListener('input', update);
  form.addEventListener('submit', event => {
    if (statusField.value !== 'paid' || hasReceipt || referenceField.value.trim()) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    hint.textContent = 'Ödeme kanıtı olmadan ödendi kaydedilemez. Dekont yükleyin veya BİM kart numarası/işlem referansı girin.';
    update();
  }, true);

  if (receiptDetails) {
    new MutationObserver(() => {
      hasReceipt = receiptDetails.dataset.hasProof === 'true';
      update();
    }).observe(receiptDetails, { attributes: true, attributeFilter: ['data-has-proof'] });
  }
  update();
  checkReceipt();
}

const shipmentFormsObserver = new MutationObserver(() => {
  for (const form of document.querySelectorAll('#shipments form[data-shipment-id]')) {
    attachPaymentProofGate(form);
  }
});
shipmentFormsObserver.observe(document.getElementById('shipments'), { childList: true, subtree: true });

loadShipments = async function () {
  await loadShipmentsBeforeDisposition();
  const root = document.getElementById('shipments');
  const previous = document.getElementById('rejectedDispositionQueue');
  previous?.remove();

  const result = await db
    .from('shipment_rejected_dispositions')
    .select('shipment_id,decision,return_scope,approved_kg,rejected_kg,created_at')
    .order('created_at', { ascending: false });

  const section = document.createElement('section');
  section.id = 'rejectedDispositionQueue';
  const heading = document.createElement('h3');
  heading.textContent = 'Onaylanmayan ürün tercihleri';
  const refresh = document.createElement('button');
  refresh.type = 'button';
  refresh.textContent = 'Tercihleri yenile';
  refresh.onclick = () => loadShipments();
  section.append(heading, refresh);

  if (result.error && ['42P01', 'PGRST205', 'PGRST204'].includes(result.error.code)) {
    const setup = document.createElement('p');
    setup.textContent = 'İade kapsamı özelliğini kullanmak için Supabase migration dosyasını çalıştırın.';
    section.append(setup);
  } else if (result.error) {
    throw result.error;
  } else if (!result.data.length) {
    const empty = document.createElement('p');
    empty.textContent = 'Henüz iade talebi veya feragat tercihi yok.';
    section.append(empty);
  } else {
    for (const item of result.data) {
      const entry = document.createElement('p');
      const decisionLabel = item.decision === 'return'
        ? item.return_scope === 'all' ? 'Tüm gönderi için iade talebi' : 'Onaylanmayanlar için iade talebi'
        : 'Onaylanmayanlardan feragat';
      entry.textContent = 'CO-' + item.shipment_id.slice(0, 8).toUpperCase()
        + ' · ' + decisionLabel
        + ' · Onaylanan ' + Number(item.approved_kg).toFixed(2) + ' kg'
        + ' · Onaylanmayan ' + Number(item.rejected_kg).toFixed(2) + ' kg'
        + ' · ' + new Date(item.created_at).toLocaleString('tr-TR');
      section.append(entry);
    }
  }
  root.prepend(section);
};
