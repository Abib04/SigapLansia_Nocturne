import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { createReadStream } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';
const types = {html:'text/html; charset=utf-8',js:'text/javascript',css:'text/css',webp:'image/webp',png:'image/png',svg:'image/svg+xml',apk:'application/vnd.android.package-archive',ttf:'font/ttf',txt:'text/plain'};
export async function preview(port=0){
  async function readManifest(){
    const manifest = await readFile(new URL('./build/manifest.sha256',import.meta.url),'utf8');
    return new Set(manifest.trim().split('\n').map(l=>l.split('  ')[1]));
  }
  let files=await readManifest();
  const http=createServer(async (req,res)=>{
    const path=req.url==='/dashboard'?'dashboard.html':req.url.split('?')[0].slice(1)||'index.html';
    if(path==='index.html'){
      try { files=await readManifest() }
      catch { res.writeHead(503).end();return }
    }
    if(!files.has(path)){res.writeHead(404).end();return}
    res.setHeader('Cache-Control','no-store');
    res.setHeader('Content-Type',path.endsWith('.woff2')?'font/woff2':types[path.split('.').pop()]);
    if(path.endsWith('.apk'))res.setHeader('Content-Disposition','attachment');
    const stream=createReadStream(new URL('./build/site/'+path,import.meta.url));
    stream.on('error',()=>res.destroy()).pipe(res);
  });
  return new Promise((done,fail)=>http.once('error',fail).listen(port,'127.0.0.1',()=>done(http)));
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const server=await preview(4181);console.log('http://127.0.0.1:'+server.address().port);
}
