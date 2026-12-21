"""Derive R17 solely from a fresh, digest-checked R16 staging tree."""
from pathlib import Path
import sys

def edit(file,old,new,count=1):
    path=Path(file)
    text=path.read_text()
    if text.count(old)!=count:
        raise ValueError(f"{file}: expected {count} occurrences of {old!r}, found {text.count(old)}")
    path.write_text(text.replace(old,new))
life="lifecycle.mjs"
digest="9dab9e750ef38917751ad7ac1cc22a5f47053fee21403159a6decea6ed903d13"
if len(sys.argv)>1:
    edit(life,'const successor = "'+digest,'const r16 = "'+digest+'";\nconst successor = "'+sys.argv[1])
    edit("adapter.py",digest,sys.argv[1])
    sys.exit()

def rep(file,old,new):
    count=Path(file).read_text().count(old)
    if not count: raise ValueError((file,old))
    edit(file,old,new,count)

for name in ("browser-window","browser-window.test","grants/issuance","grants/reservation",
             "grant-handoff","grant-handoff.test","token-inventory","token-inventory.test",
             "gate.test","transport.test"):
    rep(name+".mjs","R16","R17")
for a,b in [('live-r16','live-r17'),('R16 ','R17 '),('manage16','manage17'),
            ('prior=live?undefined:"10"','prior=live?undefined:"15"'),('1797854400000','1797858000000')]:
    edit("adapter.py",a,b)
edit("adapter.py",'with Path("manage17.mjs")', '''edit("deployments?per_page=20","deployments?per_page=25")
edit("PHASE:p}).run()", "PHASE:p},undefined,undefined,row=>note(JSON.stringify(row))).run()")
with Path("manage17.mjs")''')

# The prior campaign stopped after the second F operation.
gate="gate.mjs"
g="gate.test.mjs"
f="fixture7.mjs"
for file in (gate,g,life,f,"inventory.mjs"):
    rep(file,"priorEOnly","priorClosedStop")
edit(gate,'[["edfdf489","8e12dd93"],["2a4b670d","1d6f9bf1"]]',
     '[["2920a9e4","894beb1f","3448bdb3","edfdf489","8e12dd93"],["b2e9f220","a2dd87b4","95d359a3","2a4b670d","1d6f9bf1"]]')
for file in (gate,g):
    rep(file,"slice(0,2)","slice(0,5)")
    rep(file,"slice(2)","slice(5)")
edit(gate,'s.requests===10','s.requests===15')
edit(gate,'start>1797851013000','start>1797853519000')
edit(life,'priorRequests===10','priorRequests===15')
edit(life,'[core]:[["11:10','[core]:[["11:53:57","11:54:00"],["11:51:13","11:51:16"],["11:48:19","11:48:22"],["11:10')
edit(life,'[ingress]:[["11:09','[ingress]:[["11:53:52","11:53:55"],["11:51:18","11:51:21"],["11:48:24","11:48:27"],["11:09')
edit(life,'i<2?Date.parse','i<5?Date.parse')
edit(life,'historical<2?r15:historical<4?r14:historical<6?r13:historical<8?r12:historical<10?r10',
     'historical<3?r16:historical<5?r15:historical<7?r14:historical<9?r13:historical<11?r12:historical<13?r10')
for file in (life,f):
    edit(file,"deployments?per_page=20","deployments?per_page=25")
edit(life,'  async function checkDeployment', '''  // Pin every deployment before writes. Recheck the three oldest inactive
  // modules per Worker under F authority, before staging or opening F.
  const archived = [];
  async function checkDeployment''')
edit(life,'        await verifyVersion(x,v.version_id,i);','''        if(i < expected.length-3) await verifyVersion(x,v.version_id,i);
        else archived.push([x,v.version_id,i]);''')
edit(life,'      // E follows preflight directly.', '''      if(p==="F"){
        check(archived.length===6,"history.count");
        for(const [x,id,index] of archived) await verifyVersion(x,id,index);
      }
      // E follows preflight directly.''')

for a,b in [('priorRequests:10','priorRequests:15'),('PRIOR:"10"','PRIOR:"15"'),
 ('"11:10:01"','"11:10:01","11:48:20","11:51:14","11:53:58"'),
 ('"11:09:55"','"11:09:55","11:48:25","11:51:19","11:53:53"'),
 (':"r15.mjs"',':i<15?"r15.mjs":"r16.mjs"'),('i>=times.length-2','i>=times.length-5'),
 ('return {deployments:history[id]}','return {deployments:history[id].slice(0,25)}')]:
    edit(f,a,b)
