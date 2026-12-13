// SPDX-License-Identifier: MIT
// Isolated benchmark only. No production bindings, credentials, or intake routes.
import { transfer } from "./stream.mjs";
import { DurableObject } from "cloudflare:workers";

const hour = 3600000, day = 24 * hour, MiB = 2 ** 20;
const defaults = {
  size: 25 * MiB, receipt: 16384, issue: 4, source: 3, private: 1, daily: 20,
  volume: 250 * MiB, concurrent: 1, ttl: 900000, bodyMs: 12000, lockMs: 600000, attempts: 12, globalAttempts: 50,
};
const hex = bytes => Array.from(new Uint8Array(bytes), x => x.toString(16).padStart(2, "0")).join("");
const utf8 = s => new TextEncoder().encode(s);
const hash = async bytes => hex(await crypto.subtle.digest("SHA-256", bytes));
const decimal = n => Number.isSafeInteger(n) && n > 0;
const digest = s => typeof s === "string" && /^[0-9a-f]{64}$/.test(s);
const reply = (status, data = {}) => Response.json(data, { status, headers: { "Cache-Control": "no-store" } });
const check = (ok, status = 400) => { if (!ok) throw status; };

function policy(env) {
  const p = { ...defaults, ...env.POLICY };
  check(Object.values(p).every(decimal) && p.receipt <= 16384 && p.size <= defaults.size && p.ttl <= defaults.ttl, 503);
  return p;
}

