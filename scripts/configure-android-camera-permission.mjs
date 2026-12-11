import { readFile, writeFile } from 'node:fs/promises';

const manifestPath = 'android/app/src/main/AndroidManifest.xml';
let manifest = await readFile(manifestPath, 'utf8');

const cameraPermission = '<uses-permission android:name="android.permission.CAMERA" />';
if (!manifest.includes('<manifest') || !manifest.includes('xmlns:android=')) {
  throw new Error('Android manifest is missing or has no android namespace');
}

const declarations = manifest.match(/<uses-permission\b[^>]*android:name="android\.permission\.CAMERA"[^>]*\/>/g) || [];
if (declarations.length > 1) {
  throw new Error('Android manifest contains duplicate CAMERA permissions');
}

if (declarations.length === 1) {
  console.log('Android CAMERA permission is already configured');
} else {
  manifest = manifest.replace(/(<manifest\b[^>]*>)/, '$1\n    ' + cameraPermission);
  await writeFile(manifestPath, manifest);
  console.log('Configured Android CAMERA permission for WebView barcode scanning');
}

const verified = await readFile(manifestPath, 'utf8');
if ((verified.match(/android:name="android\.permission\.CAMERA"/g) || []).length !== 1) {
  throw new Error('Android CAMERA permission verification failed');
}