edit(f,'"E","OFF"]','"E","OFF","E","F","OFF"]',2)
for a,b in [('Q810R15','Q810R16'),('requests=10','requests=15'),
 ('requests=8','requests=10,v=>v.screen.requests=14,v=>v.screen.requests=16,v=>v.screen.requests=8'),
 ("requests='10'","requests='15'"),('[10]','[15]'),('F:28','F:34'),('all 29 historical reads','29 recent historical reads'),
 ('f.history[x][2]','f.history[x][5]')]:
    edit(g,a,b)
rep(g,'.text="8"','.text="10"')
edit(g,'  await reject(f=>f.versions.get(f.history[x][i].versions[0].version_id).modules[0].content_base64="","module.digest");','''  const damage=f=>f.versions.get(f.history[x][i].versions[0].version_id).modules[0].content_base64="";
  if(i<sample[x].length-3) await reject(damage,"module.digest");
  else {
    const {io,stats,f}=setup();
    damage(f);
    const result=await qualify(io);
    assert.equal(result.failure.phase,"F");
    assert.equal(result.failure.code,"module.digest");
    assert.deepEqual(stats.drivers,["E"]);
    assert.deepEqual(result.closure.failures,[]);
  }''')

p="predecessor.mjs"
for file in (p,"campaign.mjs","test.mjs"):
    rep(file,"r16.","r17.")
edit(p,'start>1797851013000&&requests==="10"','start>1797853519000&&requests==="15"')
edit(p,'ORDER BY k LIMIT 16','ORDER BY k LIMIT 22')
edit(p,'["r7.E",1]', '''
  ["r16.E",1],["r16.Estop",1],["r16.F",2],["r16.Fstop",1],["r16.reads",1],["r16.start",1797853519000],
  ["r7.E",1]''')
for cap in ["test.capnp","seed.capnp"]:
    edit(cap,'(name="r15.mjs",esModule=embed "r15.mjs")',
         '(name="r16.mjs",esModule=embed "r16.mjs"),(name="r15.mjs",esModule=embed "r15.mjs")')
edit("test.capnp",'name="PRIOR",text="10"','name="PRIOR",text="15"')
edit("seed.mjs",'import {Screen as R15}', 'import {Screen as R16} from "./r16.mjs";\nimport {Screen as R15}')
edit("seed.mjs"," return prev;",''' const stopped=new R16(ctx,{...env,PHASE:"E",START:"1797853519000",PRIOR:"10"});
 stopped.sql.exec("INSERT INTO screen VALUES('r16.start',1797853519000)");
 stopped.add("E",1);
 stopped.halt("E");
 stopped.add("F",25);
 stopped.add("F",25);
 stopped.add("reads",10);
 stopped.halt("F");
 return stopped;''')
t="test.mjs"
for a,b in [('PRIOR:"10"','PRIOR:"15"'),('e.PRIOR="8"','e.PRIOR="10"'),('r15.','r16.'),
 ('1797851013000','1797853519000'),('"ten"','"fifteen"'),('length===15);','length===21);'),
 ('replay16','replay17'),('duplicate15','duplicate16'),('malformed15','malformed16'),
 ("INSERT INTO screen VALUES('r16.F',1)","UPDATE screen SET n=3 WHERE k='r16.F'")]:
    rep(t,a,b)
edit(t,'   lost13:', '''   lostF:"DELETE FROM screen WHERE k='r16.Fstop'",
   readsDrift:"UPDATE screen SET n=2 WHERE k='r16.reads'",
   partialF:"UPDATE screen SET n=1 WHERE k='r16.F'",
   priorLink:"INSERT INTO screen VALUES('r16.links',1)",
   lost13:''')
edit(t,'["fifteen","lost13"','["fifteen","lostF","readsDrift","partialF","priorLink","lost13"')
# Functional progress is recorded before the collector is invoked.
o="operator.mjs"
edit(o,'import {halt}', 'import {progress} from "./results.mjs";\nimport {halt}')
edit(o,'setTimeout(resolve,ms))){','setTimeout(resolve,ms)),emit=()=>{}){')
edit(o,'   const reports=[];', '   const reports=[];\n   const record=progress(config.PHASE,emit);')
edit(o,'     const evidence=await measure','     record(row.op,false);\n     const evidence=await measure')
edit(o,'     reports.push({...row,elapsed:to-from,metrics:review(row.op,evidence)});',
     '     reports.push({...row,elapsed:to-from,metrics:review(row.op,evidence)});\n     record(row.op,true);')