// One named SQLite object. No await or remote I/O inside a state transition.
export class LabLedger extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    const sql = ctx.storage.sql;
    sql.exec("CREATE TABLE IF NOT EXISTS jobs(id TEXT PRIMARY KEY, created INTEGER, data TEXT)");
    sql.exec("CREATE TABLE IF NOT EXISTS attempts(at INTEGER, src TEXT, issue INTEGER, ok INTEGER)");
    sql.exec("CREATE TABLE IF NOT EXISTS charges(at INTEGER, bytes INTEGER)");
  }

  step(action, input) {
    const p = policy(this.env), now = Date.now();
    const { src, id, issue } = input;
    const query = (s, ...args) => this.ctx.storage.sql.exec(s, ...args).toArray();
    const blocked = n => this.env.SUSPEND === "yes" || this.env.BLOCKED?.includes(n);
    return this.ctx.storage.transactionSync(() => {
      query("DELETE FROM attempts WHERE at<=?", now - hour);
      query("DELETE FROM jobs WHERE created<=?", now - 7 * day);
      query("DELETE FROM charges WHERE at<=?", now - day);
      const get = () => JSON.parse(query("SELECT data FROM jobs WHERE id=?", id)[0]?.data ?? "null");
      const save = j => {
        query("INSERT OR REPLACE INTO jobs VALUES(?,?,?)", id, j.created, JSON.stringify(j));
        return { status: 200, job: j };
      };
      if (action === "attempt") {
        if (blocked(issue)) return { status: 403 };
        const attempts = query("SELECT * FROM attempts");
        if (attempts.length >= p.globalAttempts || attempts.filter(a => a.src === src).length >= p.attempts)
          return { status: 429 };
        query("INSERT INTO attempts VALUES(?,?,?,0)", now, src, issue);
        const prior = get();
        return { status: 200, cached: attempts.some(a => a.ok && a.issue === issue && a.at > now - 60000),
          existing: prior?.until > now && prior?.src === src && prior.receipt === input.receipt && prior.variant === input.variant };
      }
      const charge = bytes => {
        const used = query("SELECT SUM(bytes) AS n FROM charges")[0].n ?? 0;
        if (used + bytes > p.volume) return false;
        query("INSERT INTO charges VALUES(?,?)", now, bytes);
        return true;
      };
      const job = get();
      if (job && (job.src !== src || blocked(job.issue) || job.until <= now)) return { status: 403 };
      if (action === "reserve") {
        if (blocked(issue)) return { status: 403 };
        if (job) return { status: job.receipt === input.receipt && job.variant === input.variant &&
          job.db === input.db ? 200 : 409, job };
        const jobs = query("SELECT data FROM jobs").map(row => JSON.parse(row.data));
        const own = jobs.filter(j => j.src === src);
        if (jobs.some(j => j.artifact === input.artifact && (j.tries || j.until > now))) return { status: 409 };
        if (jobs.filter(j => j.created > now-day).length >= p.daily ||
            own.filter(j => j.created > now-hour).length >= p.source ||
            own.filter(j => !j.done && j.until > now).length >= p.concurrent ||
            (issue ? jobs.filter(j => j.issue === issue && (j.tries || j.until > now)).length >= p.issue :
              own.filter(j => !j.issue && j.created > now-day).length >= p.private) ||
            !charge(input.size)) return { status: 429 };
        if (issue && input.fresh) query("UPDATE attempts SET ok=1 WHERE rowid=(SELECT MAX(rowid) FROM attempts WHERE issue=? AND src=?)", issue, src);
        return save({ ...input, created: now, until: now+p.ttl, prefix: "/Lab/" + crypto.randomUUID(),
          tries: 0, checks: 0, busy: false, done: false, sent: false });
      }
      if (!job) return { status: 403 };
      // Persist the successful EOF (and B4 digest) before the first possible
      // named write. Recovery must never rely on metadata for an unverified stream.
      if (action === "commit") {
        if (!job.busy || job.phase !== "upload" || job.lock !== input.lock ||
            job.lockUntil <= now || !["B4","B5"].includes(job.variant)) return {status:409};
        job.commitPending = true;
        return save(job);
      }
      if (action === "settle") {
        if (!job.busy || job.lock !== input.lock || job.lockUntil <= now) return { status: 409 };
        job.busy = false;
        if (input.success) job[job.phase === "finish" ? "done" : "sent"] = true;
        return save(job);
      }
      if (action === "status") {
        job.polls = (job.polls ?? 0) + 1;
        if (job.polls > 12) return { status: 429 };
        return save(job);
      }
      if (action === "finish" && input.receipt !== job.receipt) return { status: 422 };
      if (job.done) return { status: action === "finish" ? 200 : 409, job };
      if (job.busy && job.lockUntil > now) return { status: 409 };
      if (action === "recover") {
        if (!job.commitPending || job.sent) return {status:409};
        job.recoveries = (job.recoveries ?? 0) + 1;
        if (job.recoveries > 3) return {status:429};
      } else if (action === "finish") {
        if (!job.sent) return { status: 409 };
        if (++job.checks > 4) return { status: 429 };
      } else {
        if ((action === "links") !== (job.variant === "A2") || (job.sent && action !== "links"))
          return { status: 409 };
        if (job.tries >= 3 || (job.tries && !charge(job.size))) return { status: 429 };
        job.tries++;
      }
      return save({ ...job, busy: true, lockUntil: Math.min(job.until, now+p.lockMs), phase: action, lock: crypto.randomUUID() });
    });
  }
}

async function readBounded(body, limit, signal) {
  check(body);
  const reader = body.getReader(), bytes = new Uint8Array(limit);
  const cancel = () => { reader.cancel().catch(()=>{}); };
  signal.addEventListener("abort",cancel,{once:true});
  try {
    let n = 0;
    while (true) {
      signal.throwIfAborted();
      const { value, done } = await reader.read();
      signal.throwIfAborted();
      if (done) return bytes.subarray(0, n);
      if (value.length > limit-n) {
        await reader.cancel();
        throw 413;
      }
      bytes.set(value, n);
      n += value.length;
    }
  } finally { signal.removeEventListener("abort",cancel); }
}

function bounded(body, limit, ms=12000) {
  return readBounded(body,limit,AbortSignal.timeout(ms));
}

