import { build } from 'esbuild';

await build({
  entryPoints: ['scripts/native-auth.js'],
  outfile: 'www/native-auth.js',
  bundle: true,
  platform: 'browser',
  format: 'iife',
  target: ['es2020'],
  minify: true,
  sourcemap: false
});
console.log('Bundled Capacitor native auth handler in www/native-auth.js');
