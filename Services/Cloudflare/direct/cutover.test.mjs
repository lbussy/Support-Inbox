// Fault the exact Worker source across awaits. Only substitute the runtime
// base class. workerd covers real bindings separately in this same launcher.
import assert from "node:assert/strict";
import {readFileSync,writeFileSync} from "node:fs";
import {DatabaseSync} from "node:sqlite";

const source = readFileSync("src/direct.mjs","utf8");
writeFileSync("src/probe.mjs",source.replace('import { DurableObject } from "cloudflare:workers";',
  'class DurableObject { constructor(ctx,env) { this.ctx=ctx; this.env=env; } }'),{flag:"wx"});
const {default:worker,Inbox} = await import("../src/probe.mjs");
const file = "sqlite/cutover.sqlite";
let db = new DatabaseSync(file);
const storage = {
  sql:{exec(q,...args) {
    const rows = db.prepare(q).all(...args);
    return {toArray:()=>rows};
  }},
  transactionSync(fn) {
    db.exec("BEGIN");
    try { const answer=fn(); db.exec("COMMIT"); return answer; }
    catch (error) { db.exec("ROLLBACK"); throw error; }
  },
};
const env = {MODE:"beta",ISSUE_MODE:"automatic",CLIENT_PROTOCOL:"2",POLICY_GENERATION:"7",
  POLICY_EXPIRES:"4102444799000",PIN_ADMIN:"1".repeat(64),PIN_READER:"2".repeat(64),
  PIN_KEY:"3".repeat(64),DROPBOX_APP_KEY:"fixture",DROPBOX_REFRESH_TOKEN:"synthetic",
  INBOX:{idFromName:n=>n,get:()=>object}};
let object = new Inbox({storage},env);
let fault, lookups=0, tokens=0, links=0;
const repo = "https://api.github.com/repos/WsprryPi/WsprryPi";
const request = number => worker.fetch(new Request("https://support.wsprrypi.net/v1/issues/"+number+"/uploads",
  {method:"POST",headers:{"content-type":"application/json"},body:'{"client_protocol":2}'}),env);
globalThis.fetch = async (url,options) => {
  if (url.startsWith(repo+"/issues/")) {
    lookups++;
    if (fault==="timeout") throw new Error("Synthetic outage");
    if (fault==="lookup") env.MODE="disabled";
    const number=Number(url.split("/").pop());
    return Response.json({url,number,repository_url:repo,id:number,state:"open"});
  }
  if (url==="https://api.dropboxapi.com/oauth2/token") {
    tokens++;
    if (fault==="writer") env.MODE="disabled";
    return Response.json({access_token:"fixture"});
  }
  if (url!=="https://api.dropboxapi.com/2/files/get_temporary_upload_link") throw new Error("Unexpected URL");
  links++;
  if (fault==="links") env.MODE="disabled";
  if (fault==="partial" && JSON.parse(options.body).commit_info.path.endsWith(".json"))
    return new Response(null,{status:503});
  return Response.json({link:"https://content.dropboxapi.com/apitul/"+links});
};
for (const [n,stage,count] of [[1,"timeout",0],[2,"lookup",0],[3,"writer",0],[4,"links",2],[5,"partial",4]]) {
  fault=stage;
  env.MODE="beta";
  const response=await request(n);
  assert.equal(response.status,503);
  assert(!((await response.text()).includes("https:")));
  assert.equal(links,count);
}
assert.equal(tokens,3);
db.close();
db=new DatabaseSync(file);
object=new Inbox({storage},env);
fault=null;
env.MODE="beta";
for (const n of [3,4,5]) assert.equal((await request(n)).status,429);
for (const n of [1,2]) assert.equal((await request(n)).status,200);
assert.equal(db.prepare("SELECT count(*) n FROM grants").get().n,5);
const previous=lookups;
env.ISSUE_MODE="closed";
assert.equal((await request(6)).status,403);
assert.equal(lookups,previous);
assert(object.enabled("pin",7));
env.PINS_DISABLED="1";
assert(!object.enabled("pin",7));
env.ISSUE_MODE="automatic";
assert(object.enabled("automatic",7));
db.exec("CREATE TRIGGER fault BEFORE INSERT ON grants BEGIN SELECT RAISE(ABORT,'fault'); END");
assert.equal((await request(7)).status,503);
db.exec("DROP TRIGGER fault");
assert.equal((await request(7)).status,200);
db.close();
console.log("Independent stops, interrupted grants, SQL rollback and durable restart passed");