v="telemetry.mjs"
edit(v,'group.total_count===4','group.total_count===result.events.count')
edit(v,'result.events.count===4&&events.length===4','result.events.count===events.length&&events.length>=2&&events.length<=4')
edit(v,'check(pair.length===2);','check(pair.length===1||pair.length===2);')
edit("evidence.mjs",'// A single row cannot supply both roles while the second proves nothing.',
     '// A sole row must carry both roles. Never let a second empty row pass.')
edit("evidence.mjs",'check(measurement && distinct);','check(measurement && (pair.length === 1 || distinct));')

d="driver.test.mjs"
for scenario in ["Egap","EbadStop","badStop"]:
    edit(d,scenario+':"query.count"',scenario+':"pair.marker"')
edit(d,'const faults={','''const faults={
 Ezero:"query.count",Eshort:"query.count",EmergedHigh:"cpu.margin",EmergedNoTime:"pair.time",
 EmergedSecret:"event.privacy",EmergedNoID:"pair.request",EmergedBadTotal:"query.continuation",
 EmergedMismatch:"query.count",closedGap:"pair.marker",''')
edit(d,'    case "EoneRow":','''    case "Ezero":events.length=0;break;
    case "Eshort":events.length=1;break;
    case "closedGap":if(op==="closed")events.pop();break;
    case "Emerged":case "merged":case "EmergedHigh":case "EmergedNoTime":
    case "EmergedSecret":case "EmergedNoID":case "EmergedBadTotal":case "EmergedMismatch":
     events[2].$metadata.message=events.pop().$metadata.message;
     if(scenario==="merged"){
      events[0].$metadata.message=events[1].$metadata.message;
      events.splice(1,1);
     }
     if(scenario==="EmergedHigh")events[2].$workers.cpuTimeMs=7;
     if(scenario==="EmergedNoTime")delete events[2].$workers.cpuTimeMs;
     if(scenario==="EmergedSecret")events[2].pin="private";
     if(scenario==="EmergedNoID")delete events[2].$metadata.requestId;
     break;
    case "EoneRow":''')
edit(d,'    case "Etotal":','''    case "EmergedBadTotal":body.result.events.total_count=4;break;
    case "EmergedMismatch":body.result.events.count=4;break;
    case "Emerged":body.result.events.total_count=3;break;
    case "Etotal":''')
edit(d,'"Elabels","labels","Ecross"','"Elabels","labels","Ecross","Emerged","merged"',2)
edit(d,'["ok","labels","badStop"]','["ok","labels","merged","badStop"]')
edit(d,'scenario==="reused"?2:1','["reused","closedGap"].includes(scenario)?2:1')
edit(d,' const client=operator(c,transport,',' const saved=[];\n const client=operator(c,transport,')
edit(d,'scenario==="clock"?0:ms});','scenario==="clock"?0:ms},row=>saved.push(row));')
edit(d,'  const accepted=await client.run();','''  const accepted=await client.run();
  assert.equal(saved.length,2*(step+1));
  assert.equal(saved.at(-1).telemetry,"passed");''')
edit(d,'  const detail=report(error);','''  const detail=report(error);
  if(scenario==="closedGap"){
   assert.deepEqual(saved,[
    {phase:"F",operation:"malformed",status:400,functional:true,telemetry:"pending"},
    {phase:"F",operation:"malformed",status:400,functional:true,telemetry:"passed"},
    {phase:"F",operation:"closed",status:403,functional:true,telemetry:"pending"}
   ]);
   assert.equal(queries,2);
   assert.equal(detail.events,3);
   assert.equal(detail.layer,"object");
  }
  if(["negative","EextraProbe"].includes(scenario))assert.deepEqual(saved,[]);''')
edit(d,'R16 content-based telemetry','R17 merged telemetry and partial functional progress')

edit(d,'if(faults[scenario]){','if(faults[scenario]&&scenario!=="closedGap"){')
edit(d,'if(scenario==="closedGap"){','if(scenario==="closedGap"){\n   assert.equal(detail.operation,"closed");')

edit(o,'import {progress}', 'import {decodeBody} from "./envelope.mjs";\nimport {progress}')
edit(o,'   const copy=new Response', '''   if(!denial){
    // Reject duplicate keys and numbers that would silently round to a valid code.
    const bytes=data.subarray(0,offset);
    decodeBody(bytes);
    JSON.parse(new TextDecoder().decode(bytes),(_,value,context)=>{
     if(typeof value==="number")check(Number.isSafeInteger(value)&&String(value)===context.source);
     return value;
    });
   }
   const copy=new Response''')
edit(d,'const faults={','''const faults={
 dupResult:"control.decode",roundResult:"control.decode",''')
