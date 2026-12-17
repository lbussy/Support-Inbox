// WsprryPi controlled beta. The SQL adapter runs each transition synchronously
// in the same transaction and namespace as the original issue counters.
export const pairBytes = 25 * 1024 * 1024 + 16384;
const pinLifetimeMs = 24 * 60 * 60 * 1000;
const attemptWindowMs = 30 * 60 * 1000;
const one = (sql, query, ...args) => sql.exec(query, ...args).toArray()[0];
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/;
const secret = /^[a-f0-9]{64}$/;
const encoder = new TextEncoder();

export function generatePIN() {
  // Reject the partial final range rather than biasing low digits.
  for (let n = 0; n < 8; n++) {
    const value = crypto.getRandomValues(new Uint32Array(1))[0];
    if (value < 4294000000) return String(value % 1000000).padStart(6, "0");
  }
  throw new Error("Entropy unavailable");
}

async function keyed(key, domain, value) {
  const material = await crypto.subtle.importKey("raw", encoder.encode(key),
    {name:"HMAC", hash:"SHA-256"}, false, ["sign"]);
  const digest = await crypto.subtle.sign("HMAC", material, encoder.encode(domain + ":" + value));
  return Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, "0")).join("");
}

export function configured(env) {
  return env.CLIENT_PROTOCOL === "2" &&
    [env.POLICY_GENERATION,env.POLICY_EXPIRES].every(
      value => /^[1-9][0-9]*$/.test(value) && Number.isSafeInteger(Number(value))) && [env.PIN_KEY, env.PIN_ADMIN, env.PIN_READER].every(
    x => typeof x === "string" && secret.test(x)) && new Set([env.PIN_KEY, env.PIN_ADMIN, env.PIN_READER]).size === 3 &&
    Number.isSafeInteger(Number(env.PAIR_BUDGET_BYTES)) &&
    Number(env.PAIR_BUDGET_BYTES) >= pairBytes && Number(env.PAIR_BUDGET_BYTES) <= 200 * 1024 * 1024;
}

// The wire format is a flat object of ASCII strings. Never let JSON.parse
// silently select the last occurrence of a duplicated field.
async function body(request) {
  if (!/^application\/json(?:;\s*charset=utf-8)?$/i.test(request.headers.get("content-type")) ||
      !request.body || request.headers.has("content-encoding")) return;
  const reader = request.body.getReader();
  const bytes = new Uint8Array(512);
  let size = 0;
  for (;;) {
    const {value, done} = await reader.read();
    if (done) break;
    if (size + value.length > bytes.length) { await reader.cancel(); return; }
    bytes.set(value, size);
    size += value.length;
  }
  const raw = new TextDecoder("utf-8", {ignoreBOM:true}).decode(bytes.subarray(0, size));
  if (/[^\t\n\r -~]/.test(raw)) return;
  if (!/^\s*\{\s*"[a-z_]+"\s*:\s*"[a-zA-Z0-9-]+"(?:\s*,\s*"[a-z_]+"\s*:\s*"[a-zA-Z0-9-]+")*\s*\}\s*$/.test(raw)) return;
  const data = JSON.parse(raw);
  if (Object.keys(data).length === raw.split(",").length) return data;
}

export async function operation(request, env, action) {
  if (action !== "redeem") {
    const value = request.headers.get("Authorization") || "";
    const expected = encoder.encode("Bearer " + (action === "status" ? env.PIN_READER : env.PIN_ADMIN));
    const actual = encoder.encode(value);
    if (actual.length !== expected.length || !crypto.subtle.timingSafeEqual(actual, expected)) return;
  }
  const data = await body(request);
  if (!data) return;
  const keys = Object.keys(data).sort().join(",");
  if (action === "redeem") {
    const source = request.headers.get("CF-Connecting-IP");
    if (!source || source.length > 64 || keys !== "artifact_id,case_id,pin" ||
        !/^\d{6}$/.test(data.pin) || !/^[0-9a-f]{32}$/.test(data.artifact_id) ||
        !/^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}$/.test(data.case_id)) return;
    return {action, caseID:data.case_id, artifact:data.artifact_id,
      source:await keyed(env.PIN_KEY,"source",source), verifier:await keyed(env.PIN_KEY,"pin",data.pin)};
  }
  if (keys === "stem" && action === "status" && uuid.test(data.stem)) return {action,stem:data.stem};
  if (keys !== "id" || !uuid.test(data.id)) return;
  if (action !== "create") return {action, id:data.id};
  const pin = generatePIN();
  return {action, id:data.id, verifier:await keyed(env.PIN_KEY,"pin",pin), pin};
}

