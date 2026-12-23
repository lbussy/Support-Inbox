"""Derive R15 solely from a fresh, digest-checked R14 staging tree."""
from pathlib import Path
import sys

def edit(file,old,new,count=1):
    path=Path(file)
    text=path.read_text()
    if text.count(old)!=count:
        raise ValueError(f"{file}: expected {count} occurrences of {old!r}, found {text.count(old)}")
    path.write_text(text.replace(old,new))

life="lifecycle.mjs"
digest14="1c6472293054f45f8fd2b45d0ff7ec36f1708351a76a1a5dcea540f5287c45b0"
if len(sys.argv)>1:
    edit(life,'const successor = "'+digest14,'const r14 = "'+digest14+'";\nconst successor = "'+sys.argv[1])
    edit("adapter.py",digest14,sys.argv[1])
    sys.exit()

for name in ("browser-window","browser-window.test","grants/issuance","grants/reservation",
             "grant-handoff","grant-handoff.test","token-inventory","token-inventory.test",
             "gate.test","transport.test"):
    f=name+".mjs"
    n=Path(f).read_text().count("R14")
    if not n: raise ValueError(f)
    edit(f,"R14","R15",n)
for old,new in [('live-r14','live-r15'),('R14 ','R15 '),('manage14','manage15'),
                ('prior=live?undefined:"6"','prior=live?undefined:"8"'),("1797804000000","1797811200000")]:
    edit("adapter.py",old,new)

edit("gate.mjs","a056fad29f11bd2b28d10ea317911103040e868eaea7539c0c024538f92ea855",
     "040b7c75da838d9ab9729d3384729d7c38a9e1552026d1c7b296204247b03173")
edit("gate.mjs","s.requests===6","s.requests===8")
edit("gate.mjs","start>1797803204000","start>1797808403000")
edit(life,"baseline.priorRequests===6","baseline.priorRequests===8")
edit(life,'[core]:[["21:57','[core]:[["23:24:52","23:24:55"],["23:23:11","23:23:14"],["21:57')
edit(life,'[ingress]:[["21:57','[ingress]:[["23:24:47","23:24:50"],["23:23:16","23:23:19"],["21:57')
edit(life,"historical<2?r13:historical<4?r12:historical<6?r10",
     "historical<2?r14:historical<4?r13:historical<6?r12:historical<8?r10")

# Reuse the core POST guard as the post-logging check, and the ingress
# enable guard as the last disabled inspection. Keep F checks independent.
edit(life,'''        await inspect(core,false,true);
      }
      for (const x of pair)''','''        // deploy(core) checks identity, logging, route and isolation before POST.
      }
      for (const x of pair)''')
edit(life,'''        await deploy(x,p);
        await inspect(x,false,x === core);''','''        await deploy(x,p);
        // In E the post-stage controls are checked together after clearance,
        // immediately before exposure. Deployment, binding and code already checked.
        if(p==="F") await inspect(x,false,x === core);''')
edit(life,'''        await inspect(x,false,x === core);
      }
      await mutate(ingress,"PATCH",{subdomain:route(true)});''','''        if(p==="F" || x===core) await inspect(x,false,x === core);
      }
      await mutate(ingress,"PATCH",{subdomain:route(true)},p==="E"?false:undefined);''')

f="fixture7.mjs"
for old,new in [('priorRequests:6','priorRequests:8'),('PRIOR:"6"','PRIOR:"8"'),
 ('"21:57:58"','"21:57:58","23:23:12","23:24:53"'),
 ('"21:57:57"','"21:57:57","23:23:17","23:24:48"'),
 (':"r13.mjs"',':i<11?"r13.mjs":"r14.mjs"')]:
    edit(f,old,new)
