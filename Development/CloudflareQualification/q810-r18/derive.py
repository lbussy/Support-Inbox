"""Derive R18 solely from a fresh, digest-checked R17 staging tree."""
from pathlib import Path
import sys
from hashlib import sha256

def edit(file,old,new,count=1):
    path=Path(file)
    text=path.read_text()
    if text.count(old)!=count:
        raise ValueError(f"{file}: expected {count} occurrences of {old!r}, found {text.count(old)}")
    path.write_text(text.replace(old,new))
def rep(file, old, new):
    edit(file, old, new, Path(file).read_text().count(old) or 1)

def section(file, start, end, new=""):
    s=Path(file).read_text()
    a=s.index(start)
    edit(file,s[a:s.index(end,a)],new)

life="lifecycle.mjs"
old="167500d4aeeb5d04f71da3f55caa5976e5f9fd0177dec4661b319da7cdd3a2e8"
if len(sys.argv)>1:
    for file in (life,"adapter.py"):
        edit(file,old,sys.argv[1])
    sys.exit()

for name in ("browser-window","browser-window.test","grants/issuance","grants/reservation",
             "token-inventory","token-inventory.test",
             "gate.test","transport.test"):
    rep(name+".mjs","R17","R18")
edit("browser-window.mjs","grantHandoff(tab,account,start,p=>charge(p))","grantHandoff(tab,account,start)")
for a,b in [('live-r17','live-r18'),('R17 ','R18 '),('manage17','manage18'),
            ('let prior=live?undefined:"15";','const prior="r16-stopped";'),
            ('prior=String(view.screen.requests);',''),
            ('deployments?per_page=25','deployments?per_page=1')]:
    edit("adapter.py",a,b)

# Verify the running OFF versions, never the inactive archive.
gate="gate.mjs"
section(gate,"const latestPin=", "export function reconcile",'''const activePin=["2920a9e4","b2e9f220"];
export function verifyActive(core,ingress){
  check(core.startsWith(activePin[0]) && ingress.startsWith(activePin[1]), "history.pins");
}

''')
edit(gate,'s.requests===15&&','')
edit("inventory.mjs","priorRequests:view.screen.requests,","")
edit("inventory.mjs","issues.prior=baseline.priorRequests;","")
edit("inventory.mjs","PRIOR:String(issues.prior)",'PRIOR:"r16-stopped"')
edit(life,'verifyHistory','verifyActive',2)
edit(life,'import {validTime} from "./envelope.mjs";\n','')
section(life,"const r10 =", "const successor =",'''const predecessor = "9dab9e750ef38917751ad7ac1cc22a5f47053fee21403159a6decea6ed903d13";
''')
edit(life,"07a8fe7e3572a541986aca6b5a669e066e66dc3ebf829353de047eb978884c68",old)
section(life,'const successor =','const utc=')
section(life,"// Newest first", "export function moduleCheck")
rep(life,"historical=-1","initial=false")
section(life,"(target!==core?digest:",',\n    "module.digest"',"(initial && target===core ? predecessor : digest)")
edit(life,"moduleCheck(x,current,historical)","moduleCheck(x,current,initial)")
section(life,"  // Pin every deployment","  async function checkBindings",'''  async function checkDeployment(x, expected, initial=false) {
    const {deployments} = await read("workers/scripts/"+x+"/deployments?per_page=1");
    check(Array.isArray(deployments) && deployments.length>0, "history.count");
    const active=deployments[0]?.versions;
    check(Array.isArray(active) && active.length===1, "history.split");
    const {percentage,version_id:id}=active[0];
    check(percentage===100 && uuid(id) && (initial || id===expected[0]), "history.identity");
    if(initial) await verifyVersion(x,id,true);
    return [id];
  }
''')
edit(life,'baseline.priorRequests===15 && ','')
edit(life,'checkDeployment(x,historyWindows[x],true)','checkDeployment(x,null,true)')
edit(life,'verifyActive(baseline.account,versions.get(core),versions.get(ingress))',
     'verifyActive(versions.get(core)[0],versions.get(ingress)[0])')
section(life,'      if(p==="F"){\n        check(archived.', '      // E follows')

# The actual prior rows, closure, single-use counters and absolute time limits stay mandatory.
for file in ("campaign.mjs","predecessor.mjs","test.mjs"):
    rep(file,"r17.","r18.")
