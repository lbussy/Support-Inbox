// Node runs in a separate network-denied sandbox, even during delivery.
// Keep all wire traffic on private pipes. Never emit errors containing inputs.
import {DatabaseSync} from "node:sqlite";
import {randomBytes, timingSafeEqual} from "node:crypto";
import {createInterface} from "node:readline";
import {readFileSync, writeFileSync} from "node:fs";
import check from "node:assert/strict";

const lines=createInterface({input:process.stdin})[Symbol.asyncIterator]();
const send=value=>process.stdout.write(JSON.stringify(value)+"\n");
async function receive(){return JSON.parse((await lines.next()).value)}
const root="/_Qualification/Incoming/";
const repo="https://api.github.com/repos/WsprryPi/WsprryPi";
const secret=()=>randomBytes(32).toString("hex");
const db=new DatabaseSync("ledger.sqlite");
const storage={
  sql:{exec(query,...args){const rows=db.prepare(query).all(...args);return {toArray:()=>rows}}},
  transactionSync(fn){
    db.exec("BEGIN IMMEDIATE");
    try{const result=fn();db.exec("COMMIT");return result}
    catch{db.exec("ROLLBACK");throw Error()}
  }
};
const env={MODE:"beta",ISSUE_MODE:"automatic",PIN_LIMIT:"5",CLIENT_PROTOCOL:"2",
  POLICY_GENERATION:"1",POLICY_EXPIRES:String(Date.now()+2*86400000),
  PIN_ADMIN:secret(),PIN_READER:secret(),PIN_KEY:secret(),
  DROPBOX_APP_KEY:"unused",DROPBOX_REFRESH_TOKEN:"unused"};
let requested=[],github;
async function provider(url,options){
  check.equal(options.redirect,"manual");
  if(url===repo+"/issues/477"){
    check(!github && options.cache==="no-store");
    send({lookup:477});
    const data=await receive();
    github=String(data.id);
    return Response.json(data);
  }
  check.equal(url,"https://api.dropboxapi.com/2/files/get_temporary_upload_link");
  check.equal(options.method,"POST");
  const spec=JSON.parse(options.body);
  const path=spec.commit_info.path;
  check.deepEqual(spec,{duration:1800,commit_info:{path,mode:"add",autorename:false,strict_conflict:true}});
  check(path.startsWith(root)&&requested.length<2);
  requested.push(path);
  // Resolve the two local slots to real capabilities only after verifying
  // the committed grant, before returning the response to the uploader.
  return Response.json({link:"https://content.dropboxapi.com/apitul/slot"+requested.length});
}
async function run(){
  crypto.subtle.timingSafeEqual=timingSafeEqual;
  let code=readFileSync("direct.mjs","utf8");
  code=code.replace('import { DurableObject } from "cloudflare:workers";',
    'class DurableObject {constructor(ctx,env){this.ctx=ctx;this.env=env}}')
    .replace(/async function writer\(env\) \{[\s\S]*?\n\}/,'async function writer(){return "local"}')
    .replace('test ? "/_Qualification/Incoming/" : "/Incoming/"','"/_Qualification/Incoming/"');
  check(!code.includes('"/Incoming/"')&&!code.includes('grant_type:'));
  writeFileSync("local.mjs",code,{flag:"wx"});
  globalThis.fetch=provider;
  const {Inbox,default:issuer}=await import("./local.mjs");
  const inbox=new Inbox({storage},env);
  env.INBOX={idFromName:n=>n,get(n){check.equal(n,"direct-beta");return inbox}};
  async function post(path,body,status,admin=false){
    const headers={"Content-Type":"application/json","CF-Connecting-IP":"192.0.2.1"};
    if(admin)headers.Authorization="Bearer "+env.PIN_ADMIN;
    const r=await issuer.fetch(new Request("https://support.wsprrypi.net"+path,{method:"POST",headers,body}),env);
    check.equal(r.status,status);
    return r.json();
  }
  for(const kind of ["issue","followup","direct"]){
    const input=await receive();
    check.equal(input.kind,kind);
    const issue=kind==="issue";
    let id=null;
    if(!issue){
      id=crypto.randomUUID();
      const result=await post("/v1/invitations/create",JSON.stringify({id}),201,true);
      check.equal(result.id,id);
      send({pin:result.pin});
    }
    const {target,body}=await receive();
    check.equal(target,issue?"/v1/issues/477/uploads":"/v1/invitations/redeem");
    requested=[];
    const links=await post(target,body,200);
    const row=db.prepare("SELECT * FROM grants ORDER BY rowid DESC LIMIT 1").get();
    check.equal(row.invitation,id);
    check.equal(row.github,issue?github:null);
    if(!issue){
      const record=db.prepare("SELECT * FROM invitations WHERE id=?").get(id);
      check(record.state==="consumed"&&record.case_id===input.caseID&&record.artifact_id===input.artifact);
      check.equal(row.stem,"anonymous-"+record.stem);
    }
    for(const [role,suffix] of [["bundle",".tar.gz.age"],["receipt",".receipt.json"]]){
      const index=requested.indexOf(root+row.stem+suffix);
      check(index>=0&&links[role]==="https://content.dropboxapi.com/apitul/slot"+(index+1));
    }
    send({stem:row.stem});
    check.deepEqual(await receive(),{verified:true});
  }
  check.equal(db.prepare("SELECT count(*) n FROM grants").get().n,3);
  db.close();
  send({complete:true});
}
run().catch(()=>process.exit(1));
