const loadShipmentsBeforeDisposition = loadShipments;
loadShipments = async function () {
  await loadShipmentsBeforeDisposition();
  const root = document.getElementById('shipments');
  const previous = document.getElementById('rejectedDispositionQueue');
  previous?.remove();

  const result = await db
    .from('shipment_rejected_dispositions')
    .select('shipment_id,decision,approved_kg,rejected_kg,created_at')
    .order('created_at', { ascending: false });

  const section = document.createElement('section');
  section.id = 'rejectedDispositionQueue';
  const heading = document.createElement('h3');
  heading.textContent = 'Onaylanmayan ürün tercihleri';
  section.append(heading);

  if (result.error && (result.error.code === '42P01' || result.error.code === 'PGRST205')) {
    const setup = document.createElement('p');
    setup.textContent = 'İade/feragat tercihlerini görmek için Supabase migration dosyasını çalıştırın.';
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
      entry.textContent = 'CO-' + item.shipment_id.slice(0, 8).toUpperCase()
        + ' · ' + (item.decision === 'return' ? 'İade talebi oluşturuldu' : 'Feragat edildi')
        + ' · Onaylanan ' + Number(item.approved_kg).toFixed(2) + ' kg'
        + ' · Onaylanmayan ' + Number(item.rejected_kg).toFixed(2) + ' kg'
        + ' · ' + new Date(item.created_at).toLocaleString('tr-TR');
      section.append(entry);
    }
  }
  root.append(section);
};
