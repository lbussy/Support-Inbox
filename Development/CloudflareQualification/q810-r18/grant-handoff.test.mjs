import assert from "node:assert/strict";
import {runInNewContext} from "node:vm";
import {grantHandoff,bindPrompt} from "./grant-handoff.mjs";

const account="a".repeat(32), start=1797799516000;
const url="https://dash.cloudflare.com/"+account+"/settings/api-tokens";
const roles=["scripts","observability"], names=["S","O"].map(s=>"Q810R18-"+start+"-"+s);
const values=["s","o"].map(x=>"cfat_"+x.repeat(32)+"-error-");
const box=(role,innerText,extra={})=>({role,innerText,contains:()=>false,
  getBoundingClientRect:()=>({width:400,height:120}),...extra});
const fixture=(i,role)=>box(role,"Token created successfully\nCopy\n"+values[i]+"\n"+values[i]+"\nDone");
let now=start+5000;
const real=Date.now;
Date.now=()=>now;
function setup(){
  const state={boxes:[],rows:[],calls:0,waits:0,location:url};
  const document={querySelectorAll(selector){
    if(selector==="tbody tr")return state.rows.map(label=>box("row","",{cells:[{innerText:label}]}));
    return state.boxes.filter(b=>selector.includes('[role="'+b.role+'"]'));
  }};
  const target={
    or(){return this},filter(){return this},first(){return this},getByRole(role){if(role==="cell")return {first(){return this},async waitFor(){if(state.settle)state.settle()}};return this},
    async count(){return state.dialogs??1},
    async waitFor(){if(state.visible)throw Error("still covered")},
    async isEnabled(){return !!state.pages?.[state.page+1]},
    async click(){state.page++},
    async evaluate(fn){
      const vis={getBoundingClientRect:()=>({width:300,height:15})};
      const rows=state.pages?.[state.page]??state.rows;
      const offset=state.pages?.slice(0,state.page).flat().length??0;
      const count=state.pages?.flat().length??rows.length;
      const headers=(state.headers??["Value","Name"]).map(innerText=>({innerText}));
      const table={querySelectorAll:()=>headers};
      const panel={innerText:"Showing "+(count?offset+1:0)+"-"+(offset+rows.length)+" of "+count,
        querySelector:()=>state.busy,querySelectorAll:q=>q==="input"?[
          {...vis,value:state.filter??"",getAttribute:()=>"Search…"}
        ]:q==="tbody tr"?rows.map(label=>({...vis,closest:()=>table,cells:[
          {...vis,get innerText(){throw Error("value read")}}, {...vis,innerText:label}
        ]})):[]};
      if(state.inventoryHook)state.inventoryHook();
      return fn(panel);
    }
  };
  const tab={url:async()=>state.location,playwright:{
    getByRole:()=>target,getByText:()=>target,
    locator(selector){
      assert.equal(selector,'[role="dialog"],[role="alertdialog"]');
      return {filter(){return this},first(){return this},
        async waitFor({timeoutMs,state:status}){
        if(status==="hidden"){if(state.visible)throw Error("visible");return}
        state.waits++;
        if(timeoutMs<=0||timeoutMs>15000)throw Error("deadline");
        if(state.wait)state.wait();
      }};
    },
    evaluate:async(fn,args)=>{
      if(state.read)state.read();
      return runInNewContext("("+fn.toString()+")(args)",{args,document,
        getComputedStyle:b=>({visibility:"visible",opacity:b.opacity||"1"})});
    }
  }};
  const receive=grantHandoff(tab,account,start);
  state.run=(i,role,overrides={})=>{
    state.boxes=[box("dialog","Account API tokens"),fixture(i,role)];
    state.rows=names.slice(0,i+1);
    Object.assign(state,overrides);
    return receive(roles[i],names[i],overrides.prompt??Object.assign(async value=>{
      state.calls++;
      if(value!==values[i])throw Error("wrong synthetic value");
      return state.sink?state.sink():true;
    },{role:roles[i]}),10000);
  };
  state.tab=tab;state.receive=receive;
  return state;
}
let passed=0;
for(const a of ["dialog","alertdialog"])for(const b of ["dialog","alertdialog"]){
  const s=setup();
  for(const [i,role] of [a,b].entries()){
    const result=await s.run(i,role);
    assert.deepEqual(result,{ok:true,role:roles[i]});
  }
  assert.equal((await s.run(1,b)).code,"handoff.spent");
  assert.equal(s.calls,2);
  passed++;
}
console.log("PASS both roles in all",passed,"dialog combinations");
let rejects=0;
for(const i of [0,1])for(const role of ["dialog","alertdialog"]){
  const good=fixture(i,role), text=good.innerText, wrong=values[1-i];
  for(const [code,changes] of [
    ["ambiguous",{boxes:[box("dialog",text+" "+wrong,{contains:e=>e===good}),good]}],
    ["overlay",{boxes:[]}],
    ["overlay",{boxes:[box("status",text)]}],
    ["overlay",{boxes:[good,fixture(i,"alertdialog")]}],
    ["overlay",{boxes:[{...good,opacity:"0"}]}],
    ["rejected",{boxes:[box(role,"Error "+text)]}],
    ["rejected",{boxes:[box(role,"not created "+text)]}],
    ["rejected",{boxes:[box(role,"Token was not created successfully\n"+text)]}],
    ["format",{boxes:[box(role,text+" cfat_short")]}],
    ["format",{boxes:[box(role,text.replaceAll(values[i],values[i]+".partial"))]}],
    ["format",{boxes:[box(role,text.replaceAll(values[i],values[i]+"…"))]}],
    ["format",{boxes:[box(role,text+" cfat_"+"x".repeat(201))]}],
    ["ambiguous",{boxes:[box(role,text+" "+wrong)]}],
    ["label",{boxes:[box(role,names[1-i]+"\n"+text)]}],
    ["label",{boxes:[box(role,names[i]+"-suffix "+text)]}],
    ["scope",{location:url+"/other"}],
    ["wait",{wait(){throw Error(wrong)}}],
    ["read",{read(){throw Error(wrong)}}],
    ["sink",{sink(){throw Error(wrong)}}],
    ["sink",{sink:()=>false}],
    ["deadline",{read(){now+=11000}}],
    ["deadline",{read(){now-=1}}]
  ]){
    const s=setup();
    if(i)assert.ok((await s.run(0,"dialog")).ok);
    const result=await s.run(i,role,changes);
    assert.deepEqual(result,{ok:false,code:"handoff."+code});
    assert.equal(s.calls,i+Number(code==="sink"));
    assert.equal((await s.run(i,role)).code,"handoff.spent");
    rejects++;
  }
  const s=setup();
  if(i)await s.run(0,"alertdialog");
  for(const title of [names[i]+" was created","Successfully created your API token","API token successfully created"]){
    const pair=setup();
    if(i)assert.ok((await pair.run(0,"dialog")).ok);
    assert.ok((await pair.run(i,role,{boxes:[box(role,title+"\n"+values[i])]})).ok);
  }
  const parent=box("dialog",text,{contains:e=>e===good});
  assert.ok((await s.run(i,role,{boxes:[parent,good]})).ok);
  const detached=setup();
  if(i)await detached.run(0,"dialog");
  assert.ok((await detached.run(i,role,{rows:[],boxes:[box(role,names[i]+"\n"+text)]})).ok);
}
const drift=setup();
const moved=await drift.run(0,"dialog",{read(){drift.location=url+"/wrong"}});
assert.equal(moved.code,"handoff.scope");
assert.equal(drift.calls,0);
const late=setup();
assert.equal((await late.run(0,"dialog",{sink(){now+=12000;return true}})).code,"handoff.deadline");
assert.equal((await late.run(1,"dialog")).code,"handoff.spent");
const s=setup();
assert.equal((await s.run(1,"alertdialog")).code,"handoff.role");
assert.equal(s.waits,0);
const race=setup();
const pair=await Promise.all([race.run(0,"alertdialog"),race.run(0,"alertdialog")]);
assert.equal(pair.filter(x=>x.ok).length,1);
assert.equal(race.calls,1);
for(const shape of ["dialog","alertdialog"]){
  const session=setup();
  for(const [i,role] of roles.entries()){
    let masked=false,submitted=0;
    const app={
      getAXState:async options=>{
        if(options.emit!==false)throw Error("unsafe");
        return 'Window: "Q810 R4 R18 '+role+' transfer", App: Q810Input.\n'+
          '  1 secure text field (settable) Private Q810 input'+(masked?', Details: contains secure text':'')+
          '\n  2 button Submit\nThe focused UI element is 1 secure text field';
      },
      async setValue(field,value){masked=field===1&&value===values[i]},
      async click(button){if(button===2&&masked)submitted++}
    };
    assert.equal(await bindPrompt(app,roles[1-i]),null);
    const prompt=await bindPrompt(app,role);
    assert.ok((await session.run(i,shape,{prompt})).ok);
    assert.equal(await prompt(values[i]),false);
    assert.equal(submitted,1);
    assert.equal(await bindPrompt(app,role),null);
  }
}
for(const fault of ["wrongRole","lateRead","lateWrite","fieldChange","clickFailure","multiple"]){
  const state=setup();
  let reads=0,writes=0,clicks=0;
  const app={
    async getAXState(){
      reads++;
      if((fault==="lateRead"&&reads===2)||(fault==="lateWrite"&&reads===3))now+=11000;
      const role=fault==="wrongRole"&&reads===2?"observability":"scripts";
      return 'Window: "Q810 R4 R18 '+role+' transfer", App: Q810Input.\n'+
        '  1 secure text field'+(writes&&fault!=="fieldChange"?" contains secure text":"")+
        '\n  2 button Submit'+(fault==="multiple"?"\n  3 secure text field":"");
    },
    async setValue(){writes++},
    async click(){clicks++;throw Error(values[0])}
  };
  const prompt=await bindPrompt(app,"scripts");
  if(fault==="multiple"){assert.equal(prompt,null);continue}
  const result=await state.run(0,"alertdialog",{prompt});
  assert.deepEqual(result,{ok:false,code:fault.startsWith("late")?"handoff.deadline":"handoff.sink"});
  assert.equal(clicks,Number(fault==="clickFailure"));
  assert.equal(writes,Number(!["lateRead","wrongRole"].includes(fault)));
  assert.equal((await state.run(1,"dialog")).code,"handoff.spent");
}