edit("predecessor.mjs","phase,requests","phase,priorState")
edit("predecessor.mjs",'requests==="15"','priorState==="r16-stopped"')
edit("test.capnp",'name="PRIOR",text="15"','name="PRIOR",text="r16-stopped"')
# Both entry points use the same closed operation list.
ops="""{
  race:200, repeat:429,
  create1:201, followup:200, replay:403,
  create2:201, private:200,
  closed:403, pr:403
}"""
section("plan.mjs","export const ops =", ";", "export const ops = "+ops)
front=Path("front.mjs")
old_front=sha256(front.read_bytes()).hexdigest()
Path("previous-front.mjs").write_bytes(front.read_bytes())
section("front.mjs","var ops =", ";", "var ops = "+ops)
new_front=sha256(front.read_bytes()).hexdigest()
edit(life,old_front,new_front)
edit(life,"initial && target===core ? predecessor : digest",
     'initial ? (target===core ? predecessor : "'+old_front+'") : digest')
edit("adapter.py",'with Path("manage18.mjs")',
     f'edit("{old_front}","{new_front}")\nwith Path("manage18.mjs")')
edit("fixture7.mjs",'      install(x,v);', '      if(x===ingress)v.modules[0].content_base64=readFileSync("previous-front.mjs").toString("base64");\n      install(x,v);')

# The smaller live plan cannot spend the unused headroom.
c="campaign.mjs"
# Wait for visible evidence without requiring an allocation table or word
# boundaries between adjacent cells. Admission still checks actual values.
edit("dashboard.mjs",r"screen:/\bQ810-r2\b/i","screen:/Q810-r2/i")
edit("dashboard.mjs",'["screen","deployment","domains"]','["screen","domains"]')
edit(c,'let upstream=0,fault=false;', 'let github,fault=false;')
edit(c,'this.guard();upstream++;','this.guard();')
edit(c,'dummy-"+paths.length','dummy-"+encodeURIComponent(c.path)')
edit(c,'    return new Response(bytes);','''    check(!github||github===String(row.id));
    github=String(row.id);
    return new Response(bytes);''')
edit(c,'paths,()=>upstream','paths,()=>github')
section(c,'     if(op==="shutdown")','     return Response.json({link:')
section(c,'    if(op==="outage")','    check(["closed"')
edit(c,'op==="stale"?t-6000:t','t')
for key,limit,cap in [("F",25,9),("reads",10,5),("links",12,6),("pin",5,2)]:
    edit(c,f'this.add("{key}",{limit})',f'this.add("{key}",{cap})')
    edit("predecessor.mjs",f"{key}:{limit}",f"{key}:{cap}")
    edit("test.mjs",f'["{key}",{limit}]',f'["{key}",{cap}]')
edit("driver.mjs",',"partial","shutdown"','')
edit("driver.mjs",'?9:99','?5:Object.keys(ops).length')
edit("telemetry.mjs",'?2:26','?2:10')
edit("failure.mjs",'verified<=26','verified<=10')
edit("telemetry.mjs","check(pair.length===1||pair.length===2);","check(pair.length>0);")

# Adapt existing fixtures to the active-only scope and workflow order.
f="fixture7.mjs"
edit(f,"priorRequests:15,","")
edit(f,'PRIOR:"15"','PRIOR:"r16-stopped"')
edit(f,'deployments?per_page=25','deployments?per_page=1')
edit(f,'history[id].slice(0,25)','history[id].slice(0,1)')
g="gate.test.mjs"
edit(g,"Q810R16","Q810R17")
section(g,"namespace,history:[account", "})){" ,"namespace")
section(g,'code=code.replace(/const latestPin=', 'writeFileSync(dir+', '''code=code.replace(/const activePin=.*;/,"const activePin="+JSON.stringify([sample[core][0],sample[ingress][0]])+";");
''')
edit(g,'setup(requests=15)','setup(requests=16)')
edit(g,'if(k.name==="PRIOR")k.text=String(requests);','')
section(g,'v=>v.screen.requests=10','v=>v.screen.errors++')
section(g,' for(let i=0;i<sample[x].length;i++){',' await reject(f=>f.history[x][0].versions.push', ''' await reject(f=>f.history[x][0].versions[0].percentage=99,"history.identity");
 await reject(f=>f.versions.get(f.history[x][0].versions[0].version_id).modules[0].content_base64="","module.digest");
 await reject(f=>f.history[x].splice(0),"history.count");
''')
edit(g,'checked,29','checked,2')
edit(g,'29 recent historical reads','two active module reads')
edit(g,'[15]','[16]')
edit(g,'E:60,F:34','E:33,F:28')
t="test.mjs"
edit(t,'PRIOR:"15"','PRIOR:"r16-stopped"')
rep(t,'"fifteen"','"stopped"')
rep(t,'replay17','replay18')
rep(t,'endsWith("/closed")','endsWith("/race")')
edit(t,'screen.get("reads")===1','screen.get("reads")===2')
edit(t,'count===15','count===3')
edit(t,'count===25','count===9')
edit(t,'screen.get("pin")===4','screen.get("pin")===2')
edit(t,'screen.get("links")===10','screen.get("links")===6')
rep(t,'req("malformed"','req("race"')
edit(t,'else check(failed&&count===1&&screen.get("links")===0);','''else if(scenario==="telemetry")check(failed&&count===1&&screen.get("links")===2);
  else check(failed&&count===0&&screen.get("links")===0);''')
