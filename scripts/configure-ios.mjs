import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import sharp from 'sharp';

const root = process.cwd();
const plistPath = resolve(root, 'ios/App/App/Info.plist');
const iconPath = resolve(root, 'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png');

let plist = await readFile(plistPath, 'utf8');

if (!plist.includes('CFBundleURLTypes')) {
  const urlTypes = `\t<key>CFBundleURLTypes</key>
\t<array>
\t\t<dict>
\t\t\t<key>CFBundleTypeRole</key>
\t\t\t<string>Editor</string>
\t\t\t<key>CFBundleURLName</key>
\t\t\t<string>com.cadiroutlet.app.auth</string>
\t\t\t<key>CFBundleURLSchemes</key>
\t\t\t<array>
\t\t\t\t<string>cadiroutlet</string>
\t\t\t</array>
\t\t</dict>
\t</array>
\t<key>ITSAppUsesNonExemptEncryption</key>
\t<false/>
`;
  const closing = plist.lastIndexOf('</dict>');
  plist = plist.slice(0, closing) + urlTypes + plist.slice(closing);
  await writeFile(plistPath, plist);
  console.log('Added cadiroutlet:// URL scheme and encryption declaration to Info.plist');
} else {
  console.log('Info.plist already contains CFBundleURLTypes, skipping');
}

await sharp(resolve(root, 'logo.png'))
  .resize(1024, 1024, { fit: 'cover' })
  .flatten({ background: '#ffffff' })
  .png()
  .toFile(iconPath);
console.log('Generated iOS app icon from logo.png');