// When run beside the freshly built grant guard, exercise its real sequencing
// with the browser adapter, synthetic policies and no network dispatch.
if(process.argv.includes("--paired")){
  const {prepareAccess}=await import("./grants/sequence.mjs");
  for(const fault of ["none","scripts","observability"]){
    now=start+600000;
    const state=setup(),charged=new Set();
    const cfg={start,account,scripts:"b".repeat(32),observability:"c".repeat(32),
      reserveDays:["2026-12-20","2026-12-21"]};
    let latest,verified=0;
    const result=await prepareAccess(cfg,{
      now:()=>now,
      review(plan){
        latest=plan;
        const {role,name,not_before,expires_on}=plan;
        return {summary:{name,account,absent:true,permission:role==="scripts"?"Workers Scripts Write":"Workers Observability Read"},
          raw:JSON.stringify({name,not_before,expires_on,condition:{},policies:[{effect:"allow",
            permission_groups:[{id:cfg[role]}],resources:{["com.cloudflare.api.account."+account]:"*"}}]})};
      },
      reserveOnce(name){if(charged.has(name))return false;charged.add(name);return true},
      async submitOnce(plan){
        const i=roles.indexOf(plan.role);
        assert.equal(plan.name,names[i]);
        assert.ok(charged.has(plan.name));
        const transfer=await state.run(i,i?"dialog":"alertdialog",fault===plan.role?{boxes:[]}:{rows:[]});
        return transfer.ok?"single-private-transfer":"unverified";
      },
      waitUntil(t){now=t},
      verifyOnce(role){
        verified++;
        return {status:"active",id:(role==="scripts"?"d":"e").repeat(32),
          not_before:latest.not_before,expires_on:latest.expires_on};
      }
    });
    assert.equal(result.ready,fault==="none");
    assert.equal(verified,fault==="none"?2:fault==="scripts"?0:1);
    assert.deepEqual(result.attempted,names.slice(0,fault==="scripts"?1:2));
    assert.equal(state.calls,verified);
  }
  console.log("PASS generated paired supervisor success and overlay holds without inventory");
}

