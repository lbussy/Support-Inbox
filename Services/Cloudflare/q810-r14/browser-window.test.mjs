import assert from "node:assert/strict";
import {browserWindow} from "./browser-window.mjs";

const start=Date.parse("2026-12-20T22:37:03Z"),account="a".repeat(32);
const root="https://dash.cloudflare.com/"+account+"/";
let current=root+"settings/api-tokens", now=start, calls=0;
const tab={url:async()=>current,goto:async url=>{calls++;current=url},reload:async()=>calls++};
const button={click:async()=>calls++,fill:async()=>calls++,check:async()=>calls++,press:async()=>calls++};
const make=()=>browserWindow(tab,account,start);
const real=Date.now;
Date.now=()=>now;
try {
  const b=make();
  const {form,cleanup,tokens,reload,advance,snapshot}=b;
  await assert.rejects(form(button),/phase/);
  assert.throws(()=>advance("F"),/transition/);
  assert.throws(()=>advance("closed"),/transition/);
  await tokens("C");
  advance("E");
  await assert.rejects(tokens("C"),/phase/);
  await assert.rejects(cleanup(button),/phase/);
  await assert.rejects(b.owner(),/phase/);
  await assert.rejects(form(button,"evaluate"),/method/);
  for(const m of ["click","fill","check","press"]) await form(button,m,"test");
  await assert.rejects(form({click(){throw Error("uncertain")}}),/uncertain/);
  await reload("E");
  const waiting=form(button);
  assert.throws(()=>advance("X"),/busy/);
  await assert.rejects(form(button),/busy/);
  await waiting;
  assert.throws(()=>advance("F"),/grants/);
  advance("X");
  await cleanup(button);
  await reload("X");
  assert.deepEqual(snapshot(),{phase:"X",C:5,E:7,F:0,X:2});
  assert.throws(()=>snapshot().E=0);
  assert.equal(calls,9);
  advance("closed");
  assert.throws(()=>advance("X"),/transition/);
  await assert.rejects(cleanup(button),/phase/);
  for(const [p,limit,minutes] of [["C",76,60],["E",100,120],["X",46,240]]){
    now=start;
    const a=make();
    if(p==="X")a.advance(p);
    if(p==="E")a.advance("E");
    const before=calls;
    for(let i=0;i<limit;i++)await a.reload(p);
    await assert.rejects(a.reload(p),/budget/);
    assert.equal(calls-before,limit);
    now=start+minutes*60000;
    await assert.rejects(a.reload(p),/deadline/);
    if(p!=="X"){a.advance("X");await a.cleanup(button)}
  }
  now=start;
  const c=make();
  await assert.rejects(c.visit("C",root+"../other"),/scope/);
  await assert.rejects(c.visit("C","https://example.com/"),/scope/);
  now--;
  await assert.rejects(c.tokens("C"),/deadline/);
  now=start;
  const d=make();
  d.advance("E");
  const plan={name:"Q810R14-"+start+"-S",role:"scripts",not_before:"2026-12-20T22:37:00Z",expires_on:"2026-12-21T02:36:00Z"};
  const sink=Object.assign(async()=>true,{role:"scripts"});
  current+="/create";
  await assert.rejects(d.issue({...plan,role:"observability"},button,sink),/grant/);
  await assert.rejects(d.issue({...plan,not_before:new Date(now+1000).toISOString()},button,sink),/validity/);
  await assert.rejects(d.issue({...plan,expires_on:plan.not_before},button,sink),/validity/);
  await assert.rejects(d.issue(plan,{click(){throw Error("private")}},sink),/submissionUncertain/);
  await assert.rejects(d.issue(plan,button,sink),/spent/);
  assert.equal(d.snapshot().E,1);
  await assert.rejects(d.control("E",current,button),/scope/);
  const loc={filter(){return this},or(){return this},first(){return this},
    count:async()=>1,waitFor:async()=>{},innerText:async()=>"owner@example.invalid",
    evaluate:async()=>[{headers:["Name","Super admin","Status"],rows:[["owner@example.invalid","Yes","Active"]]}]};
  tab.playwright={getByRole:()=>loc,getByText:()=>loc};
  const ui=make();
  const {evidence,control}=ui;
  assert.equal(await ui.owner(),true);
  await ui.tokens("C");
  for(const key of ["workers","objects","screen","plans","usage","settings","destinations","deployment","domains"])
    await evidence("C",key,account);
  assert.equal(ui.snapshot().C,16);
  ui.advance("E");
  await assert.rejects(evidence("C","workers"),/phase/);
  await evidence("E","objects");
  await control("E",current,button);
  await assert.rejects(control("E",root+"other",button),/scope/);
  await ui.visit("E",root+"workers-and-pages");
  ui.advance("X");
  await assert.rejects(control("E",current,button),/phase/);
  await evidence("X","deployment");
  await control("X",current,button);
  await ui.tokens("X");
  await ui.cleanup(button,"fill","synthetic");
  assert.deepEqual(ui.snapshot(),{phase:"X",C:16,E:3,F:0,X:4});
  const stale=make();
  stale.advance("E");
  current+="/create";
  now=Date.parse(plan.not_before)+240000-1001;
  tab.url=async()=>{now++;return current};
  await assert.rejects(stale.issue(plan,button,sink),/validity/);
  assert.equal(stale.snapshot().E,0);
  console.log("PASS browser phase isolation, stale callbacks, deadlines, four ceilings and uncertain writes");
} finally { Date.now=real }

