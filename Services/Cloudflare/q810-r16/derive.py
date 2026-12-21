"""Derive R16 solely from a fresh, digest-checked R15 staging tree."""
from pathlib import Path
import sys

def edit(file,old,new,count=1):
    path=Path(file)
    text=path.read_text()
    if text.count(old)!=count:
        raise ValueError(f"{file}: expected {count} occurrences of {old!r}, found {text.count(old)}")
    path.write_text(text.replace(old,new))
life="lifecycle.mjs"
digest="74fee472d33358f4228f1858f473d64dbe915b0c3574e50a0a27280b6f451b8a"
if len(sys.argv)>1:
    edit(life,'const successor = "'+digest,'const r15 = "'+digest+'";\nconst successor = "'+sys.argv[1])
    edit("adapter.py",digest,sys.argv[1])
    sys.exit()

def replace(file,old,new):
    count=Path(file).read_text().count(old)
    if not count: raise ValueError((file,old))
    edit(file,old,new,count)

for name in ("browser-window","browser-window.test","grants/issuance","grants/reservation",
             "grant-handoff","grant-handoff.test","token-inventory","token-inventory.test",
             "gate.test","transport.test"):
    replace(name+".mjs","R15","R16")
for a,b in [('live-r15','live-r16'),('R15 ','R16 '),('manage15','manage16'),
            ('prior=live?undefined:"8"','prior=live?undefined:"10"'),('1797811200000','1797854400000')]:
    edit("adapter.py",a,b)

# Commit the four new prefixes separately, preserving the R15 suffix commitment.
gate="gate.mjs"
edit(gate,'  check(hash([account,prefixes(core),prefixes(ingress)])===historyPin,',
'''  check(hash([prefixes(core.slice(0,2)),prefixes(ingress.slice(0,2))])===latestPin &&
    hash([account,prefixes(core.slice(2)),prefixes(ingress.slice(2))])===historyPin,''')
edit(gate,'const historyPin=', '''const latestPin=hash([["edfdf489","8e12dd93"],["2a4b670d","1d6f9bf1"]]);
const historyPin=''')
edit(gate,'s.requests===8','s.requests===10')
edit(gate,'start>1797808403000','start>1797851013000')
edit(life,'priorRequests===8','priorRequests===10')
edit(life,'[core]:[["23:24','[core]:[["11:10:00","11:10:03"],["11:08:21","11:08:24"],["23:24')
edit(life,'[ingress]:[["23:24','[ingress]:[["11:09:54","11:09:57"],["11:08:25","11:08:28"],["23:24')
edit(life,'.map(utc)', '.map(t=>i<2?Date.parse("2026-12-21T"+t+"Z"):utc(t))')
edit(life,'historical<2?r14:historical<4?r13:historical<6?r12:historical<8?r10',
     'historical<2?r15:historical<4?r14:historical<6?r13:historical<8?r12:historical<10?r10')
edit(life,'''    await checkDeployment(x,versions.get(x),false);
    await checkBindings(x,spec);''','''    // E rechecks both deployments and bindings after operator clearance, before enable.
    if(p!=="E"){
      await checkDeployment(x,versions.get(x),false);
      await checkBindings(x,spec);
    }''')
edit(life,'Deployment, binding and code already checked.', 'Only module bytes have been checked at this point.')

f="fixture7.mjs"
for a,b in [('priorRequests:8','priorRequests:10'),('PRIOR:"8"','PRIOR:"10"'),
 ('"23:24:53"','"23:24:53","11:08:22","11:10:01"'),
 ('"23:24:48"','"23:24:48","11:08:26","11:09:55"'),
 (':"r14.mjs"',':i<13?"r14.mjs":"r15.mjs"'),
 ('"2026-12-20T"+times[i]', '(i>=times.length-2?"2026-12-21T":"2026-12-20T")+times[i]')]:
    edit(f,a,b)
