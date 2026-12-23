"""Apply R14 deltas only to the manifest-verified R13 tree."""
import sys
from pathlib import Path

def edit(file,old,new):
    p=Path(file)
    s=p.read_text()
    if old not in s:
        raise ValueError(file+" predecessor drift: "+old)
    p.write_text(s.replace(old,new))

core13="2b8fa369e858359919847164d5932d0caa08a4bcd11ef0c782cb24e986699b5c"
life="lifecycle.mjs"
if len(sys.argv)>1:
    edit(life,'const successor = "'+core13,'const r13 = "'+core13+'";\nconst successor = "'+sys.argv[1])
    edit("adapter.py",core13,sys.argv[1])
    sys.exit()

for f in ("grants/issuance","grants/reservation","grant-handoff","grant-handoff.test",
          "token-inventory","token-inventory.test","gate.test","transport.test"):
    edit(f+".mjs","R13","R14")
for old,new in [('R13 ','R14 '),('live-r13','live-r14'),('manage13','manage14'),
                ('prior=live?undefined:"4"','prior=live?undefined:"6"')]:
    edit("adapter.py",old,new)

edit("gate.mjs","2f36a8b20411186791741b2a28d339072c8945116f3c7038438ede82231f7249",
     "a056fad29f11bd2b28d10ea317911103040e868eaea7539c0c024538f92ea855")
edit("gate.mjs","[4,6].includes(s.requests)","s.requests===6")
for f in ["gate.mjs","predecessor.mjs"]:
    edit(f,"1797802150000","1797803204000")
for f in ["campaign.mjs","predecessor.mjs","test.mjs"]:
    edit(f,"r13.","r14.")
p="predecessor.mjs"
edit(p,'["4","6"].includes(requests)','requests==="6"')
edit(p,'...(requests==="6"?[["r11.E",1],["r11.Estop",1],["r11.start",1797803204000]]:[])',
       '["r13.E",1],["r13.Estop",1],["r13.start",1797803204000]')
for cap in ["test.capnp","seed.capnp"]:
    edit(cap,'(name="seed.mjs",esModule=embed "seed.mjs")',
         '(name="r13.mjs",esModule=embed "r13.mjs"),(name="seed.mjs",esModule=embed "seed.mjs")')
edit("seed.mjs",'import {Screen as R10}', 'import {Screen as R13} from "./r13.mjs";\nimport {Screen as R10}')
edit("seed.mjs"," return next;",''' const last=new R13(ctx,{...env,PHASE:"E",START:"1797803204000",PRIOR:"4"});
 last.sql.exec("INSERT INTO screen VALUES('r13.start',1797803204000)");
 last.add("E",1);
 last.halt("E");
 return last;''')
edit("test.capnp",'name="PRIOR",text="4"','name="PRIOR",text="6"')
t="test.mjs"
edit(t,'PRIOR:"4"','PRIOR:"6"')
s=Path(t).read_text()
edit(t,s[s.index("  const completePrior"):s.index("   notStopped:")],'''  if(scenario==="mismatch"){e.PRIOR="4";screen=new Screen(this.ctx,core())}
  const invalid={
   lost:"DELETE FROM screen WHERE k GLOB 'r13.*'",
   mismatch:null,
''')
for k in ["Estop","start"]:
    edit(t,"WHERE k='r11."+k+"'","WHERE k='r13."+k+"'")
edit(t,"VALUES('r11.F',1)","VALUES('r13.F',1)")
edit(t,".one().n===1797802150000",".one().n===1797803204000")
edit(t,"startOnly:\"INSERT INTO screen VALUES('r11.start',1797802150000)\"",
       "startOnly:\"DELETE FROM screen WHERE k IN ('r13.E','r13.Estop')\"")
edit(t,"attempted:\"INSERT INTO screen VALUES('r14.start',1797802150000)\"",
       "attempted:\"INSERT INTO screen VALUES('r14.start',1797803204000)\"")

