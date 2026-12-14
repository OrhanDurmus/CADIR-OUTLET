import { readdir, readFile, writeFile } from 'node:fs/promises';
import sharp from 'sharp';

const res = 'android/app/src/main/res';
const artwork = 'icon-maskable-512.png';
const background = '#101010';
for (const folder of await readdir(res)) {
  if (!folder.startsWith('mipmap-') || folder === 'mipmap-anydpi-v26') continue;
  for (const name of ['ic_launcher.png', 'ic_launcher_round.png', 'ic_launcher_foreground.png']) {
    const path = `${res}/${folder}/${name}`;
    const { width, height } = await sharp(path).metadata();
    await sharp(artwork).resize(width, height).png().toFile(path);
  }
}

const styles = `${res}/values/styles.xml`;
const content = await readFile(styles, 'utf8');
await writeFile(styles, content.replace(
  '<item name="android:background">@drawable/splash</item>',
  `<item name="windowSplashScreenBackground">${background}</item>
        <item name="windowSplashScreenAnimatedIcon">@mipmap/ic_launcher</item>
        <item name="postSplashScreenTheme">@style/AppTheme.NoActionBar</item>`));
await writeFile(`${res}/values/ic_launcher_background.xml`,
  `<?xml version="1.0" encoding="utf-8"?>
<resources><color name="ic_launcher_background">${background}</color></resources>
`);
