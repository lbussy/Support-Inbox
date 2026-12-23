// Account token inventory only. Read names in memory, never token values.
// next() must charge the existing dashboard ledger before clicking Next once.
export async function inventory(tab,account,expected=[],next) {
  const url="https://dash.cloudflare.com/"+account+"/settings/api-tokens";
  const dialog=tab.playwright.getByRole("dialog");
  const view=scan(expected);
  let first=1;
  for(;;){
    if(!/^[a-f0-9]{32}$/.test(account)||await tab.url()!==url)throw Error("tokens.scope");
    const ready=new RegExp("^Showing\\s+"+(first===1?"[01]":first)+"\\s*[-–]\\s*\\d+\\s+of\\s+\\d+$|^No (?:account )?(?:API )?tokens(?: yet)?$","i");
    try {await dialog.getByText(ready).waitFor({state:"visible",timeoutMs:15000})}
    catch {throw Error("tokens.loading")}
    const s=await tab.playwright.domSnapshot();
    if(await tab.url()!==url||!s.includes("generic: WsprryPi")||
       !s.includes('heading "Account API tokens"'))throw Error("tokens.scope");
    const page=await dialog.evaluate(d=>{
      const visible=e=>e.getBoundingClientRect().width>0&&e.getBoundingClientRect().height>0;
      const lines=d.innerText.split("\n").map(x=>x.trim());
      return {
        ranges:lines.filter(l=>/^Showing\s+\d/.test(l)),
        empty:lines.some(l=>/^No (?:account )?(?:API )?tokens(?: yet)?$/i.test(l)),
        clear:[...d.querySelectorAll('input[aria-label="Search…"]')].filter(visible).map(i=>i.value===""),
        busy:!!d.querySelector("[aria-busy=true]")||[...d.querySelectorAll("[role=alert]")].some(a=>a.innerText.trim()),
        rows:[...d.querySelectorAll("tbody tr")].map(r=>{
          const links=r.cells[0]?.querySelectorAll("a");
          return links?.length===1&&visible(links[0])?links[0].innerText.trim():null;
        })
      };
    });
    const more=await dialog.getByRole("button",{name:"Next page",exact:true}).isEnabled({timeoutMs:2000}).catch(()=>null);
    if(await tab.url()!==url)throw Error("tokens.scope");
    first=view(page,more);
    if(!first)return true;
    if(!next)throw Error("tokens.incomplete");
    await next();
  }
}

export function scan(expected=[]) {
  const must=(ok,code)=>{if(!ok)throw Error("tokens."+code)};
  const pending=new Set(expected);
  must(pending.size===expected.length&&expected.every(n=>/^Q810R11-\d{13}-[SO]$/.test(n)),"expected");
  let first=1,total;
  return (p,more)=>{
    must(!p.busy,"loading");
    must(p.clear.length===1&&p.clear[0]===true,"filter");
    let end=0,count=0;
    if(p.ranges.length){
      must(p.ranges.length===1,"range");
      const m=/^Showing\s+(\d+)\s*[-–]\s*(\d+)\s+of\s+(\d+)$/.exec(p.ranges[0]);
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
