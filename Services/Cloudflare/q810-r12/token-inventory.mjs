import {panel,urlFor} from "./dashboard.mjs";
// Account token inventory only. Read names in memory, never token values.
// next() must charge the existing dashboard ledger before clicking Next once.
export async function inventory(tab,account,expected=[],next,valid=()=>true,settleMs) {
  const url=urlFor(account,"tokens");
  const view=scan(expected);
  let first=1,settled=false;
  for(;;){
    if(!valid())throw Error("tokens.deadline");
    if(!/^[a-f0-9]{32}$/.test(account)||await tab.url()!==url)throw Error("tokens.scope");
    const ready=new RegExp("^Showing\\s+"+(first===1?"[01]":first)+"\\s*[-–—]\\s*\\d+\\s+of\\s+\\d+$|^No (?:account )?(?:API )?tokens(?: yet)?$","i");
    const dialog=await panel(tab,account,"tokens",tab.playwright.getByText(ready));
    const page=await dialog.evaluate(d=>{
      const visible=e=>e.getBoundingClientRect().width>0&&e.getBoundingClientRect().height>0;
      const lines=d.innerText.split("\n").map(x=>x.trim());
      return {
        ranges:lines.filter(l=>/^Showing\s+\d/.test(l)),
        empty:lines.some(l=>/^No (?:account )?(?:API )?tokens(?: yet)?$/i.test(l)),
        clear:[...d.querySelectorAll('input')].filter(i=>visible(i)&&
          /^search(?:\s+(?:api )?tokens)?(?:…|\.\.\.)?$/i.test((i.getAttribute("aria-label")||i.placeholder||"").trim())).map(i=>i.value===""),
        busy:!!d.querySelector("[aria-busy=true]")||[...d.querySelectorAll("[role=alert]")].some(a=>a.innerText.trim()),
        rows:[...d.querySelectorAll("tbody tr")].filter(visible).map(r=>{
          const headers=[...r.closest("table").querySelectorAll("thead th")].map(c=>c.innerText.trim());
          const names=headers.flatMap((h,i)=>/^(?:token )?name$/i.test(h)?[i]:[]);
          const cell=names.length===1?r.cells[names[0]]:null;
          return cell&&visible(cell)?cell.innerText.trim():null;
        })
      };
    });
    const more=await dialog.getByRole("button",{name:/^next(?: page)?$/i}).isEnabled({timeoutMs:2000}).catch(()=>null);
    if(await tab.url()!==url)throw Error("tokens.scope");
    // The first rendered page may still describe the pre-creation list.
    // Only a complete, otherwise valid single page may await the new row.
    if(first===1&&!settled&&settleMs&&expected.length&&more!==true){
      const newest=expected.at(-1);
      if(!page.rows.includes(newest)){
        scan(expected.slice(0,-1))(page,more);
        const timeoutMs=settleMs();
        if(!(timeoutMs>0))throw Error("tokens.deadline");
        settled=true;
        try{
          await dialog.getByRole("cell",{name:newest,exact:true}).first()
            .waitFor({state:"visible",timeoutMs});
        }catch{throw Error("tokens.missingGrant")}
        continue;
      }
    }
    first=view(page,more);
    if(!first)return true;
    if(!valid()||!next||await next(dialog)!==true)throw Error("tokens.incomplete");
  }
}

export function scan(expected=[]) {
  const must=(ok,code)=>{if(!ok)throw Error("tokens."+code)};
  const pending=new Set(expected);
  must(pending.size===expected.length&&expected.every(n=>/^Q810R12-\d{13}-[SO]$/.test(n)),"expected");
  let first=1,total;
  return (p,more)=>{
    must(!p.busy,"loading");
    must(p.clear.length===1&&p.clear[0]===true,"filter");
    let end=0,count=0;
    if(p.ranges.length){
      must(p.ranges.length===1,"range");
      const m=/^Showing\s+(\d+)\s*[-–—]\s*(\d+)\s+of\s+(\d+)$/.exec(p.ranges[0]);
      must(m,"range");
      end=Number(m[2]);count=Number(m[3]);
      must(Number.isSafeInteger(count)&&Number(m[1])===(count?first:0)&&end<=count,"range");
    }else must(p.empty===true,"missing");
    total??=count;
    must(total===count,"drift");
    must(p.rows.length===end-first+1&&(!p.empty||count===0)&&(!count||end>=first),"rows");
    must(count?more===(end<count):more!==true,"pagination");
    for(const name of p.rows){
      must(typeof name==="string"&&name.trim(),"name");
      if(/q810/i.test(name.normalize("NFKC")))must(pending.delete(name),"conflict");
    }
    if(end<count)return first=end+1;
    must(!pending.size,"missingGrant");
    return 0;
  };
}