function parse(bytes, p) {
  let r, text;
  try {
    text = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(bytes);
    r = JSON.parse(text);
  } catch { throw 400; }
  // Require exactly 14 scalar pairs and 14 distinct decoded names, including escaped keys.
  const tokens = text.match(/"(?:[^"\\]|\\.)*"|[^\x20\t\r\n,:{}]+/g);
  check(tokens?.length === 28 && tokens.every((v,i) => i%2 === 0 ?
    v.startsWith('"') : (v.startsWith('"') || v === "null" || /^[0-9]+$/.test(v))));
  check(r && !Array.isArray(r) && Object.keys(r).length === 14 &&
    r.schema_version === 1 && r.project_id === "wsprrypi" &&
    typeof r.case_id === "string" && /^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}$/.test(r.case_id) &&
    typeof r.artifact_id === "string" && /^[a-f0-9]{32}$/.test(r.artifact_id) &&
    typeof r.archive_filename === "string" && r.archive_filename.length <= 255 &&
    /^[\x20-\x7e]+\.tar\.gz$/.test(r.archive_filename) && !/[\\\/]/.test(r.archive_filename) &&
    r.encrypted_filename === `wsprrypi-support-${r.case_id}-${r.artifact_id}.tar.gz.age` &&
    r.bundle_encryption_key_id === "wsprrypi-bundle-2026-01" &&
    r.upload_state === "encrypted_artifact_downloaded" && digest(r.encrypted_sha256) && digest(r.archive_sha256) &&
    decimal(r.archive_size) && r.archive_size < r.encrypted_size && decimal(r.encrypted_size) &&
    typeof r.created_at_utc === "string" && /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(r.created_at_utc) &&
    Number.isFinite(Date.parse(r.created_at_utc)) && new Date(r.created_at_utc).toISOString() === r.created_at_utc.replace("Z",".000Z"));
  check(r.encrypted_size <= p.size, 413);
  const issue = typeof r.issue_url === "string" && /^https:\/\/github\.com\/WsprryPi\/WsprryPi\/issues\/([1-9]\d{0,9})$/.exec(r.issue_url);
  check(issue || r.issue_url === null);
  return { issue: issue ? Number(issue[1]) : 0, size: r.encrypted_size, sha: r.encrypted_sha256, artifact: r.artifact_id };
}

async function remote(url, options) {
  const signal = options.signal ?? AbortSignal.timeout(12000);
  const result = await fetch(url, { ...options, redirect: "manual", signal });
  check(result.ok, result.status === 429 ? 429 : 502);
  return JSON.parse(new TextDecoder().decode(await bounded(result.body, 65536)));
}

async function eligible(issue, req, env, id) {
  if (issue) {
    const repo = "https://api.github.com/repos/WsprryPi/WsprryPi";
    const r = await remote(repo + "/issues/" + issue, { headers: { "User-Agent": "WsprryPi-intake-lab" } });
    check(r.repository_url === repo && r.number === issue && !("pull_request" in r) &&
      r.state === "open" && r.locked === false && Array.isArray(r.labels) &&
      r.labels.every(l => typeof l?.name === "string" && l.name.toLowerCase() !== "no-diagnostics"), 403);
  } else {
    const token = req.headers.get("X-Proof");
    check(token && token.length <= 2048 && env.TURNSTILE_SECRET && env.HOST, 403);
    const r = await remote("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST", body: new URLSearchParams({ secret: env.TURNSTILE_SECRET, response: token }),
    });
    const age = Date.now() - Date.parse(r.challenge_ts);
    check(age >= 0 && age < 300000 && r.success === true && r.hostname === env.HOST && r.action === "intake" && r.cdata === id, 403);
  }
}

