"""Generate a fresh private supervisor from reviewed source, never prior state."""
from hashlib import sha256
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_bytes()
if sha256(source).hexdigest() != "0c679d576024ef0adfe4ffe889a66a0a3cddeaa925092ee9661b31b0ea7498bc":
    raise ValueError("adapter.source")
manifest = sha256(Path("SHA256SUMS").read_bytes()).hexdigest()
if manifest != sys.argv[2]:
    raise ValueError("adapter.manifest")
s = source.decode()
def edit(old, new):
    global s
    if s.count(old) != 1:
        raise ValueError("adapter.drift")
    s = s.replace(old, new)

edit('live-r11','live-r12')
edit('["R11 "+label]', '["R12 "+label]')
edit('const start=Date.parse("2026-12-20T20:45:16Z"),expiry="2026-12-21T00:44:00Z";',
     'const start=live?Number(readFileSync("start","utf8")):1797800400000;')
edit('063db8fcc02f91a53e01f62e1ea76b7ae537b56cd8b595050f56b5ab80d0749a',manifest)
edit('pins.baseline={...receipt.pins,priorRequests:4,priorEOnly:true,noAlternateIngress:true,priorClosure:true};',
     'verifyGroups(account,pins.scripts,pins.observability);\n pins.reserveDays=view.reserveDays;')
edit('baseline:pins.baseline,','')
edit('import {qualify,freezeInventory}', 'import {verifyGroups} from "./gate.mjs";\nimport {qualify,freezeInventory}')
edit('stage="credential";','stage="scope";')
edit('const receipt=freezeInventory(account,start,view);','''let receipt;
 try{receipt=freezeInventory(account,start,view)}
 catch(e){if(["inventory.scope","inventory.view","inventory.fixtures","inventory.production","recovery.evidence"].includes(e.message))stage=e.message;throw e}
 stage="grant.scope";''')
edit('if(!response.ok||!result.success||result.errors?.length){',
     'if(!response.ok||result.success!==true||(result.errors!=null&&(!Array.isArray(result.errors)||result.errors.length))){')
edit('ok(Date.now()<start+3600000,"clock");','ok(Date.now()>=start&&Date.now()<start+3600000,"clock");')

edit('import {readInventory}', 'import {readInventory,decodeBody}')
edit('const result=JSON.parse(Buffer.concat(bytes));','const result=decodeBody(Buffer.concat(bytes));')
edit(' const pins=JSON.parse(secret("frozen scope"));',''' const view=JSON.parse(secret("frozen scope"));
 const {scripts,observability}=JSON.parse(file("groups.json"));
 const pins={account:view.account,scripts,observability,view};''')
edit(' const view=pins.view;', '')
edit('appendFileSync("baseline.json",JSON.stringify(pins)', 'appendFileSync("baseline.json",JSON.stringify({production:receipt.production,start})')
with Path("manage12.mjs").open("x") as f:
    f.write(s)