edit(f,'"E","OFF"]','"E","OFF","E","OFF"]',2)
g="gate.test.mjs"
for old,new in [('Q810R13','Q810R14'),('T22:00:00Z','T23:40:00Z'),('requests=6','requests=8'),
                ('requests=4','requests=6,v=>v.screen.requests=9,v=>v.screen.requests=4'),
                ("requests='6'","requests='8'"),('b.text="4"','b.text="6"'),('[6]','[8]')]:
    edit(g,old,new)

p="predecessor.mjs"
edit("campaign.mjs","r14.","r15.",3)
edit(p,"r14.","r15.",3)
edit(p,'start>1797803204000&&requests==="6"','start>1797808403000&&requests==="8"')
edit(p,"ORDER BY k LIMIT 10","ORDER BY k LIMIT 13")
edit(p,'["r7.E",1]', '\n  ["r14.E",1],["r14.Estop",1],["r14.start",1797808403000],["r7.E",1]')
for cap in ["test.capnp","seed.capnp"]:
    edit(cap,'(name="r13.mjs",esModule=embed "r13.mjs")',
         '(name="r14.mjs",esModule=embed "r14.mjs"),(name="r13.mjs",esModule=embed "r13.mjs")')
edit("test.capnp",'name="PRIOR",text="6"','name="PRIOR",text="8"')
edit("seed.mjs",'import {Screen as R13}', 'import {Screen as R14} from "./r14.mjs";\nimport {Screen as R13}')
edit("seed.mjs"," return last;",''' const recent=new R14(ctx,{...env,PHASE:"E",START:"1797808403000",PRIOR:"6"});
 recent.sql.exec("INSERT INTO screen VALUES('r14.start',1797808403000)");
 recent.add("E",1);
 recent.halt("E");
 return recent;''')
t="test.mjs"
edit(t,'PRIOR:"6"','PRIOR:"8"')
edit(t,'e.PRIOR="4"','e.PRIOR="6"')
edit(t,'r14.','r15.',2)
edit(t,'r13.','r14.',8)
edit(t,'1797803204000','1797808403000',2)
edit(t,'"six"','"eight"',2)

# Preserve the complete evidence validator following the envelope checks.
v="telemetry.mjs"
edit(v,'import {isIP}', 'import {validateNotices} from "./notices.mjs";\nimport {isIP}')
s=Path(v).read_text()
edit(v,s[s.index('    mark("query.noticeShape");'):s.index('    continue;',s.index('    mark("query.noticeShape");'))],
     '    validateNotices(list,mark,text=>checkMetadata(text,[TOKEN,c.DRIVER,c.STOP]));\n')
edit("failure.mjs","query.noticeShape query.noticeContent query.noticePrivacy", '"+noticeStages.join(" ")+"')
s=Path("failure.mjs").read_text()
Path("failure.mjs").write_text('import {noticeStages} from "./notices.mjs";\n'+s)

d="driver.test.mjs"
edit(d,'import {collector as r13}', 'import {collector as r14} from "./r14-telemetry.mjs";\nimport {collector as r13}')
edit(d,'Emessages:"query.noticeShape",Ewarn:"query.noticeShape"', '''Emessages:"query.noticeRecord",Ewarn:"query.noticeType",
 Efields:"query.noticeFields",Ecode:"query.noticeCode",Esize:"query.noticeSize",
 Ecount:"query.noticeCount",EemptyMessage:"query.noticeMessage",EstructuredCut:"query.sampling",
 EwithErrors:"query.errorsPresent",EwithSecret:"query.noticePrivacy"''')