edit(d,'  return Response.json({op,result:ops[op]',r'''  if(["dupResult","roundResult"].includes(scenario)){
   const bad=scenario==="dupResult"?'"result":503,"resu\\u006ct":400':'"result":400.0000000000000001';
   return new Response('{"op":"malformed",'+bad+',"step":1,"reads":0,"links":0,"bytes":400}',{headers});
  }
  return Response.json({op,result:ops[op]''')
edit(d,'if(faults[scenario]&&scenario!=="closedGap"){','if(faults[scenario]&&scenario.startsWith("E")){')
edit(d,'["negative","EextraProbe"]','["negative","EextraProbe","dupResult","roundResult"]')

# Preserve bounded totals in the failure envelope as well as the per-step journal.
edit(o,'   const record=progress(config.PHASE,emit);','''   let verified=0;
   const record=progress(config.PHASE,emit);''')
edit(o,'     record(row.op,false);','     verified++;\n     record(row.op,false);')
edit(o,'count,layer,primary,emergency)}','count,layer,primary,emergency,verified,reports.length)}')
edit("failure.mjs",'count,layer,primary,emergency){','count,layer,primary,emergency,verified,measured){')
edit("failure.mjs",' if(["worker","object"].includes(layer))', ''' if(Number.isInteger(verified)&&verified>=0&&verified<=26&&Number.isInteger(measured)&&
    measured>=0&&measured<=verified&&verified-measured<=1){
  detail.functionalVerified=verified;
  detail.telemetryVerified=measured;
 }
 if(["worker","object"].includes(layer))''')
edit(d,'   assert.equal(detail.operation,"closed");','''   assert.equal(detail.operation,"closed");
   assert.equal(detail.functionalVerified,2);
   assert.equal(detail.telemetryVerified,1);''')
edit(d,' if(scenario==="Elabels"){',''' if(scenario==="Emerged"){
  op="probe";
  let stage;
  const {collector}=await import("./r16-telemetry.mjs");
  const old=collector(c,transport,async ms=>{now+=ms},s=>{stage=s});
  await assert.rejects(old(op,now,now));
  assert.equal(stage,"query.count");
  assert.equal(queries,1);
  queries=0;
 }
 if(scenario==="Elabels"){''')
# The old validator rejects a three-row total before it reaches the count check.
edit(d,'case "Emerged":body.result.events.total_count=3;break;', 'case "Emerged":break;')
edit(d,'const faults={','''const faults={
 EtotalThree:"pair.marker",''')
edit(d,'    case "Ezero":','    case "EtotalThree":events.pop();break;\n    case "Ezero":')
edit(d,'    case "Etotal":','    case "EtotalThree":body.result.events.total_count=3;break;\n    case "Etotal":')
edit(d,'for(const scenario of [...Object.keys(faults)', '''const interruptions=[...Object.keys(ops),"stop"].map(op=>"interrupt-"+op);
for(const scenario of [...interruptions,...Object.keys(faults)''')
edit(d,'   const body={success:true,result:{','''   if(scenario==="interrupt-"+op)events.pop();
   const body={success:true,result:{''')
edit(d,'  const detail=report(error);','''  const detail=report(error);
  if(interruptions.includes(scenario)){
   const n=interruptions.indexOf(scenario)+1;
   assert.equal(detail.operation,scenario.slice(10));
   assert.equal(detail.reason,"pair.marker");
   assert.equal(detail.functionalVerified,n);
   assert.equal(detail.telemetryVerified,n-1);
   assert.equal(saved.length,2*n-1);
   assert.equal(queries,n);
   assert.equal(saved.at(-1).telemetry,"pending");
   assert.equal(saved.at(-1).operation,detail.operation);
   assert.equal(saved.at(-1).status,ops[detail.operation]??200);
  }''')
edit(d,' assert.equal(step,["ok"', ' assert.equal(step,interruptions.includes(scenario)?Math.min(25,interruptions.indexOf(scenario)+1):["ok"')
edit(d,'R17 merged telemetry','R17 all 26 F interruptions, merged telemetry')

edit(d,'for(const value of [c.TOKEN,c.STOP,c.DRIVER,c.ACCOUNT,"Informacja","private"])assert.ok(!JSON.stringify(detail).includes(value));','''const safe=JSON.stringify(detail);
  for(const value of [c.TOKEN,c.STOP,c.DRIVER,c.ACCOUNT,"Informacja"])assert.ok(!safe.includes(value));
  // "private" is also the fixed operation name for standalone PIN intake.
  const sanitized=scenario==="interrupt-private"?safe.replace('"operation":"private"', ''):safe;
  assert.ok(!sanitized.includes("private"));''')
