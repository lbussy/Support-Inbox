import {Miniflare,convertV4MiniflareOptions} from 'miniflare';
import {source,stream,pairs,options,config,actions} from './setup.mjs';
import assert from 'node:assert/strict';
const host='screen.invalid';
let outbound=0;
const mf=new Miniflare(convertV4MiniflareOptions({
 modules:[{type:"ESModule",path:"screen.mjs",contents:source},{type:"ESModule",path:"stream.mjs",contents:stream}],
 cf:false, host:"127.0.0.1",compatibilityDate:"2026-01-01",compatibilityFlags:["enable_request_signal"],
 durableObjects:{LEDGER:{className:"LabLedger",useSQLite:true}},bindings:config(host),
 outboundService:()=>{outbound++;throw Error("unexpected egress")}
}));
try {
 const send=async(p,a,h=host)=>mf.dispatchFetch("https://"+h+"/"+a,options(p,a));
 const p=pairs[0];
 for(const req of [()=>send({...p,token:'0'.repeat(64)},'authorize'),()=>send(p,'links'),()=>send(p,'authorize','other.invalid'),()=>send({...p,receipt:pairs[1].receipt},'authorize')]){
   const r=await req(); assert.ok(!r.ok);
 }
 for(const q of pairs){
   for(const a of actions){
     const r=await send(q,a);
     console.log(q.ref.size,a,r.status); assert.equal(r.status,200);
     const result=await r.json();
     if(a==='finish')assert.ok(result.complete&&result.verification==='sha256-and-metadata');
   }
   assert.ok(!(await send(q,'upload')).ok);
 }
 assert.equal(outbound,0);
} finally {await mf.dispose()}
