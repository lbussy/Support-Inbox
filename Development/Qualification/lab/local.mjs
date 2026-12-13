// All external Worker requests terminate here. No forwarding fallback.
import { createHash, randomBytes } from "node:crypto";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { Miniflare, convertV4MiniflareOptions } from "miniflare";

export const sha = b => createHash("sha256").update(b).digest("hex");
export const random = () => randomBytes(32).toString("hex");
export function dropHash(bytes) {
  const h = createHash("sha256");
  for (let i = 0; i < bytes.length; i += 4194304)
    h.update(Buffer.from(sha(bytes.subarray(i, i+4194304)), "hex"));
  return h.digest("hex");
}

export function fixture(size, unique = false) {
  const root = process.env.FIXTURES + "/" + size;
  const bundle = readFileSync(root + "/bundle");
  const original = readFileSync(root + "/receipt");
  const r = JSON.parse(original);
  if (unique) {
    const id = random().slice(0, 32);
    r.encrypted_filename = r.encrypted_filename.replace(r.artifact_id, id);
    r.artifact_id = id;
  }
  return { bundle, receipt: unique ? Buffer.from(JSON.stringify(r)) : original, db: dropHash(bundle) };
}

export function lab(legacy = false, bindings = {}, persist = false) {
  const sessions = new Map(), expiries = new Map();
  const files = new Map(), links = new Map(), proofs = new Set();
  const gate = random();
  const state = { sessions, expiries, unexpected: 0, calls: 0, github: 0, bytes: 0, chunks: 0, maxChunk: 0, files, links };
  const repo = "https://api.github.com/repos/WsprryPi/WsprryPi";
  const api = "https://api.dropboxapi.com/2/files/";
  const content = "https://content.dropboxapi.com/";
  const error = status => new Response(null, { status });
  async function store(path, body, assembled = false) {
    if (files.has(path)) return error(409);
    const chunks = [];
    for await (const chunk of body) {
      if (!assembled) {
        state.bytes += chunk.length;
        state.chunks++;
        state.maxChunk = Math.max(state.maxChunk, chunk.length);
        if (state.pause) await state.pause();
      }

      chunks.push(chunk);
    }
    if (state.reject) return error(state.reject);
    const data = Buffer.concat(chunks);
    const meta = { path_lower: path.toLowerCase(), size: data.length, content_hash: dropHash(data) };
    if (files.has(path)) return error(409);
    files.set(path, { data, meta });
    if (state.lost || (state.lostReceipt && path.endsWith(".json"))) return error(504);
    return Response.json(meta);
  }
  async function direct(url, data) {
    const path = links.get(url);
    if (!path) return error(403);
    links.delete(url);
    if (expiries.get(url) <= Date.now()) return error(403);
    const result = await store(path, [data]);
    return result.ok ? Response.json({"content-hash":dropHash(data)}) : result;
  }
  const runtime = new Miniflare(convertV4MiniflareOptions({
    modules: (legacy ? ["../worker.mjs"] : ["./worker.mjs","./stream.mjs"]).map(file => ({ type:"ESModule", path:fileURLToPath(new URL(file,import.meta.url)) })), modulesRoot: fileURLToPath(new URL("..", import.meta.url)), compatibilityDate: "2026-01-01", compatibilityFlags: ["enable_request_signal"],

    cf: false, host:"127.0.0.1", resourcePersistencePath: persist || undefined,
    durableObjects: legacy ? { QUOTAS: { className: "UploadQuotas", useSQLite: true } } :
      { LEDGER: { className: "LabLedger", useSQLite: true } },
    bindings: legacy ? {
      INTAKE_DROPBOX_APP_KEY: "mock", INTAKE_DROPBOX_APP_SECRET: "mock", INTAKE_DROPBOX_REFRESH_TOKEN: "mock",
      DAILY_LIMIT: "1000", OPEN_ISSUES: { 123: { limit: 1000, expires: "2099-01-01" } },
    } : { LAB_GATE: gate, SALT: random(), LAB_KEY: "mock", LAB_SECRET: "mock", LAB_REFRESH: "mock",
      BASELINES: "yes", HOST: "lab.invalid", TURNSTILE_SECRET: "mock", ...bindings },
    outboundService: async req => {
      const url = req.url;
      if (req.method === "GET" && url.startsWith(repo + "/issues/") && /^[1-9]\d*$/.test(url.slice(repo.length+8))) {
        state.github++;
        if (state.outage) return error(state.outage);
        const number = Number(url.split("/").pop());
        return Response.json({ number, repository_url: repo, locked: false, labels: [], state: "open", ...state.issue });
      }
      if (url === "https://challenges.cloudflare.com/turnstile/v0/siteverify") {
        const proof = new URLSearchParams(await req.text()).get("response");
        const success = !proofs.has(proof);
        proofs.add(proof);
        return Response.json({ success, hostname: "lab.invalid", action: "intake", cdata: proof, challenge_ts:new Date().toISOString(), ...state.challenge });
      }
      if (req.method !== "POST" || ![api+"get_metadata",api+"get_temporary_upload_link",
          "https://api.dropboxapi.com/oauth2/token",content+"2/files/upload",
          content+"2/files/upload_session/start",content+"2/files/upload_session/finish"].includes(url)) {
        state.unexpected++;
        return error(403);
      }
      state.calls++;
      if (url === "https://api.dropboxapi.com/oauth2/token") return Response.json({ access_token: "mock" });
      if (req.headers.get("Authorization") !== "Bearer mock") return error(401);
      if (url === api + "get_temporary_upload_link") {
        const { commit_info: c, duration } = await req.json();
        if (c.mode !== "add" || !c.strict_conflict || c.autorename || duration > (legacy ? 1800 : 900)) return error(400);
        const link = content + "apitul/" + random();
        links.set(link, c.path);
        expiries.set(link,Date.now()+1000*duration);
        return Response.json({ link });
      }
      if (url === api + "get_metadata") {
        const f = files.get((await req.json()).path);
        return f ? Response.json({ ...f.meta, ...state.tamper }) : error(409);
      }
      if (url === content + "2/files/upload_session/start") {
        if (state.early) return error(429);
        const chunks = [];
        try {
          // Returning an error must not also cancel Miniflare's Node stream twice.
          for await (const chunk of req.body.values({preventCancel:true})) {
            state.bytes += chunk.length;
            state.chunks++;
            state.maxChunk = Math.max(state.maxChunk, chunk.length);
            if (state.mid) return error(503);
            if (state.pause) await state.pause();
            chunks.push(chunk);
          }
        } catch { return error(400); }
        if (state.reject) return error(state.reject);
        // Deliberately allow short reads here. A session is not a committed object.
        const session_id = random();
        sessions.set(session_id,Buffer.concat(chunks));
        return Response.json({session_id});
      }
      if (url === content + "2/files/upload_session/finish") {
        const {cursor,commit:c} = JSON.parse(req.headers.get("Dropbox-API-Arg"));
        const data = sessions.get(cursor.session_id);
        if (!data || data.length !== cursor.offset || c.mode !== "add" || !c.strict_conflict ||
            c.autorename || !/^\/Lab\/[a-f0-9-]+\.tar\.gz\.age$/.test(c.path)) return error(409);
        sessions.delete(cursor.session_id);
        return store(c.path,[data],true);
      }
      if (url === content + "2/files/upload") {
        const c = JSON.parse(req.headers.get("Dropbox-API-Arg"));
        if (c.mode !== "add" || !c.strict_conflict || c.autorename || !/^\/Lab\/[a-f0-9-]+\.(tar\.gz\.age|receipt\.json)$/.test(c.path))
          return error(400);
        try { return await store(c.path, req.body); } catch { return error(400); }
      }
      return error(403);
    },
  }));
  function client(f, variant = "B5", ip = "192.0.2.1") {
    const token = f.recoveryToken ?? random(), times = [];
    async function call(action, body, extra = {}) {
      const start = performance.now();
      const headers = { "CF-Connecting-IP": ip, "X-Lab": gate, Authorization: "Bearer " + token,
        "X-Variant": variant, "X-Content-Hash": f.db, "Content-Type": "application/octet-stream", ...extra };
      const result = await runtime.dispatchFetch("https://lab.invalid/" + action, {
        method: "POST", headers, body, duplex: "half",
      });
      const data = result.ok ? await result.json() : {};
      times.push({ action, status: result.status, ms: performance.now()-start });
      return { status: result.status, ...data };
    }
    const proof = () => sha([sha(token),sha(f.receipt),variant,f.db].join("."));
    return { call, token, proof, times, auth: (h = {}) => call("authorize", f.receipt, h),
      upload: (b = f.bundle) => call("upload", b), finish: () => call("finish", f.receipt) };
  }
  return { runtime, state, client, direct, close: async () => {
    await runtime.dispose();
    if (state.unexpected) throw Error("Unexpected outbound request");
  } };
}
