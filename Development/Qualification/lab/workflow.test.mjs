import {test} from "node:test";
import assert from "node:assert/strict";
import {pairing,correlation} from "./workflow.mjs";

test("separate phone proof, owner polling, expiry, cancellation, and replay",()=>{
  let now=0;
  const start=()=>pairing("synthetic-descriptor",()=>now);
  const a=start(), b=start();
  const proof={success:true,hostname:"lab.invalid",action:"intake",cdata:a.binding,at:now};
  assert.equal(a.poll(a.secret),"pending");
  assert.equal(a.poll(a.secret),"refused");
  assert.equal(b.verify(proof),false);
  assert.equal(a.verify(proof),true);
  assert.equal(a.verify(proof),false);
  now+=5000;
  assert.equal(a.poll(a.reference),"refused");
  assert.equal(a.poll(a.secret),"verified");
  assert.equal(a.poll(a.secret),"refused");
  b.cancel(b.secret);
  assert.equal(b.poll(b.secret),"refused");
  const c=start();
  for(let i=0;i<30;i++){assert.equal(c.poll(c.secret),"pending");now+=5000;}
  assert.equal(c.poll(c.secret),"refused");
  const d=start();
  now+=300000;
  assert.equal(d.poll(d.secret),"refused");
});
test("no publication by opening a page, private fallback and bounded observation",()=>{
  const url="https://github.com/WsprryPi/WsprryPi/issues/123";
  const id="AAAA-BBBB-CCCC", text="Support case "+id;
  const c=correlation(id);
  assert.equal(c.review(false,"new"),null);
  assert.equal(new URL(c.review(true,"new").url).searchParams.get("body"),text);
  assert.equal(c.observe(true,null),"pending");
  assert.equal(c.observe(true,{url,text,open:true}),"observed");
  assert.equal(c.observe(true,{url,text,open:false}),"pending");
  assert.equal(c.observe(true,null),"pending");
  assert.equal(c.observe(true,null),"refused");
  assert.equal(c.review(true,"private").state,"private");
  assert.equal(c.notify(true,assert.fail),false);
  assert.throws(()=>correlation(id,"https://example.invalid/issues/123"));
  assert.throws(()=>correlation(id+" extra",url));
  const e=correlation(id,url);
  assert.equal(e.notify(false,assert.fail),false);
  assert.throws(()=>e.notify(true,(target,body)=>{
    assert.equal(target,url); assert.equal(body,text); throw Error("lost response");
  }),/lost response/);
  assert.equal(e.notify(true,assert.fail),false);
  assert.equal(e.observe(true,{url:url+"4",text,open:true}),"pending");
  assert.equal(e.observe(true,{url,text,open:true}),"observed");
});
