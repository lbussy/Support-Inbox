"""Build R13 only in a private staging directory over verified R12 sources."""
from pathlib import Path
import sys

def edit(file, old, new, count=1):
    path = Path(file)
    text = path.read_text()
    if text.count(old) != count:
        raise ValueError((file, old))
    path.write_text(text.replace(old, new))

if len(sys.argv) == 2:
    digest = sys.argv[1]
    edit("lifecycle.mjs", "const successor =", 'const successor = "' + digest + '";\nconst r12 =')
    edit("adapter.py", "with Path(\"manage12.mjs\")", '''
edit("2203055bbb411c33e69e9f5ffdfce2d342bbfced07b06ff9387a626c6b79c937","''' + digest + '''")
edit("let phase=", 'let prior=live?undefined:"4";\\nlet phase=')
edit("pins.reserveDays=view.reserveDays;", "pins.reserveDays=view.reserveDays;prior=String(view.screen.requests);")
edit('{OPEN:"477"', '{PRIOR:prior,OPEN:"477"')
edit('drive:(p,VERSION)=>{guard();', 'drive:async(p,VERSION)=>{guard();await settle(guard,delay);guard();')
edit('import {operator}', 'import {settle} from "./settle.mjs";\\nimport {operator}')
with Path("manage13.mjs")''')
    sys.exit()

for f in ["grants/issuance.mjs","grants/reservation.mjs","grant-handoff.mjs",
          "grant-handoff.test.mjs","token-inventory.mjs","token-inventory.test.mjs","gate.test.mjs"]:
    path=Path(f)
    path.write_text(path.read_text().replace("R12","R13"))
edit("adapter.py","live-r12","live-r13")
edit("adapter.py","R12 ","R13 ")
edit("adapter.py","1797800400000","1797804000000")
edit("campaign.mjs",'"r11."','"r13."',3)
edit("campaign.mjs","this.env.START),op,p)","this.env.START),op,p,this.env.PRIOR)")
edit("plan.mjs","OPEN CLOSED PR","OPEN CLOSED PR PRIOR")
edit("lifecycle.mjs",'[core]:[["18:53:35"','[core]:[["21:38:48","21:38:51"],["21:38:09","21:38:12"],["18:53:35"')
edit("lifecycle.mjs",'[ingress]:[["18:53:33"','[ingress]:[["21:38:47","21:38:50"],["21:38:10","21:38:13"],["18:53:33"')
edit("lifecycle.mjs","historical<2?r10:digest","historical<2?r12:historical<4?r10:digest")
edit("lifecycle.mjs",'"PR","SEAL"','"PR","PRIOR","SEAL"')
edit("lifecycle.mjs","baseline.priorRequests === 4","[4,6].includes(baseline.priorRequests)")
edit("inventory.mjs","PR:issues.PR","PR:issues.PR,PRIOR:String(issues.prior)")
edit("inventory.mjs","({host,issues}=structuredClone(view));","({host,issues}=structuredClone(view));issues.prior=baseline.priorRequests;")
edit("fixture7.mjs",'OPEN:"1"', 'PRIOR:"4",OPEN:"1"')
edit("fixture7.mjs",'"18:53:36"]','"18:53:36","21:38:10","21:38:49"]')
edit("fixture7.mjs",'"18:53:34"]','"18:53:34","21:38:11","21:38:48"]')
edit("fixture7.mjs",'"E","OFF"]:["OFF"','"E","OFF","E","OFF"]:["OFF"')
edit("fixture7.mjs",'"E","OFF"]).entries()', '"E","OFF","E","OFF"]).entries()')
edit("fixture7.mjs",'i<5?"previous.mjs":"r10.mjs"', 'i<5?"previous.mjs":i<7?"r10.mjs":"r12.mjs"')
edit("gate.test.mjs","21:00:00Z","22:00:00Z")
edit("gate.test.mjs","Q810R11-","Q810R12-")
edit("test.capnp",'(name="OPEN",text="101")','(name="PRIOR",text="4"),(name="OPEN",text="101")')
edit("test.mjs","const cfg={",'const cfg={PRIOR:"4",')
edit("test.mjs","const invalid={", """const completePrior="INSERT INTO screen VALUES('r11.E',1),('r11.Estop',1),('r11.start',1797802150000)";
  if(["six","lost","otherStart","notStopped","excess"].includes(scenario)){
   e.PRIOR="6";screen=new Screen(this.ctx,core());
   if(scenario!=="lost")sql.exec(completePrior);
  }
  const invalid={
   lost:null,
   mismatch:completePrior,
   notStopped:"DELETE FROM screen WHERE k='r11.Estop'",
   excess:"INSERT INTO screen VALUES('r11.F',1)",
   otherStart:"UPDATE screen SET n=n+1 WHERE k='r11.start'",
   startOnly:"INSERT INTO screen VALUES('r11.start',1797802150000)",
   attempted:"INSERT INTO screen VALUES('r13.start',1797802150000)",""")
edit("test.mjs",'for(const name of ["nullKey"', 'for(const name of ["six","lost","mismatch","notStopped","excess","otherStart","startOnly","attempted","nullKey"')
edit("test.mjs","  e.PHASE=\"F\";", """  if(scenario==="six"){
   check(sql.exec("SELECT n FROM screen WHERE k='r11.start'").one().n===1797802150000);
   check(sql.exec("SELECT n FROM screen WHERE k='r11.Estop'").one().n===1);
   return true;
  }
  e.PHASE="F";""")
edit("test.mjs","k NOT GLOB 'r11.*'","k NOT GLOB 'r13.*'")

edit("gate.test.mjs","function setup(){","function setup(requests=4){")
edit("gate.test.mjs","covering:true,requests:4","covering:true,requests")
edit("gate.test.mjs",'if(k.name==="START")','if(k.name==="PRIOR")k.text=String(requests);if(k.name==="START")')
edit("gate.test.mjs","v=>v.screen.requests=0","v=>v.screen.requests=0,v=>v.screen.requests=5,v=>v.screen.requests=7,v=>v.screen.requests='6'")
edit("gate.test.mjs","const {io,stats}=setup();",'''await reject((f,io)=>{
 const payload=io.payload;
 io.payload=(...args)=>{
  const spec=payload(...args);
  for(const b of spec.bindings)if(b.name==="PRIOR")b.text="6";
  return spec;
 };
},"inventory.payload");
for(const requests of [4,6]){
const {io,stats}=setup(requests);''')
edit("gate.test.mjs",'console.log("PASS R13 single','}\nconsole.log("PASS R13 single')
edit("gate.test.mjs","assert.ok(counts.E<=60&&counts.F<=40&&counts.X<=50);","assert.deepEqual(counts,{E:58,F:28,X:16});assert.deepEqual(result.closure.failures,[]);")

