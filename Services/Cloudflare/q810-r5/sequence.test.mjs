import assert from "node:assert/strict";
import {prepareAccess} from "./sequence.mjs";
const cfg={start:Date.parse("2026-01-01T08:10:45Z"),account:"a".repeat(32),
  scripts:"b".repeat(32),observability:"c".repeat(32)};
for(const scenario of ["pass","generic","second","scope","lost","stale","early","late","inactive","reused","transfer","wrongTime"]) {
  let time=cfg.start+600000, clicks=0, checks=0, plan;
  const charged=new Set();
  const io={
    now:()=>time,
    review(p){
      plan=p;
      const {role,name,not_before,expires_on}=p;
      const summary={name,account:cfg.account,absent:true,
        permission:role==="scripts"?"Workers Scripts Write":"Workers Observability Read"};
      const raw=JSON.stringify({name,not_before,expires_on,condition:{},policies:[{effect:"allow",
        permission_groups:[{id:scenario==="scope"?cfg.observability:cfg[role]}],
        resources:{["com.cloudflare.api.account."+cfg.account]:"*"}}]});
      return {summary,raw};
    },
    reserveOnce(name){
      if(charged.has(name)||scenario==="reused")return false;
      charged.add(name);
      if(scenario==="stale")time+=300000;
      return true;
    },
    submitOnce(p){
      assert.ok(charged.has(p.name));
      clicks++;
      if(scenario==="lost")throw Error("private failure detail");
      if(scenario==="generic"||(scenario==="second"&&clicks===2))return "uncertain";
      if(scenario==="transfer")return "transfer-failed";
      return "single-private-transfer";
    },
    waitUntil(t){time=scenario==="early"?t-1:scenario==="late"?cfg.start+7200000:t},
    verifyOnce(role){
      checks++;
      return {status:scenario==="inactive"?"disabled":"active",id:(role==="scripts"?"d":"e").repeat(32),
        not_before:plan.not_before,expires_on:scenario==="wrongTime"?"wrong":plan.expires_on};
    }
  };
  const result=await prepareAccess(cfg,io);
  assert.equal(result.ready,scenario==="pass");
  assert.equal(clicks,result.attempted.length);
  assert.equal(clicks,["scope","stale","reused"].includes(scenario)?0:["pass","second"].includes(scenario)?2:1);
  assert.equal(checks,scenario==="pass"?2:["second","inactive","wrongTime"].includes(scenario)?1:0);
  assert.ok(!JSON.stringify(result).includes("private failure detail"));
  if(scenario==="generic"){
    time=cfg.start+600000;
    assert.equal((await prepareAccess(cfg,io)).ready,false);
    assert.equal(clicks,1);
  }
}
console.log("PASS 12 paired issuance scenarios, reconciliation list and no automatic retry");