edit(f,'"E","OFF"]','"E","OFF","E","OFF"]',2)
g="gate.test.mjs"
for a,b in [('Q810R14','Q810R15'),('20T23:40','21T23:40'),('20","2026-12-21','21","2026-12-22'),
 ('requests=8','requests=10'),('requests=6','requests=8,v=>v.screen.requests=11,v=>v.screen.requests=6'),
 ("requests='8'","requests='10'"),('b.text="6"','b.text="8"'),('[8]','[10]'),('checked,25','checked,29'),('all 25','all 29'),
 ('history:[account,sample[core],sample[ingress]]','history:[account,sample[core].slice(2),sample[ingress].slice(2)]'),
 ('writeFileSync(dir+"/gate.mjs",code);','''code=code.replace(/const latestPin=.*;/,'const latestPin="'+pin([sample[core].slice(0,2),sample[ingress].slice(0,2)])+'";');
writeFileSync(dir+"/gate.mjs",code);''')]:
    edit(g,a,b)

p="predecessor.mjs"
for file in (p,"campaign.mjs","test.mjs"):
    replace(file,"r15.","r16.")
edit(p,'start>1797808403000&&requests==="8"','start>1797851013000&&requests==="10"')
edit(p,'ORDER BY k LIMIT 13','ORDER BY k LIMIT 16')
edit(p,'["r7.E",1]', '\n  ["r15.E",1],["r15.Estop",1],["r15.start",1797851013000],["r7.E",1]')
for cap in ["test.capnp","seed.capnp"]:
    edit(cap,'(name="r14.mjs",esModule=embed "r14.mjs")',
         '(name="r15.mjs",esModule=embed "r15.mjs"),(name="r14.mjs",esModule=embed "r14.mjs")')
edit("test.capnp",'name="PRIOR",text="8"','name="PRIOR",text="10"')
edit("seed.mjs",'import {Screen as R14}', 'import {Screen as R15} from "./r15.mjs";\nimport {Screen as R14}')
edit("seed.mjs"," return recent;",''' const prev=new R15(ctx,{...env,PHASE:"E",START:"1797851013000",PRIOR:"8"});
 prev.sql.exec("INSERT INTO screen VALUES('r15.start',1797851013000)");
 prev.add("E",1);
 prev.halt("E");
 return prev;''')
t="test.mjs"
for a,b in [('PRIOR:"8"','PRIOR:"10"'),('e.PRIOR="6"','e.PRIOR="8"'),('r14.','r15.'),
 ('1797808403000','1797851013000'),('"eight"','"ten"'),('length===12);\n  check(sql.exec','length===15);\n  check(sql.exec'),
 ('replay15','replay16'),('duplicate14','duplicate15'),('malformed14','malformed15')]:
    replace(t,a,b)
v="telemetry.mjs"
s=Path(v).read_text()
edit(v,s[s.index("   const log=pair.find"):s.index("   return {operation:op,layer")],'''   mark("pair.count",op,undefined,undefined,layer);
   check(pair.length===2);
   const {cpu,wall}=measurePair(pair,"q810."+PHASE+"."+op+"."+layer,mark,check);
''')
Path(v).write_text('import {measurePair} from "./evidence.mjs";\n'+Path(v).read_text())
for file in ("operator.mjs","failure.mjs"):
    replace(file,"pair.type","pair.count")

d="driver.test.mjs"
edit(d,'const faults={','''const faults={
 Eambiguous:"pair.time",EwrongOp:"pair.marker",EpartialTime:"pair.time",EnoMarker:"pair.marker",''')