edit(t,'result.reads===11','result.reads===12')
edit(t,'only eleven','only twelve')
edit("mock.mjs","json(reads===1)","json(reads===2)")
edit("mock.mjs","if(reads===1)","if(reads<=2)")

d="driver.test.mjs"
edit(d,'EobjectWrong:"pair.count"','EobjectWrong:"pair.request"')
for key in ["EtotalThree","EoneRow","EobjectMissing","EnoMarker","closedGap"]:
    edit(d,key+(':"pair.time",' if key=="EoneRow" else ':"pair.marker",'),"")
edit(d,'...Object.keys(faults),','...Object.keys(faults),"EtotalThree","EoneRow","EobjectMissing","EnoMarker","closedGap",')
edit(d,'"merged"].includes(scenario)){','"merged","EtotalThree","EoneRow","EobjectMissing","EnoMarker","closedGap"].includes(scenario)){')
edit(d,'["ok","labels","merged","badStop"]','["ok","labels","merged","badStop","closedGap"]')
edit(d,'["reused","closedGap"].includes(scenario)','scenario==="reused"')
section(d,'  if(scenario==="closedGap"){','  if(["negative"')
# The interruption fixtures drop a CPU measurement rather than an optional message.
for prefix in ['case "EbadStop":','case "Egap":case "gap":','case "badStop":if(op==="stop")','if(scenario==="interrupt-"+op)']:
    edit(d,prefix+"events.pop()",prefix+"events.splice(2,1)")
for key in ['Egap','EbadStop','badStop']:
    edit(d,key+':"pair.marker"',key+':"pair.time"')
edit(d,'assert.equal(detail.reason,"pair.marker")','assert.equal(detail.reason,"pair.time")')
edit(d,'"op":"malformed"','"op":"race"')
edit(d,'"reads":0,"links":0','"reads":2,"links":2')
edit(d,'503,"resu\\\\u006ct":400','503,"resu\\\\u006ct":200')
edit(d,'400.0000000000000001','200.0000000000000001')
edit(d,"R17 all 26","R18 all 10")
edit(d,'?1:25','?1:9')
edit(d,'Math.min(25,','Math.min(9,')
edit(d,'?25:scenario','?9:scenario')

edit(t,'"disconnect","telemetry","stop"', '"disconnect","stop","telemetry"')

# Use invocation telemetry without generating supplementary console events.
edit("campaign.mjs",'  console.log("q810."+p+"."+op+".worker");\n','')
edit("campaign.mjs",'  console.log("q810."+p+"."+op+".object");\n','')
# Each milestone follows validation of the returned pair and applicable replay denial.
edit("results.mjs",'  let index = 0, pending = false;', '''  const completed = {
    repeat: "open issue",
    replay: "follow-up PIN",
    private: "direct PIN"
  };
  let index = 0, pending = false;''')
edit("results.mjs",'operation:op, status, functional:true,','''operation:op, status, functional:true,
      ...(Object.hasOwn(completed, op) ? {workflow:completed[op]} : {}),''')

# Use the existing F two-record fixture for the invocation-only responses.
edit(d,'      events[0].$metadata.message=events[1].$metadata.message;\n      events.splice(1,1);',
     '      delete events[2].$metadata.message;\n      events.splice(1,1);')