const pathFor = (j, part) => j.prefix + (part === "bundle" ? ".tar.gz.age" : ".receipt.json");
const commit = path => ({ path, mode: "add", strict_conflict: true, autorename: false });
async function dropbox(env) {
  check(env.LAB_KEY && env.LAB_SECRET && env.LAB_REFRESH, 503);
  const auth = await remote("https://api.dropboxapi.com/oauth2/token", {
    method: "POST", body: new URLSearchParams({ client_id: env.LAB_KEY, client_secret: env.LAB_SECRET,
      refresh_token: env.LAB_REFRESH, grant_type: "refresh_token" }),
  });
  check(auth.access_token, 502);
  const Authorization = "Bearer " + auth.access_token;
  return {
    api: (op, body) => remote("https://api.dropboxapi.com/2/files/" + op, {
      method: "POST", headers: { Authorization, "Content-Type": "application/json" }, body: JSON.stringify(body),
    }),
    // Delay naming until the source checks for this variant have succeeded.
    start: (body, signal) => remote("https://content.dropboxapi.com/2/files/upload_session/start", {
      method: "POST", headers: { Authorization, "Content-Type":"application/octet-stream",
        "Dropbox-API-Arg": JSON.stringify({close:false}) }, body, signal,
    }),
    finish: (path, session_id, offset, signal) => remote("https://content.dropboxapi.com/2/files/upload_session/finish", {
      method: "POST", headers: { Authorization, "Content-Type":"application/octet-stream",
        "Dropbox-API-Arg": JSON.stringify({cursor:{session_id,offset},commit:commit(path)}) }, body:new Uint8Array(), signal,
    }),
    send: (path, body, signal) => remote("https://content.dropboxapi.com/2/files/upload", {
      method: "POST", headers: { Authorization, "Content-Type": "application/octet-stream",
        "Dropbox-API-Arg": JSON.stringify(commit(path)) }, body, signal,
    }),
  };
}

function verify(meta, path, size, db) {
  check(meta.path_lower === path.toLowerCase() && meta.size === size && meta.content_hash === db, 422);
}

async function operate(action, req, job, db, signal, bytes, step) {
  if (action === "recover") {
    const path = pathFor(job,"bundle");
    verify(await db.api("get_metadata",{path}),path,job.size,job.db);
    return {staged:true,recovered:true};
  }
  if (action === "links") {
    const links = {};
    for (const part of ["bundle", "receipt"]) {
      const duration = Math.floor((job.until - Date.now()) / 1000);
      check(duration > 0, 403);
      const { link } = await db.api("get_temporary_upload_link", {
        duration, commit_info: commit(pathFor(job, part)),
      });
      check(typeof link === "string" && link.startsWith("https://content.dropboxapi.com/apitul/"), 502);
      links[part] = link;
    }
    return links;
  }
  if (action === "upload") {
    const path = pathFor(job, "bundle");
    if (job.commitPending) {
      let prior;
      try { prior = await db.api("get_metadata", {path}); }
      catch (e) { if (e !== 502) throw e; }
      if (prior) {
        verify(prior, path, job.size, job.db);
        await req.body?.cancel();
        return { staged:true, recovered:true };
      }
    }
    const staged = ["B4","B5"].includes(job.variant);
    const sink = staged ? {send: (_,body,s) => db.start(body,s)} : db;
    const result = await transfer(req, job, sink, signal, path);
    if (staged) {
      check(typeof result.session_id === "string" && result.session_id.length > 0,502);
      signal.throwIfAborted();
      await step("commit",{lock:job.lock});
    }
    signal.throwIfAborted();
    verify(staged ? await db.finish(path,result.session_id,job.size,signal) : result, path, job.size, job.db);
    return { staged: true };
  }
  const bundle = pathFor(job, "bundle"), receipt = pathFor(job, "receipt");
  verify(await db.api("get_metadata", { path: bundle }), bundle, job.size, job.db);
  const expected = await hash(await crypto.subtle.digest("SHA-256", bytes));
  if (job.variant !== "A2") {
    // An earlier response may have been lost after the receipt was committed.
    try { await db.send(receipt, bytes, signal); }
    catch (e) { if (e !== 502) throw e; }
  }
  verify(await db.api("get_metadata", { path: receipt }), receipt, bytes.length, expected);
  return { complete: true, verification: verification(job) };
}

