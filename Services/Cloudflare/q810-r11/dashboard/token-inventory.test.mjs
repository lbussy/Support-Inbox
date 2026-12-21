import {scan} from "./token-inventory.mjs";
import assert from "node:assert/strict";
const grant="Q810R11-1797799028000-S", other=grant.slice(0,-1)+"O";
const page=(rows,range="Showing 1-"+rows.length+" of "+rows.length)=>({
  ranges:[range],empty:false,clear:[true],busy:false,rows
});
for(const n of [1,2,3,8,19,20,50,100]){
  const rows=Array(n).fill("unrelated");
  assert.equal(scan()(page(rows),false),0);
  for(const i of [0,n-1]){
    const altered=rows.slice();altered[i]=grant;
    assert.throws(()=>scan()(page(altered),false),/conflict/);
    assert.equal(scan([grant])(page(altered),false),0);
  }
}
assert.equal(scan()({...page([]),ranges:[],empty:true},null),0);
assert.equal(scan()(page([],"Showing 0-0 of 0"),false),0);
const base=page(["other"]);
for(const mutation of [{clear:[false]},{clear:[]},{busy:true},{ranges:[]},{rows:[]},
 {rows:[null]},{rows:[""]},{empty:true},{ranges:["Showing 2-2 of 2"]},
 {ranges:["Showing 1-1 of 1","Showing 1-1 of 1"]}]){
  assert.throws(()=>scan()({...base,...mutation},false));
}
for(const name of [grant,other,"prior Q810 R4","q810r10","Ｑ８１０"])assert.throws(()=>scan()(page([name]),false),/conflict/);
assert.throws(()=>scan([grant])(page([grant,grant]),false),/conflict/);
assert.throws(()=>scan([grant])(base,false),/missingGrant/);
assert.throws(()=>scan()(base,true),/pagination/);
const part=page(["other"],"Showing 1-1 of 2");
assert.throws(()=>scan()(part,false),/pagination/);
for(const last of ["other",grant]){
  const read=scan();
  assert.equal(read(part,true),2);
  const finish=()=>read(page([last],"Showing 2–2 of 2"),false);
  if(last===grant)assert.throws(finish,/conflict/);else assert.equal(finish(),0);
}
const read=scan();read(part,true);
assert.throws(()=>read(page(["other"],"Showing 2-2 of 3"),true),/drift/);
assert.equal(scan([grant,other])(page([other,"other",grant]),false),0);
console.log("PASS empty, changing unrelated counts, pagination, conflicts, expected grants, filters and incomplete results");
