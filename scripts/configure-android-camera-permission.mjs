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

// Camera capture saves into getExternalFilesDir(DIRECTORY_PICTURES).
await writeFile('android/app/src/main/res/xml/file_paths.xml', `<?xml version="1.0" encoding="utf-8"?>
<paths xmlns:android="http://schemas.android.com/apk/res/android">
    <external-files-path name="camera_images" path="Pictures/" />
</paths>
`);

let hardened = verified.replace('android:allowBackup="true"', 'android:allowBackup="false"');
if (!hardened.includes('android:usesCleartextTraffic=')) {
  hardened = hardened.replace('<application', '<application\n        android:usesCleartextTraffic="false"');
}
if (!hardened.includes('android:required="false" android:name="android.hardware.camera"')) {
  hardened = hardened.replace(cameraPermission, cameraPermission +
    '\n    <uses-feature android:required="false" android:name="android.hardware.camera" />' +
    '\n    <uses-feature android:required="false" android:name="android.hardware.camera.autofocus" />');
}
if (!hardened.includes('android:allowBackup="false"') ||
    !hardened.includes('android:usesCleartextTraffic="false"')) {
  throw new Error('Android backup and cleartext settings are not locked down');
}
await writeFile(manifestPath, hardened);
