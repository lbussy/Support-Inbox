// Gate C only. No request, timer or campaign start on import.
import {createSocket} from "node:dgram";
import {randomBytes} from "node:crypto";

const limit=1000;
const fixtures=[[477,"open"],[493,"closed"],[489,"pr"]];
const root="https://api.github.com/repos/WsprryPi/WsprryPi/issues/";
const failures=new WeakMap();
function failure(code) {
  const error=Error("Gate C stopped");
  failures.set(error,code);
  return error;
}
function check(ok,code) {
  if(!ok)throw failure(code);
}

// One connected SNTP exchange. Never set the system clock. The random
// transmit field binds the reply to this request, not to a trusted signer.
export function reference(request, socketFactory, timeout=5000) {
  return new Promise((resolve,reject)=>{
    check(Buffer.isBuffer(request)&&request.length===48&&request[0]===0x23&&
      request.subarray(1,40).every(v=>v===0),"clock.request");
    const cutoff=performance.now()+timeout;
    const socket=socketFactory("udp4");
    let done=false, sent=false;
    function finish(error,data) {
      if(done)return;
      done=true;
      clearTimeout(timer);
      try {socket.close()} catch {}
      if(error)reject(error);
      else resolve(data);
    }
    function expire() {
      finish(failure("clock.timeout"))
    }
    const timer=setTimeout(expire,timeout);
    socket.once("error",finish);
    socket.once("message",data=>sent?finish(null,data):finish(Error("early")));
    try {
      socket.connect(123,"time.cloudflare.com",()=>{
        if(done||sent)return;
        if(performance.now()>=cutoff)return expire();
        sent=true;
        try {socket.send(request,error=>{if(error)finish(error)})}
        catch(error){finish(error)}
      });
    } catch(error){finish(error)}
  });
}

// Era zero is sufficient for this dated qualification. Round the fixed-point
// timestamps outwards, preserving sub-millisecond order with integer arithmetic.
export function bounds(sent,received,packet,nonce) {
  check(Number.isSafeInteger(sent)&&Number.isSafeInteger(received)&&
    sent>=0&&received>=sent&&received<2085978496000,"clock.order");
  check(Buffer.isBuffer(packet)&&packet.length===48,"clock.size");
  check(packet[0]===0x24,"clock.mode");
  check(packet[1]>=1&&packet[1]<=15,"clock.stratum");
  check(Buffer.isBuffer(nonce)&&nonce.length===8&&packet.subarray(24,32).equals(nonce),"clock.origin");
  const precision=packet.readInt8(3);
  check(precision<0,"clock.precision");
  const ref=packet.readBigUInt64BE(16),rx=packet.readBigUInt64BE(32),tx=packet.readBigUInt64BE(40);
  check(ref>0n&&rx>0n&&tx>0n,"clock.missing");
  check(rx<=tx&&ref<=tx,"clock.sequence");
  const unit=1n<<32n;
  const floor=t=>Number(t*1000n/unit)-2208988800000;
  const ceil=t=>Number((t*1000n+unit-1n)/unit)-2208988800000;
  // Add a conservative allowance for reference ageing (15 microseconds/s).
  const ageMs=ceil(tx)-floor(ref);
  const uncertainty=Math.ceil(ageMs*0.000015+1000*(2**precision+
    (Math.abs(packet.readInt32BE(4))/2+packet.readUInt32BE(8))/65536));
  // The server received after local send and transmitted before local
  // receipt. Do not assume equal forward and reverse path delays.
  const low=sent-ceil(rx)-uncertainty;
  const high=received+1-floor(tx)+uncertainty;
  check(low<=high,"clock.processing");
  return {low,high,uncertainty};
}
export function verdict({low,high}) {
  check(Number.isSafeInteger(low)&&Number.isSafeInteger(high)&&low<=high,"clock.bounds");
  if(low>limit||high< -limit)return "clock.outside";
  return low>= -limit&&high<=limit?"pass":"clock.uncertain";
}

// Pass the frozen start, never a newly constructed substitute. The caller
// reserves one clock exchange, all three reads and their bytes before invoking this once.
export async function verifyFixtures(start,{send,wall,mono,exchange}) {
  let step=0, stage="clock.start", last, origin, response;
  const evidence=[];
  const tick=()=>{
    const m=mono(), w=wall();
    check(Number.isSafeInteger(w)&&Number.isFinite(m),"clock.sample");
    if(!origin)origin={w,m};
    if(last) {
      check(w>=last.w&&m>=last.m,"clock.rollback");
      check(Math.abs((w-origin.w)-(m-origin.m))<=2,"clock.jump");
    }
    last={w,m};
    check(w>=start&&w-start<3600000,"clock.deadline");
    return w;
  };
  try {
    check(Number.isSafeInteger(start)&&start>1797792113000,"clock.start");
    stage="clock.transport";
    const request=Buffer.alloc(48),nonce=randomBytes(8);
    request[0]=0x23;
    nonce.copy(request,40);
    const before=tick();
    check(before+5000<start+3600000,"clock.deadline");
    const packet=await exchange(request);
    const after=tick();
    check(after-before<5000,"clock.timeout");
    const interval=bounds(before,after,packet,nonce);
    evidence.push({elapsed:after-before,...interval});
    const result=verdict(interval);
    check(result==="pass",result);
    for(const [number,kind] of fixtures) {
      step++;
      const url=root+number;
      const options={method:"GET",redirect:"manual",cache:"no-store",
        headers:{"User-Agent":"Support-Inbox-Q810",Accept:"application/vnd.github+json",
          "Cache-Control":"no-cache, no-store"},signal:AbortSignal.timeout(10000)};
      stage="fixture.transport";
      const sent=tick();
      check(sent+10000<start+3600000,"clock.deadline");
      response=await send(url,options);
      const received=tick();
      check(response.status===200,"fixture.http");
      check(!response.redirected&&response.url===url,"fixture.origin");
      const age=response.headers.get("age");
      check(age===null,"fixture.age");
      evidence.push({number,kind,elapsed:received-sent});
      stage="fixture.body";
      const reader=response.body.getReader(), buf=new Uint8Array(98304);
      let size=0;
      try {
        for(;;) {
          const {done,value}=await reader.read();
          if(done)break;
          check(size+value.byteLength<=buf.length,"fixture.size");
          buf.set(value,size);
          size+=value.byteLength;
        }
      } finally { reader.releaseLock() }
      tick();
      stage="fixture.json";
      const item=JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(buf.subarray(0,size)));
      check(item?.url===url&&item.number===number,"fixture.identity");
      check(kind==="pr"?item.pull_request?.url===root.replace("/issues/","/pulls/")+number&&
        ["open","closed"].includes(item.state):!Object.hasOwn(item,"pull_request")&&item.state===kind,"fixture.state");
      evidence.at(-1).bytes=size;
      response=undefined;
    }
    tick();
    return {ok:true,evidence};
  } catch(error) {
    try {await response?.body?.cancel()} catch {}
    return {ok:false,step,code:failures.get(error)??stage,evidence};
  }
}

let attempted=false;
export function gateC(start,approvedReference) {
  if(approvedReference!=="time.cloudflare.com:123/udp")
    return Promise.resolve({ok:false,step:0,code:"clock.authority",evidence:[]});
  if(attempted)return Promise.resolve({ok:false,step:0,code:"clock.replay",evidence:[]});
  attempted=true;
  return verifyFixtures(start,{send:globalThis.fetch,wall:Date.now,
    mono:()=>performance.now(),exchange:request=>reference(request,createSocket)});
}
