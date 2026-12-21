// Gate E browser adapter. No browser calls at import. Use once per supervisor.
// Invoke receive only after the existing single-submit guard releases the click.
// The sink must be the already verified role-specific secure prompt.
import {inventory} from "./token-inventory.mjs";

// charge("E", action) must debit the existing E dashboard ledger and return
// true before Done or Next. No token or page content is passed to the ledger.
export function grantHandoff(tab, account, start, charge) {
  const url="https://dash.cloudflare.com/"+account+"/settings/api-tokens";
  const selectors='[role="dialog"],[role="alertdialog"]';
  const roles=["scripts","observability"];
  const labels=["S","O"].map(s=>"Q810R12-"+start+"-"+s);
  const stop=code=>({ok:false,code:"handoff."+code});
  let index=0;
  return async function receive(role, reviewedName, sink, remainingMs) {
    const i=index;
    index=-1; // consume before any asynchronous step, including a failed read
    if(i<0||i>=roles.length)return stop("spent");
    if(role!==roles[i]||reviewedName!==labels[i])return stop("role");
    if(!/^[0-9a-f]{32}$/.test(account)||!Number.isSafeInteger(start)||
       !/^[1-9]\d{12}$/.test(String(start)))return stop("scope");
    if(typeof sink!=="function"||sink.role!==role)return stop("sink");
    if(!Number.isSafeInteger(remainingMs)||remainingMs<=0)return stop("deadline");
    let phase="scope",result;
    try {
      let last=Date.now(),expired=false;
      const end=Math.min(last+remainingMs,start+120*60000);
      const valid=()=>{
        const now=Date.now();
        if(now<start||now<last||now>=end)expired=true;
        last=now;
        return !expired;
      };
      if(!valid())return stop("deadline");
      const current=await tab.url();
      if(current!==url&&current!==url+"/create")return stop("scope");
      phase="wait";
      const ms=Math.min(15000,end-Date.now());
      if(ms<=0)return stop("deadline");
      await tab.playwright.locator(selectors).filter({visible:true,hasText:/cfat_/})
        .first().waitFor({state:"visible",timeoutMs:ms});
      phase="scope";
      if(await tab.url()!==url)return stop("scope");
      if(!valid())return stop("deadline");
      phase="read";
      result=await tab.playwright.evaluate(({selectors,expected})=>{
        // Only rendered text, never clipboard, page dumps, or hidden inputs.
        const visible=e=>{
          const r=e.getBoundingClientRect();
          const style=getComputedStyle(e);
          return r.width>0&&r.height>0&&style.visibility==="visible"&&style.opacity!=="0";
        };
        const boxes=Array.from(document.querySelectorAll(selectors)).filter(visible);
        const candidates=boxes.filter(e=>/cfat_/i.test(e.innerText));
        // A containing settings dialog may repeat a nested result's text.
        const leaves=candidates.filter(e=>!candidates.some(o=>o!==e&&e.contains(o)));
        if(leaves.length!==1)return {code:"overlay"};
        const text=leaves[0].innerText;
        if(/\b(errors?|failure|failed|unsuccessful|not (?:successfully )?created|could not|not successful|denied|unable|challenge|captcha)\b/i.test(text))
          return {code:"rejected"};
        const notice=text.replaceAll(expected,"token");
        if(!/\b(copy|copied)\b/i.test(text)||
           !/\b(?:token(?:\s+was)?(?:\s+successfully)?\s+created|successfully\s+created\s+(?:(?:a|an|your|the|new|api)\s+)*token)\b/i.test(notice))
          return {code:"success"};
        const message=text.replace(/cfat_[a-zA-Z0-9_-]+/g,"");
        const labels=message.match(/[a-zA-Z0-9_-]*Q810R\d+-[a-zA-Z0-9_-]*/gi)||[];
        if(labels.some(n=>n!==expected)||/q810/i.test(message.replaceAll(expected,"").normalize("NFKC")))
          return {code:"label"};
        const values=text.match(/(?<![a-zA-Z0-9_-])cfat_[a-zA-Z0-9_-]{30,200}(?=$|[\s"'`])/g)||[];
        if(!values.length||values.length!==(text.match(/cfat_/gi)||[]).length)
          return {code:"format"};
        if(new Set(values).size!==1)return {code:"ambiguous"};
        // Nested settings containers can repeat the same rendered result.
        // Do not discard a second candidate that exists only in the parent.
        if(candidates.some(e=>(e.innerText.match(/cfat_[a-zA-Z0-9_-]*/gi)||[]).some(v=>v!==values[0])))
          return {code:"ambiguous"};
        return {value:values[0],unlabeled:labels.length===0};
      },{selectors,expected:reviewedName});
      if(result.code)return stop(["overlay","rejected","success","label","format","ambiguous"]
        .includes(result.code)?result.code:"read");
      if(typeof result.value!=="string"||!/^cfat_[a-zA-Z0-9_-]{30,200}$/.test(result.value))
        return stop("format");
      phase="scope";
      if(await tab.url()!==url)return stop("scope");
      if(!valid())return stop("deadline");
      if(typeof result.unlabeled!=="boolean")return stop("read");
      if(result.unlabeled){
        // The result may hide an old table. Hold the value only in this
        // invocation until the account panel has reconciled both roles.
        const click=async (action,button)=>{
          if(await tab.url()!==url||!valid())return false;
          if(typeof charge!=="function"||await charge("E",action)!==true)return false;
          if(await tab.url()!==url||!valid())return false;
          await button.click({timeoutMs:Math.min(5000,end-last)});
          return true;
        };
        phase="dismiss";
        const overlay=tab.playwright.locator(selectors).filter({visible:true,hasText:/cfat_/});
        const done=overlay.getByRole("button",{name:"Done",exact:true});
        if(await done.count()!==1)return stop("dismiss");
        if(!await click("done",done))return stop(valid()?"dismiss":"deadline");
        if(!valid())return stop("deadline");
        await overlay.first().waitFor({state:"hidden",timeoutMs:Math.min(15000,end-last)});
        if(!valid())return stop("deadline");
        if(await tab.url()!==url)return stop("scope");
        phase="inventory";
        const next=dialog=>click("next",dialog.getByRole("button",{name:/^next(?: page)?$/i}));
        const settleMs=()=>valid()?Math.min(15000,end-last):0;
        try{
          if(await inventory(tab,account,labels.slice(0,i+1),next,valid,settleMs)!==true)
            return stop("inventory");
        }catch(error){
          if(!valid())return stop("deadline");
          const reason=Object.getOwnPropertyDescriptor(error??{},"message")?.value;
          if(reason==="tokens.scope"||reason==="dashboard.scope")return stop("scope");
          if(reason==="tokens.conflict")return stop("inventoryConflict");
          if(reason==="tokens.missingGrant")return stop("inventoryMissing");
          return stop("inventory");
        }
        if(await tab.url()!==url)return stop("scope");
        if(!valid())return stop("deadline");
      }
      phase="sink";
      const delivered=await sink(result.value,valid);
      if(!valid())return stop("deadline");
      if(delivered!==true)return stop("sink");
      index=i+1;
      return {ok:true,role};
    } catch {return stop(phase)}
    finally {result=undefined}
  };
}

// Bind an existing Q810Input prompt before the authorized submission.
// Never log accessibility output, field contents, or native exceptions.
export async function bindPrompt(app,role) {
  const state=()=>app.getAXState({emit:false,disableDiffing:true});
  const valid=s=>["scripts","observability"].includes(role)&&
    s.startsWith('Window: "Q810 R4 R12 '+role+' transfer", App: Q810Input.')&&
    (s.match(/^\s*\d+ secure text field/gm)||[]).length===1&&
    (s.match(/^\s*\d+ button Submit$/gm)||[]).length===1;
  let used=false;
  try {
    const initial=await state();
    if(!valid(initial)||initial.includes("contains secure text"))return null;
    const sink=async (value,validTime)=>{
      if(typeof validTime!=="function")return false;
      if(used)return false;
      used=true;
      try {
        const before=await state();
        if(!valid(before)||before.includes("contains secure text")||!validTime())return false;
        await app.setValue(Number(before.match(/^\s*(\d+) secure text field/m)[1]),value);
        const after=await state();
        if(!valid(after)||!after.includes("contains secure text")||!validTime())return false;
        await app.click(Number(after.match(/^\s*(\d+) button Submit$/m)[1]));
        return true; // Supervisor acknowledgement is checked independently.
      } catch {return false}
    };
    return Object.freeze(Object.assign(sink,{role}));
  } catch {return null}
}