edit(d,'    case "Ealternate":for', '''    case "Eambiguous":events[1].$workers.cpuTimeMs=9;break;
    case "EpartialTime":delete events[3].$workers.wallTimeMs;break;
    case "EwrongOp":events[0].$metadata.message="q810.E.other.worker";break;
    case "EnoMarker":for(const e of events)delete e.$metadata.message;break;
    case "Elabels":case "labels":
     for(const [i,e] of events.entries()){
      delete e.$metadata.type;
      if(i%2) {
       delete e.$workers.cpuTimeMs;
       delete e.$workers.wallTimeMs;
       delete e.$workers.outcome;
      }else{
       e.$metadata.type="invocation";
       e.$metadata.message="POST /";
      }
     }
     events.reverse();
     break;
    case "Ealternate":for''')
edit(d,'"Ealternate","Estructured"', '"Ealternate","Estructured","Elabels","labels","Ecross"',2)
edit(d,'"EprivacyExtra","Ecross","Enoid"', '"EprivacyExtra","Enoid"')
edit(d,'Ecross:"pair.request",','')
edit(d,' if(scenario==="Ealternate"){',''' if(scenario==="Elabels"){
  op="probe";
  let stage;
  const {collector}=await import("./r15-telemetry.mjs");
  const old=collector(c,transport,async ms=>{now+=ms},s=>{stage=s});
  await assert.rejects(old(op,now,now));
  assert.equal(stage,"pair.type");
  queries=0;
 }
 if(scenario==="Ealternate"){''')

edit(d,'   const w=events[0].$workers;', '''   // Model distinct data-bearing records. Only invocation rows supply CPU.
   for (const i of [1,3]) {
    delete events[i].$workers.cpuTimeMs;
    delete events[i].$workers.wallTimeMs;
    delete events[i-1].$metadata.message;
   }
   const w=events[0].$workers;''')
edit(d,'events[1].$workers.cpuTimeMs=9;', 'events[1].$workers.cpuTimeMs=9;events[1].$workers.wallTimeMs=5;')
edit(d,'delete events[3].$workers.wallTimeMs;', 'events[3].$workers.cpuTimeMs=1;')
edit(d,'["ok","badStop"]','["ok","labels","badStop"]')
edit(d,'R11 offline telemetry','R15 pair.type replay, R16 content-based telemetry')
edit(d,'const faults={','''const faults={
 EoneRow:"pair.time",EobjectHigh:"cpu.margin",EobjectConflict:"pair.request",EobjectMissing:"pair.marker",
 EobjectWrong:"pair.count",''')
edit(d,'    case "Eambiguous":','''    case "EoneRow":
     events[0].$metadata.message=events[1].$metadata.message;
     delete events[1].$metadata.message;
     break;
    case "EobjectHigh":events[2].$workers.cpuTimeMs=7;break;
    case "EobjectConflict":events[3].$workers.requestId="wrong";break;
    case "EobjectMissing":delete events[3].$metadata.message;break;
    case "EobjectWrong":events[2].$workers.executionModel="stateless";break;
    case "Eambiguous":''')

edit(g,'"binding","deployment"]','"binding","deployment","priorDrift","coreAllocation"]')
edit(g,'const target=fault==="core"?core:ingress;', 'const target=["core","priorDrift","coreAllocation"].includes(fault)?core:ingress;')
edit(g,'if(fault==="deployment")current.percentage=99;', '''if(fault==="deployment"||fault==="coreAllocation")current.percentage=99;
  if(fault==="priorDrift")f.versions.get(current.version_id).bindings.find(b=>b.name==="PRIOR").text="8";''')
edit(g,'binding:"binding.service",deployment:', 'priorDrift:"binding.constant",coreAllocation:"history.identity",binding:"binding.service",deployment:')
edit(g,'six pre-exposure','eight pre-exposure')
edit(g,' await reject(f=>f.history[x].pop()', ''' await reject(f=>{
  const v=f.history[x][2].versions[0],old=f.versions.get(v.version_id);
  v.version_id="fedcfedc"+v.version_id.slice(8);
  f.versions.set(v.version_id,{...old,id:v.version_id});
 },"history.pins");
 await reject(f=>f.history[x].pop()''')