// Describe only the verified transport properties. No archive acceptance.
function verification(job) {
  return ["B3","B4"].includes(job.variant) ? "sha256-and-metadata" : "metadata";
}

function network(ip) {
  check(ip, 403);
  if (!ip.includes(":")) return ip;
  const [head, tail] = ip.split("::");
  const a = head ? head.split(":") : [], b = tail ? tail.split(":") : [];
  const words = tail === undefined ? a : [...a, ...Array(8-a.length-b.length).fill("0"), ...b];
  return words.slice(0, 4).map(x => parseInt(x, 16).toString(16)).join(":");
}

export default {
  async fetch(req, env) {
    try {
      const url = new URL(req.url), action = url.pathname.slice(1);
      check(env.LAB_GATE && env.SALT && req.headers.get("X-Lab") === env.LAB_GATE, 403);
      check(req.method === "POST" && !url.search && ["authorize","links","upload","finish","status","recover"].includes(action), 404);
      const bearer = req.headers.get("Authorization")?.match(/^Bearer ([0-9a-f]{64})$/);
      check(bearer, 403);
      const id = await hash(utf8(bearer[1]));
      const key = await crypto.subtle.importKey("raw", utf8(env.SALT), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
      const src = hex(await crypto.subtle.sign("HMAC", key, utf8(network(req.headers.get("CF-Connecting-IP")))));
      const ledger = env.LEDGER.get(env.LEDGER.idFromName("synthetic"));
      const p = policy(env);
      const step = async (op, data) => {
        const result = await ledger.step(op, { src, id, ...data });
        check(result.status === 200, result.status);
        return result;
      };
      if (action === "authorize") {
        const variant = req.headers.get("X-Variant"), db = req.headers.get("X-Content-Hash");
        check(["A2","B1","B2","B3","B4","B5"].includes(variant) && digest(db));
        check(env.BASELINES === "yes" || ["A2","B4","B5"].includes(variant), 403);
        const bytes = await bounded(req.body, p.receipt, p.bodyMs);
        const data = { ...parse(bytes, p), variant, db, receipt: await hash(bytes) };
        const { cached, existing } = await step("attempt", data);
        if (!existing && !cached) {
          const binding = await hash(utf8([id,data.receipt,variant,db].join(".")));
          await eligible(data.issue, req, env, binding);
        }
        const { job } = await step("reserve", { ...data, fresh: !existing && !cached });
        return reply(200, { until: job.until, staged: job.sent, complete: job.done, verification:job.done ? verification(job) : null });
      }
      const bytes = action === "finish" ? await bounded(req.body, p.receipt, p.bodyMs) : null;
      const { job } = await step(action, bytes ? {receipt:await hash(bytes)} : {});
      if (action === "status") return reply(200,{complete:job.done,verification:job.done ? verification(job) : null,staged:job.sent,busy:job.busy && job.lockUntil>Date.now()});
      if (job.done) return reply(200, { complete: true, verification: verification(job) });
      const controller = new AbortController();
      const signal = AbortSignal.any([req.signal, controller.signal, AbortSignal.timeout(Math.max(1, job.lockUntil-Date.now()))]);
      let success = false;
      try {
        const db = await dropbox(env);
        signal.throwIfAborted();
        const result = await operate(action, req, job, db, signal, bytes, step);
        signal.throwIfAborted();
        success = true;
        return reply(200, result);
      } finally {
        controller.abort();
        await step("settle", { lock: job.lock, success });
      }
    } catch (e) {
      return reply(typeof e === "number" ? e : 502);
    }
  },
};
