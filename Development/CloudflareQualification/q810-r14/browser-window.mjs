// One instance per window. Never close over a REPL phase or replace a counter.
import {owner, visit, openEvidence, urlFor} from "./dashboard.mjs";
import {inventory} from "./token-inventory.mjs";
import {grantHandoff} from "./grant-handoff.mjs";

const limits = Object.freeze({C:80, E:100, F:40, X:46});
const minutes = Object.freeze({C:60, E:120, F:210, X:240});
const requireState = (ok, code) => { if (!ok) throw Error("browser."+code); };

export function browserWindow(tab, account, start) {
  const tokens = urlFor(account,"tokens");
  const root = "https://dash.cloudflare.com/"+account+"/";
  requireState(Number.isSafeInteger(start) && /^\d{13}$/.test(String(start)), "start");
  // Reserve the single clock exchange and three public fixture reads in C.
  const counts = {C:4,E:0,F:0,X:0};
  let current = "C", last = start, busy = false, grant = 0;
  function check(p) {
    requireState(typeof p==="string" && p === current && Object.hasOwn(limits,p), "phase");
    const now = Date.now();
    requireState(Number.isSafeInteger(now) && now >= last && now < start+minutes[p]*60000, "deadline");
    last = now;
  }
  function charge(p, until=Infinity) {
    check(p);
    requireState(last < until, "validity");
    requireState(counts[p] < limits[p], "budget");
    counts[p]++;
    return true;
  }
  function advance(p) {
    requireState(!busy, "busy");
    requireState(current !== "closed" && (p === "X" && current !== "X" ||
      current === "C" && p === "E" || current === "E" && p === "F" ||
      current === "X" && p === "closed"), "transition");
    if (p === "E" || p === "F") check(current);
    if (p==="F") requireState(grant===2,"grants");
    current = p;
  }
  async function run(p, fn) {
    check(p);
    requireState(!busy,"busy");
    busy = true;
    try {
      const result = await fn();
      check(p);
      return result;
    } finally { busy = false; }
  }
  // Created in C, shared by both grants. The receiver supplies E explicitly.
  const transfer = grantHandoff(tab,account,start,p=>charge(p));
  function issue(plan, button, sink) {
    return run("E",async()=>{
      const i = grant;
      requireState(i===0 || i===1,"spent");
      const role = ["scripts","observability"][i];
      const label = "Q810R14-"+start+"-"+["S","O"][i];
      const begin = Date.parse(plan.not_before);
      requireState(plan.role===role && plan.name===label &&
        typeof sink==="function" && sink.role===role,"grant");
      requireState(await tab.url()===tokens+"/create","scope");
      const utc = t=>new Date(t).toISOString().replace(".000Z","Z");
      check("E");
      const reviewEnd=begin+240000;
      requireState(begin>=Math.floor(start/60000)*60000 && begin<=last &&
        Number.isSafeInteger(begin) && begin%60000===0 &&
        plan.not_before===utc(begin) && plan.expires_on===utc((Math.floor(start/60000)+239)*60000) &&
        reviewEnd+600000 < start+7200000,"validity");
      // Consume before dispatch, even when the browser cannot confirm the click.
      charge("E",reviewEnd-1000);
      grant = -1;
      try { await button.click({timeoutMs:Math.min(5000,reviewEnd-1000-last)}); }
      catch { throw Error("browser.submissionUncertain"); }
      const result = await transfer(role,label,sink,start+7200000-Date.now());
      check("E");
      if (result.ok) grant = i+1;
      return result;
    });
  }
  async function action(p, locator, method="click", value, page) {
    requireState(["click","press","fill","check"].includes(method),"method");
    const url = await tab.url();
    if (page!==undefined) {
      requireState(typeof page==="string" && page.startsWith(root) &&
        !page.startsWith(tokens) && url===page,"scope");
    } else {
      requireState(url === tokens || p==="E" && url === tokens+"/create","scope");
    }
    charge(p);
    const options = {timeoutMs:Math.min(5000,start+minutes[p]*60000-last)};
    if (method==="fill" || method==="press") await locator[method](value,options);
    else await locator[method](options);
  }
  function reconcile(p, expected=[]) {
    return run(p,async()=>{
      requireState(p!=="C" || Array.isArray(expected) && expected.length===0,"inventory");
      const next = async dialog => {
        requireState(await tab.url()===tokens, "scope");
        charge(p);
        await dialog.getByRole("button",{name:/^next(?: page)?$/i}).click({timeoutMs:Math.min(5000,start+minutes[p]*60000-last)});
        return true;
      };
      return inventory(tab,account,expected,next,()=>{check(p);return true});
    });
  }
  return Object.freeze({
    advance, issue, reconcile,
    snapshot:()=>Object.freeze({phase:current,...counts}),
    owner:()=>run("C",()=>owner(tab,account,()=>charge("C"))),
    tokens:p=>run(p,()=>visit(tab,account,"tokens",()=>charge(p))),
    evidence:(p,key,ns)=>run(p,()=>openEvidence(tab,account,key,()=>charge(p),ns)),
    form:(locator,method,value)=>run("E",()=>action("E",locator,method,value)),
    cleanup:(locator,method,value)=>run("X",()=>action("X",locator,method,value)),
    reload:p=>run(p,async()=>{
      requireState(await tab.url()===tokens,"scope");
      charge(p);
      await tab.reload();
      requireState(await tab.url()===tokens,"scope");
    }),
    // Explicitly scoped interaction for non-token controls (range selection,
    // navigation recovery, or independent shutdown) on a verified account page.
    control:(p,url,locator,method,value)=>run(p,()=>{
      requireState(typeof url==="string","scope");
      return action(p,locator,method,value,url);
    }),
    // UI recovery and other reviewed account navigation, including shutdown.
    visit:(p,url)=>run(p,async()=>{
      const target=new URL(url);
      requireState(target.href===url && url.startsWith(root) && (await tab.url()).startsWith(root),"scope");
      charge(p);
      await tab.goto(url);
      requireState(await tab.url()===url,"scope");
    })
  });
}
