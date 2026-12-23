import assert from "node:assert/strict";
import {EventEmitter} from "node:events";
import {bounds,verdict,verifyFixtures,gateC,reference} from "./clock.mjs";

const D=Date.UTC(2026,11,20,21),nonce=Buffer.from("12345678");
const ntp=ms=>(BigInt(ms+2208988800000)<<32n)/1000n;
function reply(rx,tx,key=nonce){
  const r=Buffer.alloc(48);
  r[0]=0x24;r[1]=3;r.writeInt8(-22,3);
  r.writeUInt32BE(50,4);r.writeUInt32BE(70,8);
  key.copy(r,24);
  r.writeBigUInt64BE(ntp(rx-500),16);
  r.writeBigUInt64BE(ntp(rx),32);
  r.writeBigUInt64BE(ntp(tx),40);
  return r;
}
let cases=0;
for(const offset of [-3000,-1001,-1000,-999,-20,0,1,999,1000,1001,3000])
for(const out of [0,1,20,380,760,1000,1600])
for(const back of [0,1,20,380,760,1000,1600])
for(const work of [0,1,50,500])
for(const phase of [0,17,499,999]){
  const send=D+phase,rx=send+out-offset,tx=rx+work;
  const b=bounds(send,send+out+work+back,reply(rx,tx),nonce);
  assert.ok(b.low<=offset&&b.high>=offset);
  if(Math.abs(offset)>1000)assert.notEqual(verdict(b),"pass");
  else assert.notEqual(verdict(b),"clock.outside");
  cases++;
}
assert.equal(verdict({low:-1000,high:1000}),"pass");
assert.equal(verdict({low:-1001,high:0}),"clock.uncertain");
assert.equal(verdict({low:0,high:1001}),"clock.uncertain");
assert.equal(verdict(bounds(D,D+760,reply(D+380,D+380),nonce)),"pass");
console.log("PASS asymmetric timing combinations",cases);

async function test(code,change=()=>{},at=0){
  let now=D+100,calls=0,clock=0,delta=0;
  const result=await verifyFixtures(D,{wall:()=>now+delta,mono:()=>now-D,
    async exchange(req){
      clock++;
      assert.equal(req.length,48);assert.equal(req[0],35);
      assert.ok(req.subarray(1,40).every(x=>x===0));
      const p=reply(now+30,now+31,req.subarray(40));
      now+=60;
      if(code==="clock.timeout")now+=5000;
      if(code==="clock.jump")delta=100;
      if(code==="clock.rollback")delta=-100;
      if(code==="clock.transport")throw Error("PRIVATE");
      return change(p)??p;
    },
    async send(url,opts){
      calls++;
      assert.equal(opts.redirect,"manual");
      assert.equal(opts.cache,"no-store");
      const n=[477,493,489][calls-1];
      assert.equal(url,"https://api.github.com/repos/WsprryPi/WsprryPi/issues/"+n);
      const item={number:n,url,state:calls===1?"open":"closed"};
      if(calls===3)item.pull_request={url:url.replace("/issues/","/pulls/")};
      const fault=calls===at?code:"";
      now+=760;
      if(fault==="fixture.transport")throw Error("PRIVATE");
      if(fault==="fixture.identity")item.number++;
      if(fault==="fixture.state")item.state="unknown";
      const headers=calls===1?{}:{date:"not a time source"};
      if(fault==="fixture.age")headers.age="0";
      const body=fault==="fixture.size"?"x".repeat(98305):fault==="fixture.json"?"PRIVATE":JSON.stringify(item);
      return Object.defineProperty(new Response(body,{headers,status:fault==="fixture.http"?302:200}),
        "url",{value:fault==="fixture.origin"?url+"/":url});
    }});
  assert.equal(clock,1);assert.equal(result.code,code,JSON.stringify(result));
  assert.equal(result.ok,!code);assert.equal(calls,code?at:3);
  assert.ok(!JSON.stringify(result).includes("PRIVATE"));
}
await test();
for(const code of ["timeout","jump","rollback","transport"])await test("clock."+code);
for(const [field,value,code] of [[0,0xe4,"mode"],[0,0x23,"mode"],[0,0x1c,"mode"],[1,0,"stratum"],[1,16,"stratum"],[3,0,"precision"],[24,0,"origin"]])
  await test("clock."+code,p=>{p[field]=field===24?p[field]^1:value});
for(const pos of [16,32,40])await test("clock.missing",p=>{p.fill(0,pos,pos+8)});
for(const n of [0,47,49,512])await test("clock.size",()=>Buffer.alloc(n));
await test("clock.sequence",p=>{p.writeBigUInt64BE(ntp(D+200),32)});
await test("clock.sequence",p=>{p.writeBigUInt64BE(ntp(D+400),16)});
await test("clock.uncertain",p=>{p.writeBigUInt64BE(ntp(D-86400000),16)});
await test("clock.uncertain",p=>{p.writeInt32BE(-2147483648,4)});
await test("clock.processing",p=>{p.writeBigUInt64BE(ntp(D+500),40)});
await test("clock.uncertain",p=>{p.writeUInt32BE(65536,8)});
await test("clock.outside",p=>reply(D+3000,D+3000,p.subarray(24,32)));
for(const name of ["age","identity","state","json","size","http","origin","transport"])
  for(let i=1;i<=3;i++)await test("fixture."+name,undefined,i);
for(const start of [D-3600001,D-3595000,D+1]){
  let dispatched=false;
  const v=await verifyFixtures(start,{mono:()=>1,wall:()=>D,exchange:()=>{dispatched=true}});
  assert.equal(v.code,"clock.deadline");assert.equal(dispatched,false);
}
const ref="time.cloudflare.com:123/udp";
assert.equal((await gateC(0)).code,"clock.authority");
assert.equal((await gateC(0,ref)).code,"clock.start");
assert.equal((await gateC(0,ref)).code,"clock.replay");
console.log("PASS packet validation, stop before fixtures, fixture faults and replay guard");

let allocated=false;
await assert.rejects(reference(Buffer.alloc(49),()=>{allocated=true}));
assert.equal(allocated,false);
for(const mode of ["ok","dns","timeout","send","early"]){
  let sends=0,closed=0,connect;
  const sock=Object.assign(new EventEmitter(),{
    connect(port,host,cb){
      assert.equal(port,123);assert.equal(host,"time.cloudflare.com");connect=cb;
      if(mode==="dns")return this.emit("error",Error());
      if(mode==="early")return this.emit("message",Buffer.alloc(48));
      if(mode!=="timeout")cb();
    },
    send(req,cb){sends++;if(mode==="send")cb(Error());else this.emit("message",req)},
    close(){closed++}
  });
  const req=Buffer.alloc(48);req[0]=0x23;
  const pending=reference(req,()=>sock,10);
  if(mode==="ok")await pending;else await assert.rejects(pending);
  connect();assert.equal(closed,1);assert.equal(sends,["ok","send"].includes(mode)?1:0);
}
console.log("PASS fixed destination, one send, late connection suppression, cleanup");
