const loadShipmentsBeforeDisposition = loadShipments;
const paymentProofForms = new WeakSet();

function attachPaymentProofGate(form) {
  if (paymentProofForms.has(form)) return;
  const statusField = form.querySelector('[data-payment-field="payment_status"]');
  const referenceField = form.querySelector('[data-payment-field="payment_reference"]');
  const saveButton = form.querySelector('button[type="submit"],button:not([type])');
  const shipmentId = form.dataset.shipmentId;
  const isBim = form.dataset.paymentMethod === 'BİM alışveriş kartı';
  const proofName = isBim ? 'bim-card' : 'receipt';
  const proofTitle = isBim ? 'BİM kart fotoğrafı' : 'Ödeme dekontu';
  const alreadyPaid = form.dataset.paymentAlreadyPaid === 'true';
  if (!statusField || !saveButton || !shipmentId) return;
  paymentProofForms.add(form);

  const hint = document.createElement('small');
  hint.setAttribute('role', 'status');
  form.insertBefore(hint, saveButton);
  const proofDetails = [...form.querySelectorAll('details')]
    .find(item => item.querySelector('summary')?.textContent === proofTitle);
  let hasProof = proofDetails?.dataset.hasProof === 'true';
  let checking = false;
  let proofCheckError = '';

  const validCardNumber = () => {
    const value = String(referenceField?.value || '').trim();
    return /^[0-9]{8,20}$/.test(value);
  };
  const hasPaymentEvidence = () => isBim ? (validCardNumber() || hasProof) : hasProof;

  const update = () => {
    const needsProof = statusField.value === 'paid' && !alreadyPaid;
    saveButton.disabled = needsProof && (checking || !hasPaymentEvidence());
    hint.textContent = alreadyPaid
      ? 'Bu ödeme daha önce onaylanmış.'
      : !needsProof
        ? (isBim ? 'BİM ödemesinde kart fotoğrafı veya 8-20 rakamlı kart numarası gerekir.' : 'Ödeme onayında dekont zorunludur.')
        : hasPaymentEvidence()
          ? (isBim ? 'BİM ödeme bilgisi hazır.' : 'Dekont hazır.')
          : checking
            ? proofTitle + ' kontrol ediliyor…'
            : proofCheckError
              ? proofTitle + ' kontrol edilemedi: ' + proofCheckError
              : (isBim ? 'Ödeme onayı için kart fotoğrafı yükleyin veya 8-20 rakamlı kart numarası girin.' : 'Ödeme onayı için dekont yükleyin.');
  };

  const checkProof = async () => {
    checking = true;
    update();
    try {
      const result = await db.storage.from('payment-receipts').list(shipmentId);
      if (result.error) throw result.error;
      hasProof = result.data.some(file => file.name === proofName);
      proofCheckError = '';
    } catch (error) {
      hasProof = false;
      proofCheckError = error.message || 'Bilinmeyen hata';
    } finally {
      checking = false;
      update();
    }
  };

  statusField.addEventListener('change', update);
  referenceField?.addEventListener('input', update);
  form.addEventListener('submit', event => {
    if (statusField.value !== 'paid' || alreadyPaid || hasPaymentEvidence()) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    hint.textContent = isBim
      ? 'Ödeme kanıtı olmadan BİM ödemesi onaylanamaz. Kart fotoğrafı yükleyin veya 8-20 rakamlı kart numarası girin.'
      : 'Dekont yüklenmeden PTT veya banka havalesi ödemesi onaylanamaz.';
    update();
  }, true);

  if (proofDetails) {
    new MutationObserver(() => {
      hasProof = proofDetails.dataset.hasProof === 'true';
      update();
    }).observe(proofDetails, { attributes: true, attributeFilter: ['data-has-proof'] });
  }
  update();
  checkProof();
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

  const section = document.createElement('details');
  section.id = 'rejectedDispositionQueue';
  section.className = 'co-compact-tool';
  const heading = document.createElement('summary');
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
