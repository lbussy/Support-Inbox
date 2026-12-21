import assert from "node:assert/strict";
import {issuance} from "./issuance.mjs";

const cfg = {account:"a".repeat(32), scripts:"b".repeat(32), observability:"c".repeat(32),
  start:Date.parse("2026-01-01T08:10:45Z")};
const t = cfg.start + 600000;
function fixture(g, now=t) {
  const p = g.plan(now);
  const {name,not_before,expires_on,role} = p;
  const body = {name,condition:{},not_before,expires_on,policies:[{effect:"allow",
    resources:{["com.cloudflare.api.account."+cfg.account]:"*"},
    permission_groups:[{id:cfg[role]}]}]};
  const summary = {account:cfg.account, name, absent:true,
    permission:role==="scripts"?"Workers Scripts Write":"Workers Observability Read"};
  const meta = {not_before,expires_on,status:"active",id:(role==="scripts"?"d":"e").repeat(32)};
  return {body,summary,meta,now,role,after:Date.parse(not_before)+1000};
}
function authorize(g,f) {
  return g.authorize(f.now,f.summary,JSON.stringify(f.body,null,2));
}
function success(g,now) {
  const f=fixture(g,now);
  assert.equal(authorize(g,f),f.role);
  assert.equal(g.received(now+1000,"single-private-transfer"),f.after);
  g.verify(f.after,f.meta);
  return f;
}
const good=issuance(cfg);
const first=success(good,t);
const second=success(good,first.after);
assert.equal(second.meta.expires_on,"2026-01-01T12:09:00Z");
assert.equal(good.release(second.after),true);
assert.throws(()=>good.release(second.after));
assert.throws(()=>issuance({...cfg,observability:cfg.scripts}));
assert.throws(()=>issuance({...cfg,start:Date.parse("2026-01-01T22:00:00Z")}));
const mutations=[
  b=>b.name="falling-bush-ae39Q810 R4 155045 Scripts",
  b=>b.not_before=new Date(t-60000).toISOString(),
  b=>b.expires_on="2026-01-01T12:11:00Z",
  b=>b.condition={unexpected:true},
  b=>b.policies.push(b.policies[0]),
  b=>b.policies[0].effect="deny",
  b=>b.policies[0].permission_groups[0].id=cfg.observability,
  b=>b.policies[0].permission_groups.push({id:cfg.observability}),
  b=>b.policies[0].resources={"com.cloudflare.api.account.*":"*"},
  b=>b.policies[0].resources.unrelated="*",
  b=>b.policies[0].resources[Object.keys(b.policies[0].resources)[0]]="other",
  b=>b.policies[0].permission_groups[0].extra=true
];
for(const mutate of mutations) {
  const g=issuance(cfg), f=fixture(g);
  mutate(f.body);
  assert.throws(()=>authorize(g,f));
  assert.throws(()=>g.plan(t));
}
for(const fault of [
  (g,f)=>g.authorize(t,f.summary,'{"name":"duplicate",'+JSON.stringify(f.body).slice(1)),
  (g,f)=>g.authorize(t,f.summary,"{"),
  (g,f)=>g.authorize(t,f.summary,'null'),
  (g,f)=>{f.summary.absent=false;authorize(g,f)},
  (g,f)=>{f.summary.permission="Workers Scripts Read";authorize(g,f)},
  (g,f)=>{f.summary.account=cfg.scripts;authorize(g,f)},
  (g,f)=>{f.now=f.after;authorize(g,f)},
  (g,f)=>{f.now--;authorize(g,f)},
  (g,f)=>{authorize(g,f);authorize(g,f)},
  (g,f)=>{authorize(g,f);g.received(t,"unexpected-error")},
  (g,f)=>{authorize(g,f);g.received(t,"timeout")},
  (g,f)=>{authorize(g,f);g.received(t,"multiple-values")},
  (g,f)=>{g.stop();authorize(g,f)},
  (g,f)=>g.release(t),
  (g,f)=>{authorize(g,f);g.received(t,"single-private-transfer");g.verify(t,f.meta)}
]) {
  const g=issuance(cfg), f=fixture(g);
  assert.throws(()=>fault(g,f));
  assert.throws(()=>authorize(g,f));
  assert.throws(()=>g.release(f.after));
}
for(const change of [{status:"expired"},{id:first.meta.id},{not_before:""},{expires_on:""},{id:null}]) {
  const g=issuance(cfg);
  const f=fixture(g,success(g,t).after);
  authorize(g,f);
  g.received(f.now,"single-private-transfer");
  assert.throws(()=>g.verify(f.after,{...f.meta,...change}));
  assert.throws(()=>g.release(f.after));
}
const late=issuance(cfg);
assert.throws(()=>late.plan(cfg.start+119*60000));
console.log("PASS paired grants, exact scope, times, ambiguous writes, terminal failures and release");