edit(d,'EpartialNotice:"query.noticeContent"','EpartialNotice:"query.noticeWarning"')
edit(d,'"Enotice","ok"', '"Enotice","Eplain","ok"',2)
edit(d,'    case "Enotice":','''    case "Eplain":case "ok":case "Efields":case "Ecode":case "Esize":case "Ecount":
    case "EemptyMessage":case "EstructuredCut":case "EwithErrors":case "EwithSecret":{
     const notice={message:"Informacja o zapytaniu"};
     body.messages=[notice];
     if(scenario==="Efields")notice.extra="private";
     if(scenario==="Ecode")notice.code=null;
     if(scenario==="Esize")notice.message="a".repeat(257);
     if(scenario==="Ecount")body.messages=Array(9).fill(notice);
     if(scenario==="EemptyMessage")notice.message=" ";
     if(scenario==="EstructuredCut")body.result.run.partial=true;
     if(scenario==="EwithErrors")body.errors=[{message:"private"}];
     if(scenario==="EwithSecret")notice.message=c.TOKEN;
     break;
    }
    case "Enotice":''')
edit(d,' if(scenario==="Enotice"){',''' if(scenario==="Eplain"){
  op="probe";
  let stage;
  const old=r14(c,transport,async ms=>{now+=ms},s=>{stage=s});
  await assert.rejects(old(op,now,now));
  assert.equal(stage,"query.noticeShape");
  assert.equal(queries,1);
  queries=0;
 }
 if(scenario==="Enotice"){''')
edit(d,'  for(const value of [c.TOKEN,c.STOP,c.DRIVER,c.ACCOUNT])',
       '  for(const value of [c.TOKEN,c.STOP,c.DRIVER,c.ACCOUNT,"Informacja","private"])')

# Full proof before first mutation, and drift at each combined inspection.
edit(g,'for(const requests of [8])','''for(const fault of ["logging","core","ingress","caller","binding","deployment"]){
 const {io,stats,f}=setup();
 let enabled=0,checked=0;
 const write=io.write, read=io.read;
 io.read=async path=>{
  const result=await read(path);
  if(!f.writes.length&&path.includes("include=modules"))checked++;
  return result;
 };
 io.write=async(path,method,spec)=>{
  if(!f.writes.length)assert.equal(checked,25);
  if(spec.subdomain?.enabled)enabled++;
  const r=await write(path,method,spec);
  if(fault==="logging"&&spec.observability?.enabled)
    f.workers.find(w=>w.name===core).observability.logs.invocation_logs=false;
  return r;
 };
 io.ready=p=>{
  assert.equal(p,"E");
  const target=fault==="core"?core:ingress;
  const worker=f.workers.find(w=>w.name===target);
  if(fault==="core"||fault==="ingress")worker.subdomain.previews_enabled=true;
  if(fault==="caller")worker.references.workers=[{name:production}];
  const current=f.history[target][0].versions[0];
  if(fault==="deployment")current.percentage=99;
  if(fault==="binding")f.versions.get(current.version_id).bindings.find(b=>b.name==="CORE").service=production;
  return true;
 };
 const r=await qualify(io);
 assert.equal(r.failure?.code,({logging:"logging.private",core:"route",ingress:"route",caller:"caller.count",
   binding:"binding.service",deployment:"history.identity"})[fault],fault);
 assert.equal(enabled,0);
 assert.deepEqual(stats.drivers,[]);
 assert.ok(stats.closed);
}
console.log("PASS all 25 historical reads before writes and six pre-exposure drift cases");
for(const requests of [8])''')

# Require old charges as well as the most recent stop. Keep replay protection
# on the current prefix and compare the immutable rows across the entire driver.
edit(t,'   lost:', '''   lost13:"DELETE FROM screen WHERE k='r13.Estop'",
   duplicate14:"UPDATE screen SET n=2 WHERE k='r14.E'",
   malformed14:"UPDATE screen SET n=1.1 WHERE k='r14.E'",
   replay15:"INSERT INTO screen VALUES('r15.start',"+e.START+"),('r15.E',1),('r15.Estop',1)",
   lost:''')
edit(t,'["eight","lost"', '["eight","lost13","duplicate14","malformed14","replay15","lost"')
edit(t,'  const saved=prior();','''  const saved=prior();
  check(JSON.parse(saved).length===12);
  check(sql.exec("SELECT n FROM screen WHERE k='r13.start'").one().n===1797803204000);''')