edit(life,"[4,6].includes(baseline.priorRequests)","baseline.priorRequests===6")
edit(life,'[core]:[["21:38','[core]:[["21:57:58","21:58:00"],["21:56:08","21:56:11"],["21:38')
edit(life,'[ingress]:[["21:38','[ingress]:[["21:57:56","21:57:59"],["21:56:10","21:56:13"],["21:38')
edit(life,"historical<2?r12:historical<4?r10","historical<2?r13:historical<4?r12:historical<6?r10")
edit(life,'for (const x of pair) await inspect(x,false,x === core && p === "F");',
          '''// E follows preflight directly. F follows a separate authorization.
      if(p==="F") for (const x of pair) await inspect(x,false,x === core);''')
f="fixture7.mjs"
for old,new in [('priorRequests:4','priorRequests:6'),('PRIOR:"4"','PRIOR:"6"'),
 ('"21:38:49"','"21:38:49","21:56:09","21:57:58"'),
 ('"21:38:48"','"21:38:48","21:56:11","21:57:57"'),
 (':"r12.mjs"',':i<9?"r12.mjs":"r13.mjs"')]:
    edit(f,old,new)
g="gate.test.mjs"
for old,new in [('Q810R12','Q810R13'),('requests=4','requests=6'),('requests=0','requests=4,v=>v.screen.requests=0'),
                ('b.text="6"','b.text="4"'),('[4,6]','[6]'),('E:58','E:60')]:
    edit(g,old,new)

# Allow propagation only after a successful deployment. No retry.
edit("adapter.py",'with Path("manage14.mjs")',"""edit('write:(url,m,b)=>{stage=m;return api(url,m,b)}',
     'write:async(url,m,b)=>{stage=m;const value=await api(url,m,b);if(m==="POST")await propagate(guard,delay);return value}')
edit('import {settle}', 'import {propagate} from "./propagate.mjs";\\nimport {settle}')
with Path("manage14.mjs")""")
edit(life,'''    await verifyVersion(x,id);
    await checkDeployment(x,versions.get(x),false);
    await checkBindings(x,spec);''','''    await checkDeployment(x,versions.get(x),false);
    await checkBindings(x,spec);
    await verifyVersion(x,id);''')
edit(life,'const current = await read(path(x)+"/versions/"+version+"?include=modules");',
     '''let current;
    try { current = await read(path(x)+"/versions/"+version+"?include=modules"); }
    catch { throw Error("module.read"); }''')
edit(life,'catch { failures.push({target:x,step:code}); }',
     '''catch (e) {
          let reason;
          try { reason=Object.getOwnPropertyDescriptor(e,"message")?.value; } catch {}
          const step=code==="remove"&&["module.read","module.digest","version.identity"].includes(reason)?reason:code;
          failures.push({target:x,step});
        }''')
edit("supervisor.mjs",r"module\.digest",r"module\.(digest|read)")
edit("failure.mjs","query.messagesPresent","query.noticeShape query.noticeContent query.noticePrivacy")
edit("telemetry.mjs",'   mark("query."+name+"Present");','''   if(name==="messages"){
    mark("query.noticeShape");
    check(list.length<=8);
    for(const item of list){
     mark("query.noticeShape");
     check(record(item)&&Object.keys(item).every(k=>["code","message","type"].includes(k))&&
       Number.isSafeInteger(item.code)&&item.code>=0&&typeof item.message==="string"&&
       item.message.length<=256&&(!Object.hasOwn(item,"type")||item.type==="info"));
     mark("query.noticePrivacy");
     checkMetadata(item.message,[TOKEN,c.DRIVER,c.STOP]);
     mark("query.noticeContent");
     // Positive grammar only. Unclassified notices never prove completeness.
     check(/^(?:success|ok|query (?:executed|completed)(?: successfully)?|request successful)[.!]?$/i.test(item.message));
    }
    continue;
   }
   mark("query."+name+"Present");''')
d="driver.test.mjs"
edit(d,'Emessages:"query.messagesPresent"', '''Emessages:"query.noticeShape",Ewarn:"query.noticeShape",
 EpartialNotice:"query.noticeContent",Ehidden:"query.noticePrivacy",EnoticeCut:"query.count"''')
