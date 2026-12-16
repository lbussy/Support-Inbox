import { Monitor } from './monitor.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
const event = {marker:'1'.repeat(32),route:'ready',status:200,object:false,cpu:1,wall:3,ok:true};
const denied = {...event,marker:undefined,status:403};
test('rejected traffic consumes headroom without masking missing or repeated traffic',()=>{
  const m = new Monitor();
  m.reserve(event.marker,event.route);
  for(let i=0;i<42;i++) m.observe(denied);
  assert.equal(m.snapshot().missing,1);
  m.observe({...event,object:true});
  m.observe(event);
  assert.deepEqual(m.snapshot(),{total:43,backgroundDenied:42,objects:1,maxCPU:1,missing:0});
  assert.throws(()=>m.observe(event));
  assert.throws(()=>m.snapshot());
});
test('stop on foreign success, object activity, incomplete evidence, or CPU breach',()=>{
  for (const ev of [event,{...denied,object:true},{...denied,ok:false},{...denied,cpu:10},
      {...denied,wall:null},{...denied,status:500}]) assert.throws(()=>new Monitor().observe(ev));
});
test('reserve shutdown and count denied requests against the same ceiling',()=>{
  const m = new Monitor();
  for(let i=0;i<179;i++) m.observe(denied);
  m.reserve(event.marker,'stop');
  assert.equal(m.total,180);
  assert.throws(()=>m.observe(denied));
});
test('wrong method outcome or incorrect route cannot count as the planned denial',()=>{
  for(const ev of [event,{...event,status:403,route:'unit'}]) {
    const m=new Monitor();
    m.reserve(event.marker,'ready',403);
    assert.throws(()=>m.observe(ev));
  }
});

import { supervise } from './monitor.mjs';
test('a marked admission denial halts writes but permits the shutdown attempt',async()=>{
  const endpoint = 'https://example.invalid';
  let calls = 0;
  const {send,trace,snapshot} = supervise(endpoint,async(url,init)=>{
    calls++;
    assert.equal(init.headers['x-inbox-trial'], event.marker);
    return new Response(null,{status:url.endsWith('/stop') ? 200 : 403});
  },()=>event.marker);
  const reject = {outcome:'ok',cpuTime:1,wallTime:1,event:{
    request:{url:endpoint+'/other',headers:{}},response:{status:403}}};
  trace(reject);
  assert.equal(snapshot().backgroundDenied,1);
  await assert.rejects(send(endpoint+'/admit',{}),/admit returned HTTP 403/);
  await assert.rejects(send(endpoint+'/unit',{}));
  await send(endpoint+'/stop',{});
  assert.equal(calls,2);
  assert.throws(snapshot);
});
