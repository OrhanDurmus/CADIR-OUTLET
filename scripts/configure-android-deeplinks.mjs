import { readFile, writeFile } from 'node:fs/promises';

const manifestPath = 'android/app/src/main/AndroidManifest.xml';
let manifest = await readFile(manifestPath, 'utf8');
const activity = /<activity\b(?=[^>]*android:name="[^"]*MainActivity")[^>]*>[\s\S]*?<\/activity>/;
const match = manifest.match(activity);
if (!match) throw new Error('Capacitor MainActivity was not found in AndroidManifest.xml');
if (manifest.includes('android:scheme="cadiroutlet"')) {
  console.log('Android auth deep link is already configured');
} else {
  const filter = [
    '            <intent-filter>',
    '                <action android:name="android.intent.action.VIEW" />',
    '                <category android:name="android.intent.category.DEFAULT" />',
    '                <category android:name="android.intent.category.BROWSABLE" />',
    '                <data android:scheme="cadiroutlet" android:host="auth" android:path="/callback" />',
    '            </intent-filter>'
  ].join('\n');
  manifest = manifest.replace(match[0], match[0].replace(/^[ \t]*<\/activity>/m, filter + '\n        </activity>'));
  await writeFile(manifestPath, manifest);
  console.log('Configured cadiroutlet://auth/callback Android intent filter');
}
