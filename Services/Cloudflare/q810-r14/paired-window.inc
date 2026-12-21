
// Exercise the actual browser entry point against the paired DOM fixtures.
import {browserWindow} from "./browser-window.mjs";
for(const kind of ["dialog","alertdialog"])for(const mode of ["direct","paged","denyDone","denyNext"]){
  for(const target of [0,1]){
    now=start+5000;
    const s=setup(), w=browserWindow(s.tab,account,start);
    const {issue,reconcile,form,snapshot}=w;
    s.page=0;s.pages=[["other"],["other2"]];
    await reconcile("C");
    assert.equal(snapshot().C,5);
    w.advance("E");
    const nop={click:async()=>{}};
    for(let i=0;i<=target;i++){
      s.location=url+"/create";
      s.boxes=[mode==="direct"?box(kind,names[i]+"\n"+fixture(i,kind).innerText):fixture(i,kind)];
      s.pages=[["other"],names.slice(0,i+1)];
      const plan={role:roles[i],name:names[i],not_before:new Date(Math.floor(now/60000)*60000).toISOString().replace(".000Z","Z"),
        expires_on:new Date((Math.floor(start/60000)+239)*60000).toISOString().replace(".000Z","Z")};
      const sink=Object.assign(async v=>{assert.equal(v,values[i]);s.calls++;return true},{role:roles[i]});
      const button={click:async()=>{s.location=url}};
      const deny=i===target&&mode.startsWith("deny");
      if(deny)while(snapshot().E<(mode==="denyDone"?99:98))await form(nop);
      const before=snapshot().E;
      const result=await issue(plan,button,sink);
      assert.equal(result.ok,!deny,mode+" "+i+" "+result.code);
      assert.equal(s.calls,i+Number(!deny));
      assert.equal(snapshot().C,5);
      assert.equal(snapshot().E,deny?100:before+(mode==="direct"?1:3));
      if(deny){
        assert.equal(result.code,"handoff.budget");
        await assert.rejects(issue(plan,button,sink),/spent/);
      }
    }
    if(target===1&&!mode.startsWith("deny")){
      w.advance("F");
      await assert.rejects(form(nop),/phase/);
      s.page=0;
      await reconcile("F",names);
      assert.equal(snapshot().F,1);
      for(let k=1;k<40;k++){
        s.page=0;
        await reconcile("F",names);
      }
      s.page=0;
      await assert.rejects(reconcile("F",names),/budget/);
      now=start+210*60000;
      await assert.rejects(reconcile("F",names),/deadline/);
    }else assert.throws(()=>w.advance("F"),/grants/);
    w.advance("X");
    s.pages=[["other"],["other2"]];s.page=0;
    await reconcile("X");
    assert.equal(snapshot().X,1);
  }
}
console.log("PASS both roles through shared C/E/X ledger, paired overlays, Done and Next failures");

