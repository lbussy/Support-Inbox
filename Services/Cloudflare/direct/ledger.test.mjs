// Exercise the exact SQL transitions with a deterministic clock and a real
// database reopen. workerd separately exercises the serialized RPC boundary.
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { configured, currentGrant, operation, reserve, transition } from "../src/invitations.mjs";

const file = "sqlite/invitation-test.sqlite";
let db = new DatabaseSync(file);
const sql = {exec(query, ...args) {
  const rows = db.prepare(query).all(...args);
  return {toArray: () => rows};
}};
const settings = {CLIENT_PROTOCOL:"2", POLICY_GENERATION:"7", POLICY_EXPIRES:"12345", PIN_ADMIN:"a".repeat(64), PIN_READER:"b".repeat(64),
  PIN_KEY:"c".repeat(64)};
assert(configured(settings));
for (const invalid of [{CLIENT_PROTOCOL:"1"},{CLIENT_PROTOCOL:undefined},{PIN_READER:settings.PIN_ADMIN},
  {POLICY_GENERATION:"0"}]) {
  assert(!configured({...settings,...invalid}));
}

const id = crypto.randomUUID();
const valid = {pin:"000001",case_id:"0123-ABCD-4567",artifact_id:"a".repeat(32)};
const parse = data => operation(new Request("https://support.wsprrypi.net/v1/invitations/redeem",
  {method:"POST",headers:{"CF-Connecting-IP":"192.0.2.1","Content-Type":"application/json"},
   body:JSON.stringify(data)}),settings,"redeem");
const op = await parse(valid);
assert(op.verifier && !("pin" in op));
for (const change of [{pin:1},{pin:"１２３４５６"},{pin:"000001 "},{case_id:"IIII-LLLL-UUUU"},
  {artifact_id:"a".repeat(31)},{extra:true}]) assert.equal(await parse({...valid,...change}),undefined);
let now = Date.UTC(2026,11,16,23,55);
const policyEnd = Date.parse("2099-12-31T23:59:59Z");
const day = 86_400_000;
const run = op => transition(sql,op,now,7,policyEnd);
const create = {action:"create",id,verifier:op.verifier};
db.exec("CREATE TABLE counts (name TEXT PRIMARY KEY, used INTEGER NOT NULL); INSERT INTO counts VALUES ('reserved:pairs',7),('day:2026-12-16',2)");
assert.equal(run(create).status,201);
assert(reserve(sql,"123",1));
assert(!reserve(sql,"123",1));
db.close();
db = new DatabaseSync(file);
now += day-1;
assert.equal(run({action:"status",id}).data.state,"active");
now++;
assert.equal(run(op).status,403);
assert.equal(run({action:"status",id}).data.state,"expired");
assert.equal(run({...create,id:crypto.randomUUID()}).status,409);
const next = await parse({...valid,pin:"002000"});
const nextID = crypto.randomUUID();
assert.equal(run({...create,id:nextID,verifier:next.verifier}).status,201);
assert(!reserve(sql,"123",1));
const issued = now;
now += day-1;
const consumed = run(next);
assert.equal(consumed.status,200);
assert.equal(consumed.expires,issued+day);
assert(currentGrant(sql,7,consumed.expires,consumed.expires-1));
assert(!currentGrant(sql,7,consumed.expires,consumed.expires));
db.close();
db = new DatabaseSync(file);
assert.equal(run(next).status,403);
assert.equal(run({action:"revoke",id:nextID}).data.state,"consumed");
assert.equal(db.prepare("SELECT used FROM counts WHERE name='reserved:pairs'").get().used,7);
assert.equal(db.prepare("SELECT used FROM counts WHERE name='day:2026-12-16'").get().used,2);
for (let n=0;n<10;n++) {
  const fresh = {...create,id:crypto.randomUUID(),verifier:crypto.randomUUID()};
  assert.equal(run(fresh).status,201);
  assert.equal(run({action:"revoke",id:fresh.id}).data.state,"revoked");
}
assert(!reserve(sql,"123",1));
assert(reserve(sql,"124",1));
assert.equal(db.prepare("SELECT used FROM counts WHERE name='reserved:pairs'").get().used,7);
db.close();
console.log("Invitation protocol, expiry, legacy counter preservation, restart and rollover passed");

// A pre-upgrade PIN must keep its stored 30-minute deadline after a restart.
const legacyFile = "sqlite/legacy-invitation.sqlite";
db = new DatabaseSync(legacyFile);
assert.equal(run(create).status,201);
const legacyExpiry = now + 1_800_000;
db.prepare("UPDATE invitations SET expires=? WHERE id=?").run(legacyExpiry,id);
db.close();
db = new DatabaseSync(legacyFile);
now = legacyExpiry-1;
assert.equal(run({action:"status",id}).data.expires,legacyExpiry);
now++;
assert.equal(run(op).status,403);
assert.equal(run({action:"status",id}).data.state,"expired");
db.close();

