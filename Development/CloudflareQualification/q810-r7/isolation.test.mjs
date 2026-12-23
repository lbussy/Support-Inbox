import {halt} from "./failure.mjs";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {bindings, controls, core, ingress, inventory, isolation, production} from "./isolation.mjs";
import {qualify} from "./supervisor.mjs";
import {recovery} from "./lifecycle.mjs";

const a="a".repeat(32), b="b".repeat(32), ns="c".repeat(32), prod="d".repeat(32);
const ids={[core]:a,[ingress]:b};
const from=Date.parse("2026-12-20T16:17:12Z"), window={from,to:from+30000};
const created_on=new Date(from+2000).toISOString();
const caller={id:b,name:ingress};
const self={worker_id:a,worker_name:core,namespace_id:ns,namespace_name:core+"_Screen"};
const refs={workers:[caller],durable_objects:[self]};
const worker=(x,references)=>({id:ids[x],name:x,references,created_on,
  subdomain:{enabled:false,previews_enabled:false,url:"https://"+x+".wsprrypi.workers.dev"},
  observability:{enabled:false},logpush:false});
const original=worker(core,refs);
assert.equal(caller.worker_id,undefined); // R5 rejects the documented service reference.
assert.notEqual(caller.worker_id,b);
isolation(core,original,ids,ns);
isolation(core,worker(core,{workers:[caller]}),ids,ns);
isolation(ingress,worker(ingress,{}),ids,ns);
for(const bad of [
  {},null,[],{workers:null},{workers:{}},{workers:[]},{workers:[null]},
  {workers:[caller,caller]},{workers:[caller,{name:production,id:prod}]},
  {workers:[{worker_id:b,worker_name:ingress}]},{workers:[{...caller,worker_id:b}]},
  {workers:[{...caller,id:prod}]},{workers:[{...caller,name:production}]},
  {...refs,domains:[{}]},{...refs,routes:[{}]},{...refs,queues:[{}]},
  {...refs,dispatch_namespace_outbounds:[{}]},{...refs,new_kind:[]},
  {...refs,durable_objects:[caller]},{...refs,durable_objects:[self,self]},
  ...Object.keys(self).map(k=>({...refs,durable_objects:[{...self,[k]:prod}]}))
]) assert.throws(()=>isolation(core,worker(core,bad),ids,ns));
assert.throws(()=>isolation(ingress,worker(ingress,refs),ids,ns));
assert.throws(()=>isolation(core,original,ids,prod));
assert.throws(()=>isolation(core,original,{[core]:a,[ingress]:a},ns));
const rows=[original,worker(ingress,{}),{id:prod,name:production}];
const page={count:3,page:1,total_count:3};
for(const wrong of [[...rows,rows[0]],rows.slice(0,2),[rows[0],rows[0],rows[2]],
  [{...original,created_on:"old"},...rows.slice(1)]])
  assert.throws(()=>inventory(wrong,page,window));
assert.throws(()=>inventory(rows,{...page,total_count:4},window));
for(const w of [{...original,logpush:true},{...original,tail_consumers:[{}]},
  {...original,subdomain:{...original.subdomain,previews_enabled:true}},
  {...original,observability:{enabled:false,traces:{enabled:true}}}])
  assert.throws(()=>controls(core,w,ids,false,false));
const service={type:"service",name:"CORE",service:core};
for(const changed of [{service:production},{entrypoint:"other"},{environment:"staging"},{version_id:"old"}])
  assert.throws(()=>bindings(ingress,[{...service,...changed}],[service],ns));
console.log("PASS service vs object fields, exact caller set, wrong IDs, scope and exposure");

