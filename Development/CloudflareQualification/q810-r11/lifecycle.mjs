import {validTime} from "./envelope.mjs";
import {createHash} from "node:crypto";
import {bindings, controls, core, identity, ingress, inventory, isolation, pair,
  requireSafe as check} from "./isolation.mjs";

const uuid = s => typeof s === "string" && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(s);
const artifacts = {
  [core]: ["candidate.mjs","07a8fe7e3572a541986aca6b5a669e066e66dc3ebf829353de047eb978884c68"],
  [ingress]: ["front.mjs","c4e112bf165afe6333aa9da95b168c85b3351cd83c74568b6ed7fabee43b0b92"]
};
const r10 = "ab352454eb8cbaa6c4dcdd4ac6e68cad22bcb1cababa4a870ca15c1b19428cb1";
const successor = "2203055bbb411c33e69e9f5ffdfce2d342bbfced07b06ff9387a626c6b79c937";
const utc=t=>Date.parse("2026-12-20T"+t+"Z");
const creation={from:utc("16:17:12"),to:utc("16:17:34")};
// Newest first, role-specific windows including the bounded clock skew.
const historyWindows={
 [core]:[["18:53:35","18:53:38"],["18:52:08","18:52:11"],["16:52:36","16:52:39"],["16:51:07","16:51:10"],
         ["16:17:29","16:17:33"],["16:17:25","16:17:29"],["16:17:13","16:17:16"]],
 [ingress]:[["18:53:33","18:53:36"],["18:52:10","18:52:13"],["16:52:33","16:52:37"],["16:51:08","16:51:12"],
            ["16:17:27","16:17:31"],["16:17:15","16:17:19"]]
};
export function moduleCheck(target, v, historical=-1) {
  const [name, digest] = artifacts[target];
  const m = v.modules;
  check(v.main_module === name && v.compatibility_date === "2026-11-01" &&
    Array.isArray(m) && m.length === 1 && m[0].name === name &&
    typeof m[0].content_base64 === "string" &&
    Buffer.from(m[0].content_base64,"base64").toString("base64") === m[0].content_base64 &&
    createHash("sha256").update(Buffer.from(m[0].content_base64,"base64")).digest("hex") === (target!==core?digest:historical===-1?successor:historical<2?r10:digest),
    "module.digest");
}
const route = enabled => ({enabled,previews_enabled:false});
const logging = enabled => ({enabled,logs:enabled ?
  {enabled:true,head_sampling_rate:1,invocation_logs:true} : {enabled:false},traces:{enabled:false}});