export function reserve(sql, daily, now, issue, limit, budget) {
  const day = "day:" + new Date(now).toISOString().slice(0,10);
  const keys = [[day,daily]];
  if (issue) keys.push(["issue:" + issue,limit]);
  if (budget !== undefined) keys.push(["reserved:pairs",Math.floor(budget / pairBytes)]);
  sql.exec("CREATE TABLE IF NOT EXISTS counts (name TEXT PRIMARY KEY, used INTEGER NOT NULL)");
  sql.exec("DELETE FROM counts WHERE name LIKE 'day:%' AND name <> ?", day);
  for (const [key,max] of keys) {
    if (!Number.isSafeInteger(max) || max < 1 ||
        (one(sql,"SELECT used FROM counts WHERE name=?",key)?.used ?? 0) >= max) return false;
  }
  for (const [key] of keys) {
    sql.exec("INSERT INTO counts VALUES (?,1) ON CONFLICT(name) DO UPDATE SET used=used+1",key);
  }
  return true;
}

// A durable high-water mark fences older Worker versions still serving requests.
export function acceptGeneration(sql, generation) {
  sql.exec("CREATE TABLE IF NOT EXISTS policy (singleton INTEGER PRIMARY KEY, generation INTEGER)");
  const previous = one(sql,"SELECT generation FROM policy WHERE singleton=1")?.generation ?? 0;
  if (!Number.isSafeInteger(generation) || generation < 1 || generation < previous) return false;
  if (previous < generation) sql.exec("INSERT OR REPLACE INTO policy VALUES (1,?)",generation);
  return true;
}

// Read only. An in-flight request cannot advance or roll back the policy.
export function currentGrant(sql, generation, deadline, now) {
  return now < deadline &&
    one(sql,"SELECT generation FROM policy WHERE singleton=1")?.generation === generation;
}

export function transition(sql, op, now, daily, budget, generation, deadline) {
  if (!acceptGeneration(sql,generation)) return {status:403};
  if (["create","redeem"].includes(op.action) && !(deadline > now)) return {status:403};
  sql.exec("CREATE TABLE IF NOT EXISTS invitations (id TEXT PRIMARY KEY, verifier TEXT UNIQUE, expires INTEGER, state TEXT, case_id TEXT, artifact_id TEXT, generation INTEGER, stem TEXT UNIQUE)");
  sql.exec("UPDATE invitations SET state='expired' WHERE state='active' AND expires<=?",now);
  sql.exec("UPDATE invitations SET state='revoked' WHERE state='active' AND generation<>?",generation);
  if (op.action === "create") {
    // Retain spent verifiers and reservation charges until maintenance reconciles them.
    if (one(sql,"SELECT 1 FROM invitations WHERE id=? OR verifier=? OR state='active'",op.id,op.verifier))
      return {status:409};
    const expires = now + pinLifetimeMs;
    if (expires > deadline) return {status:403};
    if (!reserve(sql,daily,now,null,null,budget)) return {status:429};
    sql.exec("INSERT INTO invitations VALUES (?,?,?,'active',NULL,NULL,?,NULL)",op.id,op.verifier,expires,generation);
    return {status:201, data:{id:op.id,expires}};
  }
  if (op.action === "redeem") {
    sql.exec("CREATE TABLE IF NOT EXISTS failures (source TEXT, stamp INTEGER)");
    sql.exec("DELETE FROM failures WHERE stamp<=?",now-attemptWindowMs);
    const {total,local} = one(sql,"SELECT count(*) total, sum(source=?) local FROM failures",op.source);
    if (total >= 10 || local >= 5) return {status:429};
    const stem = crypto.randomUUID();
    const row = one(sql,
      "UPDATE invitations SET state='consumed', case_id=?, artifact_id=?, stem=? " +
      "WHERE verifier=? AND state='active' AND generation=? AND expires>? RETURNING expires",
      op.caseID,op.artifact,stem,op.verifier,generation,now);
    if (!row) {
      sql.exec("INSERT INTO failures VALUES (?,?)",op.source,now);
      return {status:403};
    }
    return {status:200, stem, expires:row.expires};
  }
  if (op.action === "revoke") {
    sql.exec("UPDATE invitations SET state='revoked' WHERE id=? AND state='active'",op.id);
  }
  const fields = "SELECT id,expires,state,case_id,artifact_id,stem FROM invitations";
  const data = op.stem ? one(sql, fields + " WHERE stem=?", op.stem)
    : one(sql, fields + " WHERE id=?", op.id);
  return data ? {status:200,data} : {status:404};
}
