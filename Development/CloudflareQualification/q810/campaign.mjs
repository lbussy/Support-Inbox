import {DurableObject} from "cloudflare:workers";
import {factory} from "./fixture.mjs";
import {ops,check,id,repo,valid,within} from "./plan.mjs";
import {exercise} from "./exercise.mjs";
const deny=()=>new Response(null,{status:403});
const encode=s=>new TextEncoder().encode(s);
export default {
 async fetch(req,e){
  try {
   const op=new URL(req.url).pathname.split("/").pop();
   if(!valid(e)||req.url!=="https://"+e.HOST+"/q810/"+op||req.method!=="POST"||
     req.headers.has("Origin")||req.headers.has("transfer-encoding")||
     (req.body!==null && req.headers.get("content-length")!=="0"))return deny();
   if(op!=="stop" && (!within(e)||!(e.PHASE==="E"?op==="probe":Object.hasOwn(ops,op))))return deny();
   const actual=encode(req.headers.get("Authorization")||"");
   const expected=encode("Bearer "+(op==="stop"?e.STOP:e.DRIVER));
   if(actual.length!==expected.length||!crypto.subtle.timingSafeEqual(actual,expected))return deny();
   const result=await e.SCREEN.get(e.SCREEN.idFromName("Q810-r1")).execute(op,e.PHASE);
   if(!result || (op!=="stop"&&!within(e)))return deny();
   return Response.json(result,{headers:{"Cache-Control":"no-store"}});
  } catch {return deny()}
 }
};

