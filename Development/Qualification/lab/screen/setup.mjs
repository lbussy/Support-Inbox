import {readFileSync as read} from 'node:fs';
import {createHash,randomBytes} from 'node:crypto';
import assert from 'node:assert/strict';

export const sha=b=>createHash('sha256').update(b).digest('hex');
const root=process.env.FIXTURES+"/";
const raw=read(root+"manifest.json");
assert.equal(sha(raw),process.env.MANIFEST_SHA);
const manifest=JSON.parse(raw);
export const pairs=[65536,26214400].map(size=>{
 const bundle=read(root+size+"/bundle"), receipt=read(root+size+"/receipt"), m=manifest[size];
 assert.equal(bundle.length,size);
 assert.equal(sha(bundle),m.sha256);
 assert.equal(sha(receipt),m.receipt_sha256);
 assert.equal(JSON.parse(receipt).encrypted_sha256,m.sha256);
 const token=randomBytes(32).toString("hex");
 return {bundle,receipt,token,ref:{size,sha:m.sha256,db:m.dropbox,receipt:m.receipt_sha256,receiptSize:receipt.length,id:sha(token)}};
});
const worker=read("worker.mjs","utf8");
export const stream=read("stream.mjs","utf8");
assert.equal(sha(worker),"8ee6c17183155b2c461e73e94a69f96c20ec78daa6d655c7760df70d37cd0b17");
assert.equal(sha(stream),"d1fc15aeb68414764160cf3183c9b597c5035e49eca55b7c5d2f12b96d3a123f");
const sink=read(new URL("sink.mjs",import.meta.url),"utf8");
export const code=worker.slice(0,worker.indexOf("async function remote("))+sink+
worker.slice(worker.indexOf("function verify(meta"))
.replace('async fetch(req, env)', 'async fetch(req, env, ctx)')
.replace(/      check\(env.LAB_GATE[\s\S]*?const bearer =/, `      check(Date.now()<env.END && url.hostname===env.HOST && req.method==="POST" && !url.search && ["authorize","upload","finish"].includes(action),403);
      const bearer =`)
.replace('const key = await crypto',`const ref=env.REFS.find(r=>r.id===id);
      check(ref && req.headers.get("Content-Length")===String(action==="upload"?ref.size:ref.receiptSize),403);
      const key = await crypto`)
.replace('idFromName("synthetic")','idFromName("intake-b4-screen-only")')
.replace(/        const variant = req.headers[\s\S]*?const bytes = await bounded/,`        const variant="B4", db=ref.db;
        const bytes = await bounded`)
.replace('const { cached, existing }', 'check(data.receipt===ref.receipt && data.sha===ref.sha && data.size===ref.size,403);\n        const { cached, existing }')
.replace('await eligible(data.issue, req, env, binding);','check(data.issue===123,403);')
.replace('const db = await dropbox(env);','const db = privateSink(ctx,job,ref);');
export const source=code.replace(/  if \(action === "recover"\) \{\n    const path[\s\S]*?  if \(action === "upload"\) \{/, '  if (action === "upload") {').replace('if (blocked(issue)) return', 'if (get() || blocked(issue)) return')
.replace('if (job.tries >= 3','if (job.tries >= 1')
.replace('if (++job.checks > 4)','if (++job.checks > 1)')
.replace('if (job.done) return { status: action === "finish" ? 200 : 409, job };','if (job.done) return {status:409};');
assert(!source.includes('dropboxapi.com')&&!source.includes('api.github')&&!source.includes('LAB_GATE')&&!source.includes('await fetch('));
export function config(host){
 return {HOST:host,END:Date.now()+300000,REFS:pairs.map(p=>p.ref),SALT:randomBytes(32).toString('hex')};
}
export function options(p,action){
 return {method:'POST',redirect:'error',headers:{Authorization:'Bearer '+p.token,'Content-Type':'application/octet-stream'},
 body:action==='upload'?p.bundle:p.receipt,signal:AbortSignal.timeout(60000)};
}
export const actions=['authorize','upload','finish'];