// Exercise the actual browser entry point against the paired DOM fixtures.
import {browserWindow} from "./browser-window.mjs";
for(const kind of ["dialog","alertdialog"])for(const mode of ["direct","unlabeled"]){
  for(const target of [0,1]){
    now=start+5000;
    const s=setup(), w=browserWindow(s.tab,account,start);
    const {issue,reconcile,form,snapshot}=w;
    s.page=0;s.pages=[["other"],["other2"]];
    await reconcile("C");
    assert.equal(snapshot().C,5);
    w.advance("E");
    const nop={click:async()=>{}};
    for(let i=0;i<=target;i++){
      s.location=url+"/create";
      s.boxes=[mode==="direct"?box(kind,names[i]+"\n"+fixture(i,kind).innerText):fixture(i,kind)];
      s.pages=[["other"]];
      const plan={role:roles[i],name:names[i],not_before:new Date(Math.floor(now/60000)*60000).toISOString().replace(".000Z","Z"),
        expires_on:new Date((Math.floor(start/60000)+239)*60000).toISOString().replace(".000Z","Z")};
      const sink=Object.assign(async v=>{assert.equal(v,values[i]);s.calls++;return true},{role:roles[i]});
      const button={click:async()=>{s.location=url}};
      const before=snapshot().E;
      const result=await issue(plan,button,sink);
      assert.equal(result.ok,true,mode+" "+i+" "+result.code);
      assert.equal(s.calls,i+1);
      assert.equal(snapshot().C,5);
      assert.equal(snapshot().E,before+1);
    }
    if(target===1){
      s.pages=[["other"],names];
      w.advance("F");
      await assert.rejects(form(nop),/phase/);
      s.page=0;
      await reconcile("F",names);
      assert.equal(snapshot().F,1);
      for(let k=1;k<40;k++){
        s.page=0;
        await reconcile("F",names);
      }
      s.page=0;
      await assert.rejects(reconcile("F",names),/budget/);
      now=start+210*60000;
      await assert.rejects(reconcile("F",names),/deadline/);
    }else assert.throws(()=>w.advance("F"),/grants/);
    w.advance("X");
    s.pages=[["other"],["other2"]];s.page=0;
    await reconcile("X");
    assert.equal(snapshot().X,1);
  }
}
console.log("PASS both roles through shared C/E/X ledger, paired overlays, one submit per role");


Date.now=real;
console.log("PASS",rejects,"failure cases, nested overlays, exact labels, order and single transfer");