edit(d,'"Eempty","ok"','"Eempty","Enotice","ok"')
edit(d,'    case "Emessages":','''    case "Enotice":case "EnoticeCut":case "Ewarn":case "Ehidden":case "EpartialNotice":
     body.messages=[{code:1000,message:"Query completed successfully."}];
     if(scenario==="EnoticeCut")events.pop();
     if(scenario==="Ewarn")body.messages[0].type="warning";
     if(scenario==="Ehidden")body.messages[0].message=c.STOP;
     if(scenario==="EpartialNotice")body.messages.push({code:1,message:"Partial data"});
     break;
    case "Emessages":''')

edit(f,'"E","OFF"]','"E","OFF","E","OFF"]')
edit(g,'assert.throws(()=>real', '''import {propagate} from "./propagate.mjs";
let ticks=0;
await assert.rejects(propagate(()=>{if(ticks===1)throw Error("halt")},async()=>ticks++),/halt/);
assert.equal(ticks,1);
assert.throws(()=>real''')
edit(g,'for(const requests of [6])', '''await reject((f,io)=>{
 const read=io.read;
 io.read=p=>{if(p.includes("include=modules"))throw Error("private");return read(p)};
},"module.read");
for(const failAt of [0,1,6]){
 const {io,stats}=setup();
 let elapsed=0,posts=0,misses=0;
 const read=io.read,write=io.write,deployed=new Map();
 io.write=async(...args)=>{
  const result=await write(...args);
  if(args[1]==="POST"){
   deployed.set(result.id,{at:elapsed,n:++posts});
   await propagate(()=>{},async ms=>elapsed+=ms);
  }
  return result;
 };
 io.read=p=>{
  const version=deployed.get(p.split("/").pop().split("?")[0]);
  if(version){
   assert.equal(elapsed-version.at,3000);
   if(version.n===failAt){misses++;throw Error("404 10071 private")}
  }
  return read(p);
 };
 const r=await qualify(io);
 assert.equal(misses,failAt?1:0);
 assert.equal(r.failure?.code,failAt===1?"module.read":undefined);
 assert.deepEqual(stats.drivers,failAt===1?[]:["E","F"]);
 assert.deepEqual(r.closure.failures,failAt===6?[{target:core,step:"module.read"}]:[]);
 assert.ok(!JSON.stringify(r).includes("private"));
}
for(const requests of [6])''')

# Reuse the mandatory identity reads for fresh scope checks during staging.
edit(life,'async function mutate(x, method, body) {\n    identity(x,await read(path(x)),ids);',
     '''async function mutate(x, method, body, expectedLogs) {
    if(expectedLogs===undefined) identity(x,await read(path(x)),ids);
    else await inspect(x,false,expectedLogs);''')
edit(life,'mutate(x,"POST",spec)','mutate(x,"POST",spec,p==="OFF"?undefined:x===core)')
edit(life,'logging(true),logpush:false});','logging(true),logpush:false},false);')
edit(g,'for(const failAt of [0,1,6])', '''await reject((f,io)=>{
 let seen=0;
 io.read=p=>{
  const r=f.io.read(p);
  if(r.name===core&&r.subdomain&&++seen===2)r.subdomain.enabled=true;
  return r;
 };
},"route");
for(const failAt of [0,1,6])''')
edit(d,'import {collector as r10}', '''import {collector as r13} from "./r13-telemetry.mjs";
import {collector as r10}''')
edit(d,' if(scenario==="Ealternate"){\n  op="probe";',''' if(scenario==="Enotice"){
  op="probe";
  let stage;
  const old=r13(c,transport,async ms=>{now+=ms},s=>{stage=s});
  await assert.rejects(old(op,now,now));
  assert.equal(stage,"query.messagesPresent");
  assert.equal(queries,1);
  queries=0;
 }
 if(scenario==="Ealternate"){
  op="probe";''')
