(() => {
  const originalLoadShipments = window.loadShipments;
  const scanInterval = 150;
  const maxFrameSize = 1280;
  let closeScanner = null;

  const formatNames = {
    EAN_13: 'EAN-13', EAN_8: 'EAN-8', UPC_A: 'UPC-A', UPC_E: 'UPC-E',
    CODE_128: 'Code 128', CODE_39: 'Code 39', QR_CODE: 'QR'
  };

  function lookupValue(raw) {
    const value = raw.trim();
    return /^https?:\/\//i.test(value)
      ? value.replace(/^https?:\/\/[^/]+\//i, '').replace(/[?#].*$/, '').trim()
      : value;
  }

  async function openRearCamera() {
    const media = navigator.mediaDevices;
    if (!media?.getUserMedia) {
      throw new Error('Bu cihazda kamera erişimi desteklenmiyor. Güvenli bağlantıyı kontrol edin.');
    }

    const resolution = { width: { ideal: 1280 }, height: { ideal: 720 } };
    try {
      return await media.getUserMedia({
        video: { ...resolution, facingMode: { exact: 'environment' } }, audio: false
      });
    } catch (error) {
      if (!['OverconstrainedError', 'ConstraintNotSatisfiedError', 'NotFoundError', 'DevicesNotFoundError'].includes(error?.name)) {
        throw error;
      }
      const devices = await media.enumerateDevices();
      const rear = devices.find(device =>
        device.kind === 'videoinput' && /back|rear|environment|arka|world/i.test(device.label)
      );
      if (rear) {
        return await media.getUserMedia({
          video: { ...resolution, deviceId: { exact: rear.deviceId } }, audio: false
        });
      }
      throw new Error('Arka kamera bulunamadı veya açılamadı. Ön kamera otomatik olarak kullanılmadı.');
    }
  }

  function cameraError(error) {
    if (['NotAllowedError', 'PermissionDeniedError'].includes(error?.name)) {
      return 'Kamera izni verilmedi. Safari veya PWA için site kamera iznini kontrol edin. iPhone: Ayarlar > Gizlilik ve Güvenlik > Kamera bölümünden Çadır Outlet iznini açın. Android Ayarlar > Uygulamalar > Çadır Outlet > İzinler bölümünden kamera iznini açın.';
    }
    return 'Kamera taraması başlatılamadı: ' + (error?.message || 'Kamera iznini ve güvenli bağlantıyı kontrol edin.');
  }

  function attachScanner() {
    const panel = document.getElementById('shipments');
    const heading = panel?.querySelector('h2');
    if (!heading || panel.querySelector('#barcodeScannerPanel')) return;

    const box = document.createElement('details');
    box.id = 'barcodeScannerPanel';
    box.className = 'co-compact-tool';
    const summary = document.createElement('summary');
    summary.textContent = 'Barkod / QR ile gönderi bul';
    const content = document.createElement('div');
    content.className = 'co-compact-tool-body';
    const intro = document.createElement('p');
    intro.textContent = 'QR, kargo etiketi, EAN/UPC ve diğer 1D/2D kodları okutun. Kamera veya USB/Bluetooth klavye tipi okuyucu kullanılabilir.';
    const camera = document.createElement('button');
    camera.type = 'button';
    const label = document.createElement('label');
    label.textContent = 'USB / Bluetooth okuyucu veya manuel kod';
    const reader = document.createElement('input');
    reader.id = 'barcodeReaderInput';
    reader.type = 'text';
    reader.placeholder = 'Okutun veya kodu yazıp Enter’a basın';
    reader.autocomplete = 'off';
    reader.spellcheck = false;
    label.append(reader);
    const view = document.createElement('div');
    view.id = 'barcodeCamera';
    view.style.cssText = 'max-width:520px;margin:12px auto;overflow:hidden;border-radius:12px';
    const result = document.createElement('p');
    result.id = 'barcodeScanResult';
    result.setAttribute('role', 'status');
    result.style.cssText = 'color:#e5bd65;white-space:pre-wrap';
    content.append(intro, camera, label, view, result);
    box.append(summary, content);
    heading.after(box);

    const search = panel.querySelector('input[aria-label*="Gönderi kodu"]');
    let session = null;
    let lastValue = '';
    let lastAt = 0;
    let lastLookup = '';

    function updateCamera(open) {
      view.hidden = !open;
      camera.textContent = open ? 'Kamerayı kapat' : 'Kamerayı aç';
      camera.style.background = open ? '#7c3035' : 'linear-gradient(135deg,#e8c65d,#c89e35)';
      camera.setAttribute('aria-pressed', String(open));
    }

    function stopCamera() {
      const current = session;
      if (!current) return;
      session = null;
      closeScanner = null;
      clearTimeout(current.timer);
      current.stream?.getTracks().forEach(track => track.stop());
      current.video.srcObject = null;
      view.replaceChildren();
      updateCamera(false);
    }

    function handle(raw, format) {
      if (!raw.trim()) return;
      const value = lookupValue(raw);
      const caption = (formatNames[format] || 'Kod') + ' okundu: ' + raw;
      result.textContent = caption;

      reader.value = '';
      const now = Date.now();
      if (value && value === lastValue && now - lastAt < 2500) {
        result.textContent += lastLookup;
        result.textContent += '\nAynı kod tekrar okutuldu; çift işlem önlendi.';
        return;
      }
      lastValue = value;
      lastAt = now;

      if (value && search) {
        search.value = value;
        search.dispatchEvent(new Event('input', { bubbles: true }));
      }

      const token = value.toLocaleLowerCase('tr-TR');
      const match = token && [...panel.querySelectorAll('details[data-shipment-id]')].find(card => {
        const id = card.dataset.shipmentId.toLowerCase();
        const tracking = (card.dataset.trackingNumber || '').trim().toLocaleLowerCase('tr-TR');
        return token === id || token === 'co-' + id.slice(0, 8) || token === tracking;
      });

      if (!match) {
        lastLookup = '\nKayıt bulunamadı.';
      } else if (match.hidden) {
        lastLookup = '\nEşleşen gönderi mevcut filtrelerin dışında.';
      } else {
        match.open = true;
        match.scrollIntoView({ behavior: 'smooth', block: 'center' });
        lastLookup = '\nEşleşen gönderi açıldı.';
      }
      result.textContent += lastLookup;
    }

    function scan(current) {
      if (session !== current) return;
      const { video, canvas, context, decoder, zxing } = current;
      let decoded;
      try {
        if (video.readyState >= 2 && video.videoWidth && video.videoHeight) {
          if (!current.hasFrame) {
            current.hasFrame = true;
            result.textContent = 'Kamera hazır. Barkodu veya QR kodu kameraya gösterin.';
          }
          // Use the captured pixels, independently of the on-screen preview size.
          const scale = Math.min(1, maxFrameSize / Math.max(video.videoWidth, video.videoHeight));
          const width = Math.round(video.videoWidth * scale);
          const height = Math.round(video.videoHeight * scale);
          if (canvas.width !== width || canvas.height !== height) {
            canvas.width = width;
            canvas.height = height;
          }
          context.drawImage(video, 0, 0, width, height);

          try {
            const luminance = new zxing.HTMLCanvasElementLuminanceSource(canvas);
            decoded = decoder.decodeWithState(new zxing.BinaryBitmap(new zxing.HybridBinarizer(luminance)));
          } catch (error) {
            // Frames without a readable code are expected during aiming and focus.
            if (!(error instanceof zxing.NotFoundException)) throw error;
          }
        } else if (!current.hasFrame && performance.now() > current.frameDeadline) {
          throw new Error('Kameradan görüntü alınamadı.');
        }
      } catch (error) {
        if (session === current) {
          stopCamera();
          result.textContent = cameraError(error);
        }
        return;
      }
      if (decoded?.getText().trim()) {
        stopCamera();
        handle(decoded.getText(), zxing.BarcodeFormat[decoded.getBarcodeFormat()]);
        return;
      }
      current.timer = setTimeout(() => scan(current), scanInterval);
    }

    reader.addEventListener('keydown', event => {
      if (event.key !== 'Enter') return;
      event.preventDefault();
      if (!reader.value.trim()) return;
      stopCamera();
      handle(reader.value);
    });
    box.addEventListener('toggle', () => {
      if (!box.open) stopCamera();
    });

    camera.onclick = async () => {
      if (session) {
        stopCamera();
        result.textContent = 'Kamera kapatıldı.';
        return;
      }

      // Use the local multi-format decoder in Safari, PWAs and Capacitor WebViews.
      const zxing = window.ZXing;
      if (!zxing?.MultiFormatReader) {
        result.textContent = 'Barkod çözümleyicisi yüklenemedi. Sayfayı yeniden açın.';
        return;
      }
      const video = document.createElement('video');
      video.playsInline = true;
      video.muted = true;
      video.autoplay = true;
      video.style.cssText = 'display:block;width:100%';
      const canvas = document.createElement('canvas');
      const context = canvas.getContext('2d', { willReadFrequently: true });
      if (!context) {
        result.textContent = 'Kamera görüntüsü işlenemedi.';
        return;
      }
      const decoder = new zxing.MultiFormatReader();
      decoder.setHints(new Map([[zxing.DecodeHintType.TRY_HARDER, true]]));
      const current = { video, canvas, context, decoder, zxing };
      session = current;
      closeScanner = stopCamera;
      updateCamera(true);
      view.append(video);
      result.textContent = 'Kamera açılıyor…';

      try {
        const stream = await openRearCamera();
        if (session !== current) {
          stream.getTracks().forEach(track => track.stop());
          return;
        }
        current.stream = stream;
        for (const track of stream.getVideoTracks()) {
          track.addEventListener('ended', () => {
            if (session !== current) return;
            stopCamera();
            result.textContent = 'Kamera bağlantısı kesildi. Kamerayı yeniden açın.';
          }, { once: true });
        }
        current.frameDeadline = performance.now() + 8000;
        video.srcObject = stream;
        const playback = video.play();
        scan(current);
        await playback;
      } catch (error) {
        if (session !== current) return;
        stopCamera();
        result.textContent = cameraError(error);
      }
    };
    updateCamera(false);
  }

  document.addEventListener('visibilitychange', () => {
    if (document.hidden) closeScanner?.();
  });
  window.addEventListener('pagehide', () => closeScanner?.());

  if (typeof originalLoadShipments === 'function') {
    window.loadShipments = async function (...args) {
      closeScanner?.();
      await originalLoadShipments.apply(this, args);
      attachScanner();
    };
  }
})();
