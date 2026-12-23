// Read-only dashboard check. The caller supplies the verified dedicated tab,
// account origin with trailing slash, and Worker after one authorized navigation.
export async function deploymentHistory(tab, accountRoot, worker) {
  const role = worker === "si-q810-r2-core" ? "core" :
    worker === "si-q810-r2" ? "ingress" : "unknown";
  const page = tab.playwright;
  const until = Date.now() + 15000;
  let row = 0;
  const fail = code => { throw Error(role+"."+code+(row ? ".row"+row : "")) };
  const must = (ok, code) => { if (!ok) fail(code) };
  async function read(code, fn) {
    try { return await fn() } catch { fail(code) }
  }
  must(role !== "unknown", "target");
  must(/^https:\/\/dash\.cloudflare\.com\/[a-f0-9]{32}\/$/.test(accountRoot), "account");
  const url = accountRoot+"workers/services/view/"+worker+"/production/deployments";
  async function scope() {
    must(await read("url.read",()=>tab.url()) === url, "scope.url");
    must((await read("title.read",()=>tab.title())).includes("WsprryPi"), "scope.title");
  }
  async function wait(loc, code) {
    const left = until-Date.now();
    must(left>0, "deadline");
    await read(code,()=>loc.waitFor({state:"visible",timeoutMs:left}));
  }
  const table = page.getByRole("table",{name:"Deployment activity",exact:true});
  const rows = table.getByRole("row").filter({has:page.getByRole("cell")});
  const active = rows.filter({has:page.getByRole("cell",{name:"100% Ready",exact:true})});
  must(await read("url.read",()=>tab.url())===url,"scope.url");
  await wait(table,"table.wait");
  await scope();
  await wait(active,"active.wait");
  const header=page.getByRole("banner").filter({hasText:"Traffic %"});
  await wait(header,"summary.wait");
  await scope();
  const snapshot = await read("snapshot",()=>page.domSnapshot());
  const list = await read("rows.read",()=>rows.all());
  const activeCount = await read("active.read",()=>active.count());
  must(activeCount===1,"active.count");
  must(await read("button.read",()=>active.getByRole("button",{name:"100%",exact:true}).isVisible()),"active.button");
  must(list.length===(role==="core"?7:6),"table.count");
  const rendered = [];
  for (const r of list) {
    row++;
    must(await read("visible.read",()=>r.isVisible()),"visible");
    const data = await read("cells.read",()=>r.evaluate(e=>[
      e.cells[0].innerText.trim(),e.querySelector("time")?.getAttribute("datetime")
    ]));
    const status = await read("status.read",()=>r.getByRole("cell",{
      name:row===1?"100% Ready":"Ready",exact:true
    }).count());
    must(status===1,"status");
    rendered.push(data);
  }
  row=0;
  await scope();
  const result=verifyHistory(role,snapshot,rendered);
  const grid=await read("summary.read",()=>header.evaluate(e=>{
    const cells=node=>Array.from(node.children,c=>{
      const rect=c.getBoundingClientRect();
      return rect.width && rect.height ? c.innerText.trim() : "";
    });
    return [cells(e),Array.from(e.parentElement.children).filter(r=>r!==e)
      .flatMap(r=>Array.from(r.children,cells))];
  }));
  verifyTraffic(role,grid,result.active);
  must(await read("rows.count",()=>rows.count())===list.length,"table.drift");
  await scope();
  return result;
}

export function verifyHistory(role,snapshot,rendered) {
  let row=0;
  function must(ok,code) {
    if (!ok) throw Error(role+"."+code+(row ? ".row"+row : ""));
  }
  must(["core","ingress"].includes(role),"target");
  const summary=snapshot.split("Active deployment");
  must(summary.length===2,"summary.count");
  const parts=summary[1].split("View rollout history");
  must(parts.length>=2,"summary.boundary");
  const ids=[...parts[0].matchAll(/generic: ([a-f0-9]{8})\s*$/gm)].map(m=>m[1]);
  must(ids.length===1,"summary.versionCount");
  must((parts[0].match(/generic: 100%\s*$/gm)||[]).length>=1,"summary.percent");
  const windows=role==="core" ?
    [[185335,185338],[185208,185211],[165236,165239],[165107,165110],[161729,161733],[161725,161729],[161713,161716]] :
    [[185333,185336],[185210,185213],[165233,165237],[165108,165112],[161727,161731],[161715,161719]];
  must(rendered.length===windows.length,"table.count");
  const ax=snapshot.split("\n").filter(l=>l.includes('row "')&&l.includes(" Copy "));
  must(ax.length===rendered.length,"accessible.count");
  const versions=[];
  for (const [i,data] of rendered.entries()) {
    row=i+1;
    const m=ax[i].match(/row "([a-f0-9]{8}) Copy Manually deployed (100% )?Ready API by API token .*Dec 20, 2026, (\d\d:\d\d:\d\d) UTC More options"/);
    must(m,"accessible.format");
    must(!!m[2]===(i===0),"allocation");
    must(data[0]===m[1],"version.match");
    must(!versions.includes(m[1]),"version.duplicate");
    must(/^2026-12-20T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(data[1]),"time.format");
    must(data[1].slice(11,19)===m[3],"time.match");
    const t=Number(m[3].replaceAll(":",""));
    must(t>=windows[i][0]&&t<=windows[i][1],"time.window");
    must(t!==windows[i][1]||data[1].endsWith(".000Z"),"time.upper");
    versions.push(m[1]);
  }
  row=0;
  must(ids[0]===versions[0],"summary.match");
  return {role,versions,active:ids[0],allocation:100};
}
export function verifyTraffic(role,[headers,rows],active) {
  function must(ok,code) { if (!ok) throw Error(role+".summary."+code) }
  must(rows.length===1,"rows");
  must(headers.length===rows[0].length,"columns");
  for(const key of ["Version ID","Traffic %"])
    must(headers.filter(h=>h===key).length===1,key==="Version ID"?"versionHeader":"trafficHeader");
  must(rows[0][headers.indexOf("Version ID")]===active,"versionDrift");
  must(rows[0][headers.indexOf("Traffic %")]==="100%","traffic");
}
