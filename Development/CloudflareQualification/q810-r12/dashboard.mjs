// No navigation at import. Each transition is charged once before dispatch.
const must=(ok,code)=>{if(!ok)throw Error("dashboard."+code)};
const paths={
  profile:"settings/profile",members:"settings/members",tokens:"settings/api-tokens",
  workers:"workers-and-pages",objects:"workers/durable-objects",
  plans:"observability/plans",usage:"observability/usage",settings:"observability/settings",
  destinations:"observability/destinations",
  deployment:"workers/services/view/wsprrypi-support/production/deployments",
  domains:"workers/services/view/wsprrypi-support/production/domains"
};
export function urlFor(account,key,namespace){
  must(typeof account==="string"&&/^[a-f0-9]{32}$/.test(account),"account");
  const path=key==="screen"&&typeof namespace==="string"&&/^[a-f0-9]{32}$/.test(namespace)
    ?"workers/durable-objects/view/"+namespace+"/overview":Object.hasOwn(paths,key)&&paths[key];
  must(typeof path==="string","path");
  return "https://dash.cloudflare.com/"+account+"/"+path;
}
export async function scope(tab,url){
  must(await tab.url()===url,"scope");
}
export async function visit(tab,account,key,charge,namespace){
  const url=urlFor(account,key,namespace);
  must((await tab.url())?.startsWith("https://dash.cloudflare.com/"+account+"/"),"scope");
  must(await charge(key)===true,"budget");
  try{await tab.goto(url)}catch{throw Error("dashboard."+key+".navigation")}
  await scope(tab,url);
}

// Wait only for a visible observation, never a layout landmark or a sidebar
// label. The caller still validates actual values, uniqueness and completeness.
export async function observe(tab,account,key,locator,namespace){
  const url=urlFor(account,key,namespace);
  await scope(tab,url);
  try{await locator.filter({visible:true}).first().waitFor({state:"visible",timeoutMs:15000})}
  catch{throw Error("dashboard."+key+".loading")}
  await scope(tab,url);
}
export async function panel(tab,account,key,signal){
  const p=tab.playwright;
  const dialogs=p.getByRole("dialog").or(p.getByRole("alertdialog")).filter({visible:true});
  const heading={profile:/^(general|profile|my profile)$/i,members:/^(account )?members$/i,
    tokens:/^account api tokens$/i}[key];
  const target=dialogs.filter({has:p.getByRole("heading",{name:heading})});
  await observe(tab,account,key,target.filter({has:signal}));
  must(await dialogs.count()===1&&await target.count()===1,"ambiguous");
  return target;
}

export function identity(text){
  const addresses=new Set(text.match(/[^\s<>()·,;]+@[^\s<>()·,;]+/g));
  must(addresses.size===1,"identity");
  return [...addresses][0];
}
export function verifyMember(tables,email){
  const matches=[];
  for(const {headers,rows} of tables){
    const h=headers.map(x=>x.trim().replace(/\s+/g," ").toLowerCase());
    if(!h.includes("super admin"))continue;
    const indexes=["name","super admin","status"].map(k=>{
      must(h.filter(x=>x===k).length===1,"columns");return h.indexOf(k);
    });
    for(const row of rows){
      const [name,admin,status]=indexes.map(i=>row[i]?.trim());
      if(name===email)matches.push({admin,status});
    }
  }
  must(matches.length===1,"member");
  must(matches[0].admin==="Yes"&&matches[0].status==="Active","owner");
  return true;
}
export async function owner(tab,account,charge){
  const p=tab.playwright;
  await visit(tab,account,"profile",charge);
  const profile=await panel(tab,account,"profile",p.getByText(/\S+@\S+/));
  const email=identity(await profile.innerText({timeoutMs:2000}));
  await scope(tab,urlFor(account,"profile"));
  await visit(tab,account,"members",charge);
  const members=await panel(tab,account,"members",p.getByRole("row").filter({hasText:email}));
  const tables=await members.evaluate(d=>{
    const visible=e=>e.getBoundingClientRect().width>0&&e.getBoundingClientRect().height>0;
    return [...d.querySelectorAll("table")].filter(visible).map(t=>({
      headers:[...t.querySelectorAll("thead th")].map(c=>c.innerText),
      rows:[...t.querySelectorAll("tbody tr")].filter(visible).map(r=>[...r.cells].map(c=>c.innerText))
    }));
  });
  await scope(tab,urlFor(account,"members"));
  return verifyMember(tables,email);
}

// These signals indicate rendering only. Never wait for a passing value.
export function signal(p,key){
  const patterns={
    workers:/^\s*[\d,.]+\s*\/\s*[\d,.]+\s*$/,
    objects:/\b(?:GB[- ]?sec(?:onds?)?|GB-s)\b/i,
    screen:/\bQ810-r2\b/i,
    plans:/\d+\s*[- ]?\s*days?\s+retention/i,
    usage:/[\d.]+\s*\/\s*[\d.]+\s*(?:GB|MB|TB)\b/i,
    settings:/no (?:observability )?datasets/i,
    destinations:/no (?:observability )?destinations/i,
    deployment:/\d+(?:\.\d+)?%/i,
    domains:/support\.wsprrypi\.net/i
  };
  must(Object.hasOwn(patterns,key),"path");
  if(["screen","deployment","domains"].includes(key))
    return p.getByRole("row").filter({hasText:patterns[key]});
  if(["destinations","settings"].includes(key))
    return p.getByRole("row").filter({has:p.getByRole("cell").filter({hasText:/\S/})})
      .or(p.getByText(patterns[key]));
  return p.getByText(patterns[key]);
}
export async function openEvidence(tab,account,key,charge,namespace){
  const locator=signal(tab.playwright,key);
  await visit(tab,account,key,charge,namespace);
  await observe(tab,account,key,locator,namespace);
}
