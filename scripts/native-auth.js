import { App } from '@capacitor/app';

window.cadirNativeApp = true;\n\nconst CALLBACK_SCHEME = 'cadiroutlet:';
const CALLBACK_HOST = 'auth';
const processed = new Set();

function paramsFromUrl(rawUrl) {
  const url = new URL(rawUrl);
  if (url.protocol !== CALLBACK_SCHEME || url.hostname !== CALLBACK_HOST || url.pathname !== '/callback') {
    return null;
  }
  const params = new URLSearchParams(url.search);
  const hash = new URLSearchParams(url.hash.replace(/^#/, ''));
  for (const [key, value] of hash) if (!params.has(key)) params.set(key, value);
  return params;
}

async function waitForSupabase() {
  if (window.cadirSupabase?.auth) return window.cadirSupabase;
  await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error('Supabase client did not initialize')), 10000);
    window.addEventListener('cadir-supabase-ready', () => {
      clearTimeout(timeout);
      resolve();
    }, { once: true });
  });
  if (!window.cadirSupabase?.auth) throw new Error('Supabase client is unavailable');
  return window.cadirSupabase;
}

async function handleAuthUrl(rawUrl) {
  if (typeof rawUrl !== 'string' || processed.has(rawUrl)) return;
  const params = paramsFromUrl(rawUrl);
  if (!params) return;
  processed.add(rawUrl);

  const auth = (await waitForSupabase()).auth;
  const error = params.get('error_description') || params.get('error');
  if (error) {
    alert('E-posta bağlantısı tamamlanamadı: ' + error);
    return;
  }

  const type = params.get('type');
  const code = params.get('code');
  const tokenHash = params.get('token_hash');
  if (code) {
    const { error: exchangeError } = await auth.exchangeCodeForSession(code);
    if (exchangeError) throw exchangeError;
  } else if (tokenHash && type) {
    const { error: verifyError } = await auth.verifyOtp({ token_hash: tokenHash, type });
    if (verifyError) throw verifyError;
  } else {
    const accessToken = params.get('access_token');
    const refreshToken = params.get('refresh_token');
    if (!accessToken || !refreshToken) {
      alert('E-posta bağlantısında oturum bilgisi bulunamadı. Yeni bağlantı isteyin.');
      return;
    }
    const { error: sessionError } = await auth.setSession({
      access_token: accessToken,
      refresh_token: refreshToken
    });
    if (sessionError) throw sessionError;
  }

  if (type === 'recovery') {
    window.dispatchEvent(new Event('cadir-password-recovery'));
  }
}

async function safelyHandle(rawUrl) {
  try {
    await handleAuthUrl(rawUrl);
  } catch (error) {
    alert('E-posta bağlantısı işlenemedi: ' + (error?.message || 'Bilinmeyen hata'));
  }
}

App.addListener('appUrlOpen', ({ url }) => safelyHandle(url));
App.getLaunchUrl().then(result => {
  if (result?.url) return safelyHandle(result.url);
}).catch(() => {
  // A launch URL is optional when the app was opened normally.
});