# A notice is never a substitute for success, exact pairing, privacy or CPU.
edit(d,' Efields:"query.noticeFields"', ''' EnCpu:"cpu.margin",EnTime:"pair.time",EnVersion:"event.version",EnPair:"pair.request",
 EnSample:"query.sampling",EnContinuation:"query.continuation",EnPrivate:"event.privacy",
 EnStatus:"query.status",EnCount:"query.count",EnDuplicate:"query.duplicate",
 Efields:"query.noticeFields"''')
edit(d,'    case "Eplain":case "ok":',r'''    case "EnCpu":case "EnTime":case "EnVersion":case "EnPair":case "EnSample":
    case "EnContinuation":case "EnPrivate":case "EnStatus":case "EnCount":case "EnDuplicate":
     body.messages=[{message:"Informacja o zapytaniu"}];
     if(scenario==="EnCpu")w.cpuTimeMs=7;
     if(scenario==="EnTime")delete w.cpuTimeMs;
     if(scenario==="EnVersion")w.scriptVersion.id="old";
     if(scenario==="EnPair")events[1].$metadata.requestId="other";
     if(scenario==="EnSample")body.result.events.sampleInterval=2;
     if(scenario==="EnContinuation")body.result.events.has_more=true;
     if(scenario==="EnPrivate")events[2].pin="private";
     if(scenario==="EnStatus")body.result.run.status="STARTED";
     if(scenario==="EnCount")events.pop();
     if(scenario==="EnDuplicate")return new Response(JSON.stringify(body).replace('"message":"Informacja',
       '"mess\\u0061ge":"duplicate","message":"Informacja'),{headers:{"Content-Type":"application/json"}});
     break;
    case "Eplain":case "ok":''')
edit(d,'  assert.equal((await client.run()).reports.length,','''  const accepted=await client.run();
  assert.ok(!JSON.stringify(accepted).includes("Informacja"));
  assert.equal(accepted.reports.length,''')

# Source precision belongs to the specific notice record, never unrelated code fields.
edit(v,'  const response=JSON.parse(text);','''  const codeTokens=new WeakMap();
  const response=JSON.parse(text,function(key,value,context){
   if(key==="code"&&typeof value==="number")codeTokens.set(this,context?.source);
   return value;
  });''')
edit(v,'["code","cpuTimeMs"','["cpuTimeMs"')
edit(v,'validateNotices(list,mark,text=>checkMetadata(text,[TOKEN,c.DRIVER,c.STOP]));',
       'validateNotices(list,mark,text=>checkMetadata(text,[TOKEN,c.DRIVER,c.STOP]),codeTokens);')
edit(d,'Erounded:"query.number"','Erounded:"query.noticeCode"')
edit(d,' Efields:"query.noticeFields"', ''' EnNegative:"query.noticeCode",EnUnsafe:"query.noticeCode",EnWrong:"query.noticeMessage",
 EnControl:"query.noticeMessage",EnSecret:"query.noticePrivacy",EnWarning:"query.noticeWarning",
 Efields:"query.noticeFields"''')
edit(d,'    case "Eplain":case "ok":','''    case "EnNegative":case "EnUnsafe":case "EnWrong":case "EnControl":case "EnSecret":case "EnWarning":
    case "Eplain":case "ok":''')
edit(d,'     body.messages=[notice];',r'''     body.messages=[notice];
     if(scenario==="ok")body.messages.push({code:0,type:"info",message:"Métricas disponíveis"});
     if(scenario==="EnNegative")notice.code=-1;
     if(scenario==="EnUnsafe")notice.code=Number.MAX_SAFE_INTEGER+1;
     if(scenario==="EnWrong")notice.message={};
     if(scenario==="EnControl")notice.message="\u200b";
     if(scenario==="EnSecret")notice.message="PIN: private";
     if(scenario==="EnWarning")notice.message="Part\u200bial data";''')

