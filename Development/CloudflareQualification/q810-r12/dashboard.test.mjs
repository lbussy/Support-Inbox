import assert from "node:assert/strict";
import {identity,verifyMember,visit,urlFor,observe,panel,openEvidence} from "./dashboard.mjs";
import {scan} from "./token-inventory.mjs";
const account="a".repeat(32),email="owner@example.invalid";
assert.equal(identity(email+" · Member since\n"+email+"\nDelete "+email),email);
for(const s of ["",email+" other@example.invalid"])assert.throws(()=>identity(s),/identity/);
const headers=["Status","Super admin","Name"],row=["Active","Yes",email];
assert.ok(verifyMember([{headers,rows:[row,["Active","No","other"]]}],email));
for(const rows of [[],[row,row],[["Active","No",email]], [["Pending","Yes",email]],
 [["Active","Yes","x"+email]], [["Active","Yes","other"],["Active","No",email]]])
 assert.throws(()=>verifyMember([{headers,rows}],email));
assert.throws(()=>verifyMember([{headers:[...headers,"Status"],rows:[row]}],email),/columns/);
let url=urlFor(account,"profile"),charges=0,hops=0,waits=0,dialogs=1,drift=false;
const loc={or(){return this},filter(){return this},first(){return this},async count(){return dialogs},
 async waitFor({state,timeoutMs}){assert.equal(state,"visible");assert.equal(timeoutMs,15000);waits++;if(drift)url+="?drift"}};
const tab={url:async()=>url,goto:async u=>{hops++;url=u},playwright:{getByText(){return loc},getByRole(r){
 assert.ok(["dialog","alertdialog","heading","row","cell"].includes(r));return loc}}};
for(const key of ["profile","members","tokens","workers","objects","screen","plans","usage","settings","destinations","deployment","domains"]){
 const charge=()=>{charges++;return true};
 if(["profile","members","tokens"].includes(key)){
   await visit(tab,account,key,charge,account);
   await panel(tab,account,key,loc);
 }else await openEvidence(tab,account,key,charge,account);
 assert.equal(url,urlFor(account,key,account));
}
assert.equal(hops,12);assert.equal(charges,hops);assert.equal(waits,hops);
await assert.rejects(visit(tab,account,"profile",()=>false),/budget/);
for(const k of ["__proto__","constructor","logs","screen","../domains"])assert.throws(()=>urlFor(account,k));
assert.equal(hops,12);
url=urlFor(account,"tokens");dialogs=2;
await assert.rejects(panel(tab,account,"tokens",loc),/ambiguous/);
dialogs=1;drift=true;
await assert.rejects(panel(tab,account,"tokens",loc),/scope/);
url=urlFor(account,"usage");
await assert.rejects(observe(tab,account,"usage",{filter(){throw Error(email)}}),{message:"dashboard.usage.loading"});
assert.equal(scan()({ranges:["Showing 1—1 of 1"],rows:["unrelated"],clear:[true]},false),0);
console.log("PASS 12 scoped routes, no main landmark, budget, owner, ambiguity, drift and safe timeout");
import {inventory} from "./token-inventory.mjs";
drift=false;
url=urlFor(account,"tokens");
const visible={getBoundingClientRect:()=>({width:10,height:10})};
const input={...visible,value:"",getAttribute:()=>"Search..."};
let labels=["Value","Name"],name="unrelated",text="Showing 1-1 of 1";
const rowNode={...visible,closest:()=>({querySelectorAll:()=>labels.map(innerText=>({innerText}))}),
 get cells(){return [{...visible,get innerText(){throw Error("value accessed")}},{...visible,innerText:name}]}};
const dom={get innerText(){return text},querySelector:()=>null,
 querySelectorAll:q=>q==="input"?[input]:q==="tbody tr"?[rowNode]:[]};
Object.assign(loc,{evaluate:async f=>f(dom),getByRole:()=>loc,isEnabled:async()=>false});
assert.equal(await inventory(tab,account),true);
name="Q810R12-1797800400000-S";
await assert.rejects(inventory(tab,account),/conflict/);
name="other";input.value="hidden filter";
await assert.rejects(inventory(tab,account),/filter/);
input.value="";labels=["Value","Name","Token name"];
await assert.rejects(inventory(tab,account),/name/);
labels=["Value","Name"];text="Showing 1-1 of 2";
await assert.rejects(inventory(tab,account),/pagination/);
url=urlFor("b".repeat(32),"profile");
await assert.rejects(visit(tab,account,"members",()=>true),/scope/);
assert.equal(hops,12);
console.log("PASS actual inventory callback, reordered headers, no value access, conflicts, incomplete page and wrong account");
