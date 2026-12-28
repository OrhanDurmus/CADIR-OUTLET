import { cp, mkdir, rm, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';

const require = createRequire(import.meta.url);
const output = resolve('www');
const files = [
  'index.html', 'admin.html', 'hesap-silme.html', 'privacy.html', 'app-config.js', 'native-auth.js',
  'logo.svg', 'logo.png', 'manifest.webmanifest', 'sw.js',
  'icon-192.png', 'icon-512.png', 'icon-maskable-192.png', 'icon-maskable-512.png',
  '.well-known/assetlinks.json',
  'scripts/customer-disposition-v2.js', 'scripts/account-deletion-help.js', 'scripts/admin-disposition.js',
  'scripts/admin-staff.js', 'scripts/admin-finance.js', 'scripts/admin-ui.js',
  'scripts/admin-barcode.js', 'scripts/vendor/zxing-0.23.0.min.js',
  'scripts/vendor/zxing-LICENSE.txt'
];

const qaBuild = process.env.CADIR_QA_BUILD === 'true';
let { CADIR_SUPABASE_URL: url, CADIR_SUPABASE_PUBLISHABLE_KEY: key } = process.env;
if (qaBuild && !url && !key) {
  url = 'https://cadir-release.invalid';
  key = 'sb_publishable_release_fixture';
}
if (url !== undefined || key !== undefined) {
  const parsed = new URL(url ?? '');
  if (qaBuild && parsed.hostname.toLowerCase().replace(/\.$/, '') === 'eircjxzqaphmenssvqwt.supabase.co') {
    throw new Error('QA packages require an isolated Supabase origin');
  }
  if (parsed.protocol !== 'https:' || parsed.origin !== parsed.href.replace(/\/$/, '') ||
      !/^sb_publishable_[\w-]+$/.test(key ?? '')) {
    throw new Error('Use an HTTPS Supabase origin and an sb_publishable_ key together');
  }
}

await rm(output, { recursive: true, force: true });
await mkdir(output, { recursive: true });
for (const file of files) {
  const target = resolve(output, file);
  await mkdir(dirname(target), { recursive: true });
  await cp(file, target);
}
if (url !== undefined) {
  await writeFile(resolve(output, 'app-config.js'),
    'window.cadirConfig = Object.freeze(' + JSON.stringify({ url, key }) + ');\n');
}
const sdkRoot = dirname(require.resolve('@supabase/supabase-js/package.json'));
await cp(resolve(sdkRoot, 'dist/umd/supabase.js'), resolve(output, 'scripts/vendor/supabase.js'));
await cp(resolve(sdkRoot, 'LICENSE'), resolve(output, 'scripts/vendor/supabase-LICENSE.txt'));
console.log('Prepared static web assets in www/');