edit("telemetry.mjs",'["cpuTimeMs","wallTimeMs"', '["code","cpuTimeMs","wallTimeMs"')
edit(d,'Ehidden:"query.noticePrivacy"', 'Ehidden:"query.noticePrivacy",Erounded:"query.number"')
edit(d,'    case "Emessages":','''    case "Erounded":
     body.messages=[{code:1000,message:"Success"}];
     return new Response(JSON.stringify(body).replace('"code":1000','"code":1e-999'),{headers:{"Content-Type":"application/json"}});
    case "Emessages":''')

# Distinguish denied debits from DOM failure, without surfacing exceptions.
h="grant-handoff.mjs"
edit(h,'let phase="scope",result;', 'let phase="scope",result,denied=false;')
edit(h,'if(typeof charge!=="function"||await charge("E",action)!==true)return false;',
     '''try { denied=typeof charge!=="function"||await charge("E",action)!==true; }
          catch { denied=true; }
          if(denied)return false;''')
edit(h,'return stop(valid()?"dismiss":"deadline")','return stop(denied?"budget":valid()?"dismiss":"deadline")')
edit(h,'const reason=Object.getOwnPropertyDescriptor(error??{}','if(denied)return stop("budget");\n          const reason=Object.getOwnPropertyDescriptor(error??{}')
edit("grant-handoff.test.mjs","state.receive=receive;", "state.tab=tab;state.receive=receive;")
edit("grant-handoff.test.mjs","Date.now=real;",Path("paired-window.inc").read_text()+"\nDate.now=real;")

# Immediate validity. Retain the prior review cutoff independently of activation.
g="grants/issuance.mjs"
edit(g,"let state = \"plan\", index = 0, last = start, begin;",'let state = "plan", index = 0, last = start, begin, reviewEnd;')
edit(g,'''    // Set a prospective start, allowing at least three minutes for form entry.
    begin = (Math.floor(now / minute) + 4) * minute;
    requireCheck(begin + 10 * minute < endE);''','''    // The dashboard requires minute precision. No future activation delay.
    begin = Math.floor(now / minute) * minute;
    reviewEnd = begin + 4 * minute;
    requireCheck(reviewEnd + 10 * minute < endE);''')
edit(g,"now < begin - 1000","now < reviewEnd - 1000")
edit(g,"return begin + 1000;","return now;")
edit(g,"now >= begin + 1000","now >= begin")
edit("grants/sequence.mjs","      if (io.now() < earliest) await io.waitUntil(earliest);\n","")
edit("adapter.py",'with Path("manage14.mjs")',"""edit('''  async waitUntil(t){
   note("Verification scheduled "+new Date(t).toISOString());
   while(Date.now()<t){guard();await delay(Math.min(2000,t-Date.now()))}
  },
''','')
with Path("manage14.mjs")""")
t="grants/issuance.test.mjs"
edit(t,"after:Date.parse(not_before)+1000","after:now+1000")
edit(t,"f.now=f.after;","f.now+=300000;")
edit(t,"g.verify(t,f.meta)","g.verify(t-1,f.meta)")
edit(t,"const good=issuance(cfg);",'''for(const offset of [0,1,59999]){
  const g=issuance(cfg);
  let now=Math.floor(t/60000)*60000+offset;
  for(const role of ["scripts","observability"]){
    const f=fixture(g,now);
    assert.equal(Date.parse(f.body.not_before),Math.floor(now/60000)*60000);
    assert.equal(authorize(g,f),role);
    assert.equal(g.received(now,"single-private-transfer"),now);
    g.verify(now,f.meta);
    now+=61000;
  }
  assert.equal(g.release(now),true);
}
console.log("PASS both roles verified immediately across minute boundaries");
const good=issuance(cfg);''')
t="grants/sequence.test.mjs"
edit(t,'      return "single-private-transfer";','''      if(scenario==="early")time--;
      if(scenario==="late")time=cfg.start+7200000;
      return "single-private-transfer";''')
edit(t,'    waitUntil(t){time=scenario==="early"?t-1:scenario==="late"?cfg.start+7200000:t},','    waitUntil(){throw Error("unexpected verification delay")},')