function fixture() {
  const workers=structuredClone(rows);
  const scripts=new Map(workers.slice(0,2).map(w=>[w.id,w]));
  const baseline={priorRequests:2,priorEOnly:true,noAlternateIngress:true,priorClosure:true};
  const history={}, versions=new Map(), writes=[], evidence=[];
  let seq=0, reads=0;
  function payload(x,p,first){
    assert.equal(first,false);
    const file=x===core?"candidate.mjs":"front.mjs";
    const vars={PHASE:p};
    if(p!=="OFF")Object.assign(vars,{START:String(from)},x===core?
      {OPEN:"1",PR:"2",CLOSED:"3"}:{HOST:ingress+".wsprrypi.workers.dev"});
    const list=Object.entries(vars).map(([name,text])=>({name,text,type:"plain_text"}));
    if(p!=="OFF")for(const name of x===core?["ADMIN","READER","KEY","SEAL"]:["DRIVER","STOP"])
      list.push({type:"secret_text",name,text:(name==="DRIVER"&&p==="F"?"7":String(1+["SEAL","ADMIN","READER","KEY","DRIVER","STOP"].indexOf(name))).repeat(64)});
    list.push(x===core?{type:"durable_object_namespace",name:"SCREEN",class_name:"Screen"}:service);
    return {main_module:file,compatibility_date:"2026-11-01",bindings:list,
      modules:[{name:file,content_base64:readFileSync(file).toString("base64")}]};
  }
  function install(x,v){
    const id=String(++seq).padStart(8,"0")+"-0000-4000-8000-000000000000";
    versions.set(id,{...v,id});
    history[x].unshift({created_on,versions:[{version_id:id,percentage:100}]});
    return {id};
  }
  for(const x of [core,ingress]){
    history[x]=[];
    const times=x===core?["16:17:14","16:17:26","16:17:31","16:51:08","16:52:37"]:
                         ["16:17:17","16:17:28","16:51:10","16:52:35"];
    for(const [i,p] of (x===core?["OFF","E","OFF","E","OFF"]:["OFF","OFF","E","OFF"]).entries()){
      const v=payload(x,p,false);
      if(x===core)v.modules[0].content_base64=readFileSync("previous.mjs").toString("base64");
      install(x,v);
      history[x][0].created_on="2026-12-20T"+times[i]+"Z";
    }
    baseline[x]=history[x].map(d=>d.versions[0].version_id.slice(0,8));
  }
  function read(path){
    reads++;
    const [prefix,kind,id,action,version]=path.split("/");
    assert.equal(prefix,"workers");
    if(kind==="scripts"){
      assert.ok([core,ingress].includes(id));
      if(action==="deployments?per_page=20")return {deployments:history[id]};
      assert.equal(action,"settings");
      const v=versions.get(history[id][0].versions[0].version_id);
      return {bindings:v.bindings.map(item=>item.name==="SCREEN"?{...item,namespace_id:ns}:item)};
    }
    assert.equal(kind,"workers");
    assert.ok(scripts.has(id));
    if(!action)return scripts.get(id);
    assert.equal(action,"versions");
    return versions.get(version.split("?")[0]);
  }
  function write(path,method,body){
    writes.push(method);
    const w=scripts.get(path.split("/")[2]);
    assert.ok(w);
    if(method==="PATCH"){
      if(body.subdomain?.enabled)assert.equal(w.name,ingress);
      if(body.subdomain)Object.assign(w.subdomain,body.subdomain);
      if(body.observability)w.observability=body.observability;
      return w;
    }
    assert.equal(method,"POST");
    assert.equal(path,"workers/workers/"+w.id+"/versions?deploy=true");
    assert.ok(!body.migrations);
    return install(w.name,body);
  }
  const io={window,baseline,payload,record:(...v)=>evidence.push(v),read,write,
    list(path){assert.equal(path,"workers/workers?per_page=10");reads++;return {result:workers,result_info:page}}};
  const flow=recovery(io);
  return {io,workers,history,baseline,versions,writes,flow,evidence,count:()=>reads+writes.length};
}
for(const damage of [
  f=>f.baseline.priorRequests=0, f=>f.baseline.priorEOnly=false,
  f=>f.history[core][0].created_on=f.history[core][1].created_on,
  f=>f.versions.values().next().value.modules[0].content_base64=readFileSync("candidate.mjs").toString("base64"), f=>f.history[core].pop(),
  f=>f.history[core][0].versions[0].percentage=50,
  f=>f.history[ingress][1].created_on="old",
  f=>f.versions.values().next().value.modules[0].content_base64="bad",
  f=>f.workers[0].references.workers=[], f=>f.workers[1].subdomain.enabled=true,
  f=>f.workers[0].id=prod,f=>f.workers[0].references.durable_objects[0].namespace_id=prod
]){
  const f=fixture();damage(f);
  await assert.rejects(f.flow.preflight());
  await assert.rejects(f.flow.stage("E"));
  assert.deepEqual(await f.flow.close(),{untouched:true});
  assert.equal(f.writes.length,0);
}
const f=fixture();
await f.flow.preflight();
assert.equal(f.writes.length,0);
let prior=0;
for(const p of ["E","F"]){
  await f.flow.stage(p);
  await f.flow.enable(p);
  assert.ok(f.flow.current());
  await f.flow.disable(p);
  assert.throws(()=>f.flow.current());
  const calls=f.count()-prior;
  assert.ok(calls+(p==="E"?3:0)<=(p==="E"?60:40));
  console.log("PASS mock management operations",p,calls);
  prior=f.count();
}
assert.deepEqual((await f.flow.close()).failures,[]);
assert.ok(f.count()-prior<=50);
console.log("PASS mock closure operations",f.count()-prior);
const drift=fixture();
await drift.flow.preflight();
await drift.flow.stage("E");
drift.workers[0].references.workers.push({id:prod,name:production});
await assert.rejects(drift.flow.enable("E"),/caller.count/);
assert.ok(!drift.workers[1].subdomain.enabled);
assert.deepEqual((await drift.flow.close()).failures,[{target:core,step:"verify"}]);
assert.ok(drift.workers.slice(0,2).every(w=>!w.subdomain.enabled&&!w.observability.enabled));
assert.throws(()=>drift.flow.current());
console.log("PASS no mutation on uncertain recovery, caller drift blocks enable, both OFF despite drift");
for(const fault of ["none","missing","drift","driver","measured","denial","evidence","closure"]) {
  const s=fixture(), calls=[];
  if(fault==="missing")s.workers[0].references.workers=[];
  let closing=false;
  const report=await qualify({...s.io,
    authorized:()=>true,
    ready(){
      if(fault==="drift")s.workers[0].references.workers[0].id=prod;
      return true;
    },
    drive(p,version){
      assert.ok(version && s.workers[1].subdomain.enabled && !s.workers[0].subdomain.enabled);
      calls.push(p);
      if(fault==="measured")throw halt("probe","query.count",true,200,3);
      if(fault==="driver")throw Error("private synthetic exception");
      return p;
    },
    denied(){return fault!=="denial" && !s.workers[1].subdomain.enabled},
    accept(p,v){return fault!=="evidence" && p===v},
    beginClosure(){closing=true},
    write(path,method,body){
      if(fault==="closure" && closing && path.endsWith(b) && method==="PATCH")throw Error();
      return s.io.write(path,method,body);
    }
  });
  assert.ok(closing);
  assert.equal(calls.includes("F"),["none","closure"].includes(fault));
  assert.equal(report.failure===undefined,["none","closure"].includes(fault));
  if(fault==="measured")assert.deepEqual(report.failure.detail,{operation:"probe",reason:"query.count",shutdown:"acknowledged",http:200,events:3});
  if(fault==="missing")assert.equal(s.writes.length,0);
  if(fault==="drift")assert.equal(report.failure.code,"caller.id");
  if(fault==="closure")assert.deepEqual(report.closure.failures,[{target:ingress,step:"disable"}]);
  if(fault==="none")assert.deepEqual(report.evidence,["E","F"]);
  assert.ok(!JSON.stringify(report).includes("private synthetic"));
  assert.ok(s.workers.slice(0,2).every(w=>!w.subdomain.enabled&&!w.observability.enabled));
}
console.log("PASS supervised phase sequence, no F after E failure, independent closure reporting");