export class Screen extends DurableObject {
 pins=new Map();
 active=false;
 constructor(ctx,env){
  super(ctx,env);
  this.sql=ctx.storage.sql;
  this.sql.exec("CREATE TABLE IF NOT EXISTS screen(k TEXT PRIMARY KEY,n INTEGER NOT NULL)");
 }
 get(k){return this.sql.exec("SELECT n FROM screen WHERE k=?",k).toArray()[0]?.n??0}
 add(k,max){
  check(this.get(k)<max);
  this.sql.exec("INSERT INTO screen VALUES(?,1) ON CONFLICT(k) DO UPDATE SET n=n+1",k);
 }
 halt(p){
  this.sql.exec("INSERT OR REPLACE INTO screen VALUES(?,1)",p+"stop");
  this.pins.clear();
 }
 guard(){check(within(this.env)&&!this.get(this.env.PHASE+"stop"))}
 async execute(op,p){
  if(!valid(this.env)||p!==this.env.PHASE)return null;
  if(op==="stop"){this.halt(p);return {stopped:true}}
  try{
   this.guard();
   check(!this.active);
   this.active=true;
   if(p==="E"){
    check(op==="probe"&&!this.get("F"));
    this.add("E",3);
    this.sql.exec("INSERT OR IGNORE INTO screen VALUES('start',?)",Number(this.env.START));
    check(this.get("start")===Number(this.env.START));
    return {probe:true};
   }
   check(this.get("start")===Number(this.env.START)&&this.get("E")&&this.get("Estop")&&Object.keys(ops)[this.get("F")]===op);
   this.add("F",25);
   await this.perform(op);
   this.guard();
   check(this.sql.databaseSize<=1048576);
   return {op,result:ops[op],step:this.get("F"),reads:this.get("reads"),links:this.get("links"),bytes:this.sql.databaseSize};
  }catch{this.halt(p);return null}
  finally{this.active=false}
 }
 async perform(op){
  const e=this.env,paths=[];
  const env={MODE:"beta",ISSUE_MODE:"automatic",PIN_LIMIT:"5",CLIENT_PROTOCOL:"2",
    POLICY_GENERATION:"1",POLICY_EXPIRES:String(Number(e.START)+2*86400000),
    PIN_ADMIN:e.ADMIN,PIN_READER:e.READER,PIN_KEY:e.KEY,
    DROPBOX_APP_KEY:"synthetic",DROPBOX_REFRESH_TOKEN:"fixture"};
  const number=op==="closed"?e.CLOSED:op==="pr"?e.PR:e.OPEN;
  let upstream=0,fault=false;
  const provider=async(url,options)=>{
   try{
    this.guard();upstream++;
    if(url==="https://api.dropboxapi.com/oauth2/token"){
     check(options.method==="POST"&&String(options.body)==="grant_type=refresh_token&client_id=synthetic&refresh_token=fixture");
     return Response.json({access_token:"dummy"});
    }
    if(url==="https://api.dropboxapi.com/2/files/get_temporary_upload_link"){
     check(options.method==="POST"&&options.headers.Authorization==="Bearer dummy");
     const {duration,commit_info:c}=JSON.parse(options.body);
     check(duration===1800&&c.mode==="add"&&c.strict_conflict&&!c.autorename);
     this.add("links",12);paths.push(c.path);
     if(op==="shutdown")env.MODE="disabled";
     if(op==="partial"&&c.path.endsWith(".json"))return new Response(null,{status:503});
     return Response.json({link:"https://content.dropboxapi.com/apitul/dummy-"+paths.length});
    }
    const target=repo+"/issues/"+number;
    check(url===target&&e.PHASE==="F"&&options.redirect==="manual");
    if(op==="outage")return new Response(null,{status:503});
    if(op==="stale")return Response.json({url,repository_url:repo,id:1,number:+number,state:"open"});
    check(["closed","pr","race","repeat"].includes(op));
    this.add("reads",10);
    const res=await fetch(target,{method:"GET",redirect:"manual",cache:"no-store",
     headers:{"User-Agent":"Support-Inbox-Q810",Accept:"application/vnd.github+json"},signal:AbortSignal.timeout(5000)});
    this.guard();
    check(res.status===200&&res.body&&+res.headers.get("content-length")<=524288);
    const reader=res.body.getReader(),data=new Uint8Array(524288);
    let offset=0;
    for(;;){
     const {done,value}=await reader.read();
     if(done)break;
     if(offset+value.length>data.length){await reader.cancel();check(false)}
     data.set(value,offset);offset+=value.length;
    }
    const bytes=data.subarray(0,offset);
    const row=JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(bytes));
    check(row.url===url&&row.repository_url===repo&&row.number===+number&&Number.isSafeInteger(row.id)&&row.id>0&&
     ("pull_request" in row)===(op==="pr")&&(op==="pr"?["open","closed"].includes(row.state):row.state===(op==="closed"?"closed":"open")));
    this.guard();
    return new Response(bytes);
   }catch{fault=true;throw Error("Provider rejected")}
  };
  const {Inbox,handler}=factory(provider);
  const inner=new Inbox(this.ctx,env);
  const proxy={
   automatic:(n,g,t,...args)=>{
    this.guard();
    const r=inner.automatic(n,g,op==="stale"?t-6000:t,...args);
    if(r.status===200)this.add("issue",1);
    return r;
   },
   current:(...args)=>{this.guard();return inner.current(...args)},
   invitation:(input,...args)=>{
    this.guard();
    const r=inner.invitation(input,...args);
    if(input.action==="redeem"&&r.status===200)this.add("pin",5);
    return r;
   }
  };
  env.INBOX={idFromName:n=>n,get:n=>{check(n==="direct-beta");return proxy}};
  const send=async(path,body,key)=>{
   const headers={"Content-Type":"application/json","CF-Connecting-IP":"192.0.2.10"};
   if(key)headers.Authorization="Bearer "+key;
   check(encode(body).length<=512);
   const r=await handler.fetch(new Request("https://support.wsprrypi.net/v1/"+path,{method:"POST",headers,body}),env);
   this.guard();check(!fault);
   if(!r.ok)check(!(await r.clone().text()).includes("https:"));
   return r;
  };
  await exercise(this,op,send,number,env,paths,()=>upstream);
 }
}
