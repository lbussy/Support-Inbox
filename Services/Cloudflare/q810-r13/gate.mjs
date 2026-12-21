import {createHash} from "node:crypto";
import {requireSafe as check,production} from "./isolation.mjs";

// SHA-256 of JSON values. Only non-secret identity commitments belong here.
const hash=value=>createHash("sha256").update(JSON.stringify(value)).digest("hex");
const accountPin="dfbb8f730f28b624b66ab757c1569101c6a9217fe28c72a9dc4d18af5d06d019";
const namespacePin="9f3e446c234268e0ed75ad997fffb5262e497f416902e9c25b3bf917cd03bc1f";
const historyPin="2f36a8b20411186791741b2a28d339072c8945116f3c7038438ede82231f7249";

export function verifyHistory(account,core,ingress){
  const prefixes=ids=>ids.map(id=>id.slice(0,8));
  check(hash([account,prefixes(core),prefixes(ingress)])===historyPin,"history.pins");
}

export function reconcile(account,start,v){
  check(typeof account==="string"&&hash(account)===accountPin&&v?.account===account&&
    Number.isSafeInteger(start)&&start>1797802150000&&v.start===start,"inventory.scope");
  const days=[...new Set([start,start+14400000-1].map(t=>new Date(t).toISOString().slice(0,10)))];
  check(v.reservesVerified===true&&JSON.stringify(v.reserveDays)===JSON.stringify(days),"inventory.view");
  const s=v.screen;
  check(s?.worker==="si-q810-r2-core"&&s.instance==="Q810-r2"&&s.covering===true&&
    [4,6].includes(s.requests)&&s.errors===0&&s.storage==="20.48 kB"&&typeof s.namespace==="string"&&
    hash(s.namespace)===namespacePin&&v.priorClosure===true&&v.priorEOnly===true,"recovery.evidence");
  const p=v.production;
  check(p?.name===production&&p.active100===true&&typeof p.active==="string"&&
    /^[a-f0-9]{8}(?:-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})?$/.test(p.active)&&
    Array.isArray(p.routes)&&p.routes.length===3&&new Set(p.routes).size===3&&
    Array.from(p.routes).every(r=>typeof r==="string"&&r.trim()),"inventory.production");
  check(v.issues?.OPEN==="477"&&v.issues.CLOSED==="493"&&v.issues.PR==="489"&&
    v.host==="si-q810-r2.wsprrypi.workers.dev","inventory.fixtures");
  return Object.freeze({namespace:s.namespace,account});
}

export function verifyGroups(account,scripts,observability){
  check([account,scripts,observability].every(v=>typeof v==="string"&&/^[a-f0-9]{32}$/.test(v))&&
    hash([account,scripts,observability])==="8527d3e2041f3b2e9422f9f9168268f43a9c7428d219f61bb5269330f8022ca3","grant.scope");
}
