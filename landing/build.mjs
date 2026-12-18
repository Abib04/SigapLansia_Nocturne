import { build } from 'esbuild';
import { createHash } from 'node:crypto';
import { readFile, writeFile, mkdir, readdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';

process.chdir(fileURLToPath(new URL('.', import.meta.url)));
const digest = data => createHash('sha256').update(data).digest('hex');
const apk = 'SigapLansia-1.0.0-15-universal.apk';
const hash = 'c1819d597cc28bca47f38885f0e179908ec4d97ab63600414bcdfd1ae734b045';
const dir = 'build/site';
const files = [];
const put = async (dest, bytes) => {
  await writeFile(dir + '/' + dest, bytes);
  files.push(dest);
};
const include = async (src, dest) => put(dest, await readFile(src));
await mkdir(dir + '/assets', {recursive: true});
const full = process.argv.includes('--release');
const binary = resolve('../app/build/cloud_qa/', apk);
let sizeMB = '';
if (full) {
  const data = await readFile(binary);
  if (digest(data) !== hash) throw Error('Build requires the verified universal Android APK. Check its digest.');
  sizeMB = (data.length / 1e6).toFixed(1);
  await put(apk, data);
}
for (const name of ['Regular','Medium','SemiBold','Bold']) {
  await include('../app/assets/fonts/Poppins-' + name + '.ttf', 'assets/Poppins-' + name + '.ttf');
}
await include('../app/assets/fonts/OFL.txt', 'assets/OFL.txt');
await include('node_modules/@fontsource/instrument-serif/files/instrument-serif-latin-400-italic.woff2','assets/instrument-italic.woff2');
await include('node_modules/@fontsource/instrument-serif/LICENSE','assets/instrument-OFL.txt');
for (const file of ['header.png','wordmark.png']) {
  await include('../app/assets/brand/' + file, 'assets/sigap-' + file);
}
for (const file of ['sigap-favicon.png','sigap-touch.png']) {
  await include('../app/web/' + file, 'assets/' + file);
}
for (const file of ['sigap-share.png','heart.webp','chat.webp','plus.webp','check.webp','alarm.webp','health.webp','community.webp']) {
  await include('src/assets/' + file, 'assets/' + file);
}
const bundles = await build({
  absWorkingDir:process.cwd(),
  entryPoints:['src/main.js','src/style.css','src/admin.js','src/admin.css'], bundle:true, minify:true, write:false,
  outdir:dir, format:'esm', splitting:true, target:'es2021', chunkNames:'model-[hash]',
  entryNames:'[name]-[hash]', external:['./assets/*'], legalComments:'eof',
  define: {__APK__: JSON.stringify(full ? './'+apk : ''), __APK_MB__: JSON.stringify(sizeMB)}
});
let html = await readFile('src/index.html','utf8');
let dashboard = await readFile('src/dashboard.html','utf8');
const scene = await readFile('src/keluarga.svg','utf8');
html = html.replace('<!-- family scene -->', scene);
dashboard = dashboard.replace('<!-- family scene -->', scene);
for(const file of bundles.outputFiles) {
  const name = file.path.split(/[\\/]/).pop();
  if (name.startsWith('main-')) html = html.replace('main.js',name);
  if (name.startsWith('style-')) html = html.replace('style.css',name);
  if (name.startsWith('admin-')) dashboard = dashboard.replace('admin.' + name.split('.').pop(),name);
  await put(name,file.contents);
}
const notices=[];
for (const mod of ['three','lucide']) {
  const base='node_modules/'+mod;
  const file=(await readdir(base)).find(s=>/^license(?:\.txt|\.md|\.isc)?$/i.test(s));
  if(!file) throw Error('Missing license: '+mod);
  notices.push(mod+'\n'+await readFile(base+'/'+file,'utf8'));
}
await put('licenses.txt', notices.join('\n\n'));
await put('index.html',html);
await put('dashboard.html',dashboard);
const sums = [];
for (const file of files.sort()) sums.push(digest(await readFile(dir+'/'+file))+'  '+file);
await writeFile('build/manifest.sha256',sums.join('\n')+'\n');
console.log('Built', files.length,'files.',full?'Verified registration APK included.':'Preview only, no APK.');
