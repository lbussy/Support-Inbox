import {core, ingress, production, requireSafe as check} from "./isolation.mjs";
import {qualify as run} from "./supervisor.mjs";

const receipts=new WeakMap();
const expected=[core,ingress,production];
const accountId=/^[a-f0-9]{32}$/;
const exact=(a,b)=>Array.isArray(a)&&a.length===b.length&&b.every(v=>a.includes(v));
const version=v=>typeof v==="string"&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}(?:-[a-f0-9]{4}){2}-[a-f0-9]{12})?$/.test(v);

// Inputs are private observations, never inferred from the management response.
// A missing total is different from a positive assertion that only two exist.
export function reconcile(account, start, view){
 check(typeof account==="string"&&accountId.test(account)&&Number.isSafeInteger(start)&&
   /^[1-9]\d{12}$/.test(String(start))&&view?.account===account&&view.start===start,"inventory.scope");
 check(view.unfiltered===true&&view.settled===true&&view.singlePage===true&&
   view.reservesVerified===true,"inventory.view");
 const {rows,total,search,details,issues}=view;
 const numbers=["OPEN","CLOSED","PR"].map(k=>issues?.[k]);
 check(numbers.every(n=>typeof n==="string"&&/^[1-9]\d{0,9}$/.test(n))&&new Set(numbers).size===3&&
  view.host===ingress+".wsprrypi.workers.dev","inventory.fixtures");
 check(total===null||total===3,"inventory.total");
 if(exact(rows,[core,production])){
  check(search?.account===account&&search.start===start&&search.query===ingress&&
    search.complete===true&&(search.total===null||search.total===search.rows?.length)&&(exact(search.rows,[ingress])||exact(search.rows,[ingress,core])),
    "inventory.search");
 }else check(exact(rows,expected)&&search===null,"inventory.rows");
 check(Array.isArray(details)&&exact(details.map(d=>d?.name),expected),"inventory.details");
 const pins={};
 for(const d of details){
  check(d.account===account&&d.start===start&&d.active100===true&&version(d.active),"inventory.detail");
  if(d.name===production){
   check(Array.isArray(d.routes)&&d.routes.length===3&&Array.from(d.routes).every(
    item=>typeof item==="string"&&item.trim().length>0)&&new Set(d.routes).size===3,"inventory.production");
   continue;
  }
  const h=d.history;
  check(d.off===true&&d.isolated===true&&d.secretsAbsent===true&&d.loggingOff===true,
    "inventory.disabled");
  check(Array.isArray(h)&&h.length===(d.name===core?5:4)&&Array.from(h).every(version)&&
    new Set(h.map(v=>v.slice(0,8))).size===h.length&&h[0].slice(0,8)===d.active.slice(0,8)&&
    (h[0].startsWith(d.active)||d.active.startsWith(h[0])),"inventory.history");
  const history=[...h];
  if(d.active.length>history[0].length)history[0]=d.active;
  pins[d.name]=Object.freeze(history);
 }
 return Object.freeze(pins);
}

// Keep the receipt local to one operator process. Reserve it before issuance.
export function freezeInventory(account,start,view){
 const pins=reconcile(account,start,view);
 const prod=view.details.find(d=>d.name===production);
 const receipt=Object.freeze({pins,production:Object.freeze([prod.active,...prod.routes])});
 receipts.set(receipt,JSON.stringify(view));
 return receipt;
}

// Capture both payloads together after the phase-specific key rotation.
// Return independent copies. The live adapter never supplies a second version.
function prepare(io,phase,start,host,issues,previous){
 const specs=new Map(),keys=new Map();
 for(const name of [core,ingress]){
  const spec=structuredClone(io.payload(name,phase,false));
  const vars=name===core?{OPEN:issues.OPEN,CLOSED:issues.CLOSED,PR:issues.PR}:{HOST:host};
  const plain={...vars,PHASE:phase,START:String(start)};
  const secrets=name===core?["ADMIN","READER","KEY","SEAL"]:["DRIVER","STOP"];
  const bindings=spec.bindings;
  check(exact(bindings.map(b=>b.name),[...Object.keys(plain),...secrets,name===core?"SCREEN":"CORE"]),
    "inventory.payload");
  for(const b of bindings){
   if(Object.hasOwn(plain,b.name))check(b.type==="plain_text"&&b.text===plain[b.name],"inventory.payload");
   if(secrets.includes(b.name)){
    check(b.type==="secret_text"&&typeof b.text==="string"&&/^[a-f0-9]{64}$/.test(b.text),"inventory.payload");
    if(previous)check(b.name==="DRIVER"?b.text!==previous.get(b.name):b.text===previous.get(b.name),"inventory.payload");
    keys.set(b.name,b.text);
   }
  }
  specs.set(name,spec);
 }
 check(new Set(keys.values()).size===6,"inventory.payload");
 return {specs,keys};
}

// Revalidate the private C evidence before handing off to the pinned R7 lifecycle.
// Only the existing list operation is allowed. Never retry an inconsistent result.
function consume(io){
 const frozen=receipts.get(io.receipt);
 receipts.delete(io.receipt);
 check(frozen!==undefined&&JSON.stringify(io.view)===frozen,"inventory.freeze");
 const pins=reconcile(io.account,io.start,io.view);
 for(const name of [core,ingress]){
  const history=io.baseline?.[name];
  check(Array.isArray(history)&&history.length===pins[name].length&&
    pins[name].every((v,i)=>v===history[i]),"inventory.freeze");
 }
 return pins;
}

export async function qualify(io){
 // Execute the handoff inside the supervisor so even a stale receipt triggers
 // the independent closure reserve. Never call a management adapter on drift.
 const baseline={...io.baseline};
 const {start,view}=io;
 let host,issues;
 let listed=false,prepared,phase;
 return run({...io,baseline,
 async authorized(p){
  if(p==="E"){
   const pins=consume({...io,start,view,baseline});
   Object.assign(baseline,pins);
   ({host,issues}=structuredClone(view));
  }
  if(await io.authorized(p)!==true)return false;
  prepared=prepare(io,p,start,host,issues,prepared?.keys);
  phase=p;
  return true;
 },
 payload(name,p,first){
  check(first===false,"inventory.payload");
  if(p==="OFF")return io.payload(name,p,false);
  check(p===phase,"inventory.payload");
  return structuredClone(prepared.specs.get(name));
 },
 async list(path){
  check(!listed&&path==="workers/workers?per_page=10","inventory.list");
  listed=true;
  const response=await io.list(path);
  const p=response?.result_info;
  check(response?.success===true&&[response.errors,response.messages].every(
    a=>a===undefined||(Array.isArray(a)&&a.length===0))&&
    Array.isArray(response.result)&&p?.page===1&&p.count===3&&p.total_count===3&&
    (p.total_pages===undefined||p.total_pages===1)&&
    (p.per_page===undefined||(Number.isInteger(p.per_page)&&p.per_page>=3&&p.per_page<=10))&&
    [p,response].every(v=>(v.truncated===undefined||v.truncated===false)&&
     [v.cursor,v.next_cursor,v.next,v.next_page].every(k=>k===undefined||k===null||k==="")&&
     (v.cursors===undefined||(v.cursors!==null&&typeof v.cursors==="object"&&!Array.isArray(v.cursors)&&
      Object.entries(v.cursors).every(([k,c])=>["after","before"].includes(k)&&(c===null||c==="")))))&&
    exact(response.result?.map(r=>r?.name),expected),"inventory.envelope");
  return response;
 }});
}