// All calls use the supervisor's existing bounded, account-pinned transport.
// list returns the inventory envelope. read and write return only result.
// The supervisor remains responsible for gate clocks, credentials and driver.
export function recovery({list,read,write,payload,record,baseline}) {
  let state = "initial", ids, namespace, touched = false, busy = false;
  const versions = new Map();
  const path = x => "workers/workers/" + ids[x];
  async function transition(from, to, fn) {
    check(!busy && from.includes(state), "lifecycle.order");
    busy = true;
    state = "stopped";
    try {
      await fn();
      state = to;
    } finally { busy = false; }
  }
  async function inspect(x, enabled, logs) {
    const w = await read(path(x));
    controls(x,w,ids,enabled,logs);
    record(x,"controls.checked");
    isolation(x,w,ids,namespace);
    record(x,"isolation.checked");
  }
  async function verifyVersion(x, version, historical=-1) {
    const current = await read(path(x)+"/versions/"+version+"?include=modules");
    check(current.id === version,"version.identity");
    moduleCheck(x,current,historical);
  }
  async function checkDeployment(x, expected, original) {
    const base = "workers/scripts/"+x;
    const history = (await read(base+"/deployments?per_page=20")).deployments;
    check(Array.isArray(history) && history.length === expected.length, "history.count");
    const observed = [];
    for (const [i,d] of history.entries()) {
      check(Array.isArray(d.versions) && d.versions.length === 1, "history.split");
      const v = d.versions[0];
      check(v.percentage === 100 && uuid(v.version_id) && v.version_id.startsWith(expected[i]),
        "history.identity");
      if (original) {

        const [lo,hi]=historyWindows[x][i].map(utc);
        check(validTime(d.created_on,hi) && Date.parse(d.created_on) >= lo && Date.parse(d.created_on) <= hi, "history.time");
        await verifyVersion(x,v.version_id,i);
      }
      observed.push(v.version_id);
    }
    check(new Set(observed).size === observed.length, "history.duplicate");
    return observed;
  }
  async function checkBindings(x, spec) {
    const settings = await read("workers/scripts/"+x+"/settings");
    namespace = bindings(x, settings.bindings, spec.bindings, namespace);
    record(x,"bindings.checked");
  }
  function specFor(x, p) {
    const spec = payload(x,p,false);
    check(!Object.hasOwn(spec,"migrations"), "migration.forbidden");
    const expected = p === "OFF" ? ["PHASE"] : x === core ?
      ["PHASE","START","OPEN","CLOSED","PR","SEAL","KEY","ADMIN","READER"] :
      ["PHASE","START","HOST","DRIVER","STOP"];
    expected.push(x === core ? "SCREEN" : "CORE");
    check(Array.isArray(spec.bindings) &&
      spec.bindings.map(b=>b.name).sort().join() === expected.sort().join() &&
      spec.bindings.find(b=>b.name==="PHASE")?.text === p, "payload.scope");
    for (const b of spec.bindings) {
      if (b.name === "CORE") check(b.type === "service" && b.service === core &&
        Object.keys(b).length === 3, "payload.service");
      else if (b.name === "SCREEN") check(b.type === "durable_object_namespace" &&
        b.class_name === "Screen" && Object.keys(b).length === 3, "payload.object");
      else if (["DRIVER","STOP","ADMIN","READER","KEY","SEAL"].includes(b.name))
        check(b.type === "secret_text" && /^[0-9a-f]{64}$/.test(b.text), "payload.secret");
      else check(b.type === "plain_text", "payload.var");
    }
    moduleCheck(x,spec);
    return spec;
  }
  async function mutate(x, method, body) {
    identity(x,await read(path(x)),ids);
    touched = true;
    return write(path(x)+(method === "POST" ? "/versions?deploy=true" : ""),method,body);
  }
  async function deploy(x,p) {
    const spec = specFor(x,p);
    const id = (await mutate(x,"POST",spec)).id;
    check(uuid(id) && !versions.get(x).includes(id), "version.new");
    versions.get(x).unshift(id);
    await verifyVersion(x,id);
    await checkDeployment(x,versions.get(x),false);
    await checkBindings(x,spec);
  }
  async function preflight() {
    return transition(["initial"],"disabled",async()=>{
      check(baseline.priorRequests === 4 && baseline.priorEOnly === true &&
        baseline.noAlternateIngress === true && baseline.priorClosure === true, "recovery.evidence");
      const {result,result_info} = await list("workers/workers?per_page=10");
      ids = inventory(result,result_info,creation);
      for (const x of pair) {
        const pins = baseline[x];
        check(Array.isArray(pins) && pins.length === historyWindows[x].length &&
          pins.every(v => typeof v === "string" && (/^[a-f0-9]{8}$/.test(v) || uuid(v))) &&
          new Set(pins.map(v=>v.slice(0,8))).size === pins.length, "history.pins");
        versions.set(x,await checkDeployment(x,pins,true));
        await checkBindings(x,specFor(x,"OFF"));
        await inspect(x,false,false);
      }
    });
  }
  async function stage(p) {
    check(p === "E" || p === "F","phase");
    return transition([p === "E" ? "disabled" : "E-closed"],p+"-staged",async()=>{
      for (const x of pair) await inspect(x,false,x === core && p === "F");
      if (p === "E") {
        await mutate(core,"PATCH",{observability:logging(true),logpush:false});
        await inspect(core,false,true);
      }
      for (const x of pair) {
        await deploy(x,p);
        await inspect(x,false,x === core);
      }
    });
  }
  async function enable(p) {
    return transition([p+"-staged"],p+"-open",async()=>{
      for (const x of pair) {
        await checkDeployment(x,versions.get(x),false);
        await checkBindings(x,specFor(x,p));
        await inspect(x,false,x === core);
      }
      await mutate(ingress,"PATCH",{subdomain:route(true)});
      await inspect(ingress,true,false);
      await inspect(core,false,true);
    });
  }
  async function disable(p) {
    return transition([p+"-open"],p+"-closed",async()=>{
      await mutate(ingress,"PATCH",{subdomain:route(false)});
      await inspect(ingress,false,false);
      await inspect(core,false,true);
    });
  }
  async function close() {
    check(!busy && state !== "closed","closure.order");
    state = "closed";
    if (!touched) return {untouched:true};
    const failures = [];
    // A containment problem for one target must not suppress the other.
    for (const x of [ingress,core]) {
      for (const [code,fn] of [
        ["disable",()=>mutate(x,"PATCH",{subdomain:route(false),observability:logging(false),logpush:false})],
        ["remove",()=>deploy(x,"OFF")],
        ["verify",()=>inspect(x,false,false)]
      ]) {
        try { await fn(); }
        catch { failures.push({target:x,step:code}); }
      }
    }
    return {failures};
  }
  return Object.freeze({preflight,stage,enable,disable,close,
    current() {
      check(state === "E-open" || state === "F-open","driver.closed");
      return versions.get(core)[0];
    }});
}
