import assert from "node:assert/strict";
import {verifyHistory, deploymentHistory, verifyTraffic} from "./deployment-history.mjs";
for(const role of ["core","ingress"]){
  const times=role==="core"?["18:53:36","18:52:09","16:52:37","16:51:08","16:17:31","16:17:26","16:17:14"]:
    ["18:53:34","18:52:11","16:52:35","16:51:10","16:17:28","16:17:17"];
  const rows=times.map((t,i)=>["abcd000"+i,"2026-12-20T"+t+".123Z"]);
  const text=["Active deployment","generic: abcd0000","generic: 100%","View rollout history",
    ...times.map((t,i)=>'row "abcd000'+i+' Copy Manually deployed '+(i?"":"100% ")+'Ready API by API token 1h ago , Dec 20, 2026, '+t+' UTC More options"')].join("\n");
  assert.equal(verifyHistory(role,text,rows).versions.length,rows.length);
  const reject=(s,code,r=rows)=>assert.throws(()=>verifyHistory(role,s,r),{message:role+"."+code});
  reject(text.replace("generic: abcd0000",""),"summary.versionCount");
  reject(text.replace("abcd0000","deadbeef"),"summary.match");
  reject(text.replace("100%","50%"),"summary.percent");
  reject(text.replace("100% Ready","Ready"),"allocation.row1");
  reject(text.replace("deployed Ready","deployed 100% Ready"),"allocation.row2");
  reject(text.replace("abcd0001","abcd0000"),"version.duplicate.row2",rows.map(([v,t],i)=>[i===1?rows[0][0]:v,t]));
  reject(text.replace(times[1],"00:00:00"),"time.match.row2");
  reject(text,"table.count",rows.slice(1));
  reject(text.replace(" Copy "," "),"accessible.count");
  reject(text.replace("Ready","Failed"),"accessible.format.row1");
  const root="https://dash.cloudflare.com/"+"a".repeat(32)+"/";
  const worker="si-q810-r2"+(role==="core"?"-core":"");
  let loaded=false,fail=false;
  const loc={getByRole(name){return name==="banner"?banner:name==="cell"?{count:async()=>1}:loc},filter(){return this.filtered?{...loc,count:async()=>1}:{...this,filtered:true}},
    async waitFor(){},async count(){return rows.length},async isVisible(){return true},
    async all(){return rows.map(data=>({...loc,evaluate:async()=>data}))}};
  const grid=[["Version ID","Traffic %","Error rate"],[["abcd0000","100%","0%"]]];
  const banner={...loc,evaluate:async()=>grid,async waitFor(){if(fail)throw Error("private");loaded=true}};
  const tab={playwright:{...loc,domSnapshot:async()=>loaded?text:"Active deployment"},
    title:async()=>"WsprryPi",url:async()=>root+"workers/services/view/"+worker+"/production/deployments"};
  assert.equal((await deploymentHistory(tab,root,worker)).allocation,100);
  fail=true;
  await assert.rejects(deploymentHistory(tab,root,worker),{message:role+".summary.wait"});
  for(const [column,value,code] of [[1,"0%","traffic"],[0,"deadbeef","versionDrift"]]){
    const altered=structuredClone(grid);
    altered[1][0][column]=value;
    altered[1][0][2]="100%";
    assert.throws(()=>verifyTraffic(role,altered,"abcd0000"),{message:role+".summary."+code});
  }
  for(const [mutate,code] of [[g=>g[1].push(g[1][0]),"rows"],[g=>g[0].pop(),"columns"],
    [g=>g[0][2]="Traffic %","trafficHeader"],[g=>g[0][0]="ID","versionHeader"]]){
    const altered=structuredClone(grid);
    mutate(altered);
    assert.throws(()=>verifyTraffic(role,altered,"abcd0000"),{message:role+".summary."+code});
  }
  reject(text,"time.format.row1",rows.map(([v,d],i)=>[v,i?d:d+"bad"]));
  const hi=role==="core"?"18:53:38":"18:53:36";
  reject(text.replace(times[0],hi),"time.upper.row1",rows.map(([v,d],i)=>[v,i?d:d.replace(times[0],hi)]));
  console.log(role,"passed late summary and 19 rejection cases");
}