// The guess limiter has its own rolling window independent of the PIN.
db = new DatabaseSync(":memory:");
assert.equal(transition(sql,create,now,7,now+day-1).status,403);
assert.equal(transition(sql,create,now,7,now+day).data.expires,now+day);
for (let i=0;i<5;i++) assert.equal(run(next).status,403);
now += 1_799_999;
assert.equal(run(op).status,429);
now++;
assert.equal(run(op).status,200);
assert.equal(run(op).status,403);
db.close();

import {generateKeyPairSync, sign} from "node:crypto";
import {policyBindings} from "./policy.mjs";
now = Date.UTC(2026,11,17,1);
const {privateKey,publicKey} = generateKeyPairSync("ed25519");
const trust = {publicKey,keyID:"wsprrypi-intake-2026-01",bundleID:"wsprrypi-bundle-2026-01",
  mode:"beta",baseline:"4.0.0-rc.2.2-devel"};
const json = value => Buffer.from(JSON.stringify(value,null,2)+"\n");
const policy = {schema_version:1, project_id:"wsprrypi",generation:7, published_at:"2026-12-17T00:00:00Z",
  expires_at:"2026-12-17T10:00:00Z",status:"active",minimum_client_protocol:2,
  minimum_upload_version:trust.baseline,release_url:"https://github.com/WsprryPi/WsprryPi/releases",
  issue_upload_origin:"https://support.wsprrypi.net",user_message:null,bundle_encryption_key_id:trust.bundleID};
const envelope = bytes => json({schema_version:1,algorithm:"Ed25519",key_id:trust.keyID,
  signature:sign(null,bytes,privateKey).toString("base64url")});
const check = (item, keys=trust) => policyBindings(json(item),envelope(json(item)),keys,now,6);
assert.equal(check(policy).POLICY_GENERATION,"7");
const far = {...policy,expires_at:"2099-12-31T23:59:59Z"};
const verifyAt = t => policyBindings(json(far),envelope(json(far)),trust,t,6);
assert.equal(verifyAt(now).POLICY_EXPIRES,"4102444799000");
assert(configured({...settings,...verifyAt(policyEnd-1)}));
assert.throws(()=>verifyAt(policyEnd));
for (const invalid of [1,3,null,"2",true,undefined,0,-1]) {
  assert.throws(()=>check({...policy,minimum_client_protocol:invalid}));
}
for (const change of [{request_url:null},{generation:6},{project_id:"qrssmac"},{issue_upload_origin:"https://other.invalid"},
  {expires_at:policy.published_at},{minimum_upload_version:"4.0.0-rc.3.gatej.1"}]) {
  assert.throws(()=>check({...policy,...change}));
}
assert.throws(()=>policyBindings(json({...policy,generation:8}),envelope(json(policy)),trust,now,6));
const recovery = {...policy,generation:8,status:"disabled",minimum_client_protocol:1,issue_upload_origin:undefined};
const recoverAfter = previous => policyBindings(json(recovery),envelope(json(recovery)),
  {...trust,mode:"disabled"},now,previous);
assert.equal(recoverAfter(far.generation).MODE,"disabled");
assert.throws(()=>recoverAfter(recovery.generation));
db = new DatabaseSync(":memory:");
assert.equal(run(create).status,201);
assert.equal(transition(sql,{action:"status",id},now,8,now+1000).data.state,"revoked");
assert.equal(run(op).status,403);
assert(!currentGrant(sql,7,now+1000,now));
assert(currentGrant(sql,8,now+1000,now));
assert.equal(transition(sql,op,now,8,now).status,403);
db.close();
console.log("Signed protocol 2, disabled recovery, expiry and rollback checks passed");

import { chargeIssue, manualCharge } from "../src/invitations.mjs";
const old = new DatabaseSync(":memory:");
const ledger = {exec(q,...args){const rows=old.prepare(q).all(...args); return {toArray:()=>rows}}};
old.exec("CREATE TABLE counts(name TEXT PRIMARY KEY, used INTEGER); INSERT INTO counts VALUES('issue:1',2)");
const charge = (number, github, time=now, generation=9) =>
  chargeIssue(ledger,number,github,time,generation,policyEnd,now).status;
assert.equal(charge("1","10"),429);
assert.equal(charge("9","10"),429);
old.exec("INSERT INTO counts VALUES('issue:8',NULL),('issue:7',-1)");
assert.equal(charge("8","18"),429);
assert.equal(charge("7","17"),429);
assert.equal(old.prepare("SELECT used FROM counts WHERE name='issue:1'").get().used,2);
assert.equal(charge("2","11",now-5001),503);
assert.equal(charge("2","11"),200);
assert.equal(charge("3","11"),429);
assert.equal(charge("2","12",now,10),429);
assert.equal(charge("4","13"),503);
assert.equal(old.prepare("SELECT count(*) n FROM grants").get().n,1);
assert.equal(manualCharge(ledger,"2",9,now,"ignored"),false);
assert.equal(manualCharge(ledger,"5",9,now,"ignored"),false);
old.close();
