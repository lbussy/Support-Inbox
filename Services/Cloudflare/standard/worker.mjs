// Independent Standard Report deployment. One durable ledger per installation.
import { bounded } from "../src/coordinator.mjs";
import { generatePIN } from "../src/invitations.mjs";
import { fileMetadata } from "../src/provider.mjs";
import {
  agePrefix,
  contentHash,
  digest,
  equal,
  mac,
  random,
  requireThat as check,
  sha,
  positive,
} from "../src/contract.mjs";

const chunk = 262144;
const response = (data, status = 200) =>
  Response.json(data, { status, headers: { "cache-control": "no-store" } });
const denied = () => response({ error: "rejected or uncertain" }, 403);
const reserved =
  "wsprrypi qrssmac inbox archived projects settings quarantine pending all allprojects needsreview resolved branding configuration".split(
    " ",
  );
const valid = (re, v) => typeof v === "string" && re.test(v);
function configuration(e) {
  check(
    valid(/^[a-z][a-z0-9-]{0,47}$/, e.PROJECT) &&
      !reserved.includes(e.PROJECT.replaceAll("-", "")),
  );
  check(
    valid(/^[a-z0-9][a-z0-9-]{0,63}$/, e.KEY_ID) &&
      valid(/^[A-Za-z0-9-]+\/[A-Za-z0-9_.-]+$/, e.REPO) &&
      !["owner/repository", "wsprrypi/wsprrypi"].includes(
        e.REPO.toLowerCase(),
      ) &&
      !/^\.{1,2}$/.test(e.REPO.split("/")[1]),
  );
  check(valid(/^[1-9]\d*$/, e.BUDGET));
  check(
    valid(/^dbid:[\w-]+$/, e.ACCOUNT_ID) &&
      positive(+e.BUDGET) &&
      +e.BUDGET <= 1073741824,
  );
  check([e.ISSUES, e.PINS].every((v) => ["on", "off"].includes(v)));
  check(digest(e.ADMIN) && digest(e.PIN_KEY) && e.ADMIN !== e.PIN_KEY);
  const db = JSON.parse(e.DROPBOX);
  check(db.account === e.ACCOUNT_ID);
  check(
    [db.key, db.refresh, ...(e.ISSUES === "on" ? [e.GITHUB_TOKEN] : [])].every(
      (s) => valid(/^[!-~]+$/, s),
    ),
  );
  return JSON.stringify([
    e.PROJECT,
    e.KEY_ID,
    e.REPO,
    db.key,
    e.ACCOUNT_ID,
    sha(e.PIN_KEY),
  ]);
}

// Flat receipt grammar. Count parsed members before JSON.parse can hide duplicates.
export function receipt(raw, e) {
  check(raw.length > 0 && raw.length <= 16384);
  const text = new TextDecoder("utf-8", {
    fatal: true,
    ignoreBOM: true,
  }).decode(raw);
  const token =
    /[ \t\r\n]*("(?:[^"\\\x00-\x1f]|\\(?:["\\/bfnrt]|u[\da-fA-F]{4}))*"|[1-9]\d*|[{},:])/y;
  let pos = 0;
  function take() {
    token.lastIndex = pos;
    const m = token.exec(text);
    check(m);
    pos = token.lastIndex;
    return m[1];
  }
  const r = Object.create(null);
  check(take() === "{");
  for (let i = 0; i < 9; i++) {
    const key = JSON.parse(take());
    check(typeof key === "string" && !Object.hasOwn(r, key) && take() === ":");
    r[key] = JSON.parse(take());
    check(take() === (i === 8 ? "}" : ","));
  }
  check(
    /^[ \t\r\n]*$/.test(text.slice(pos)) &&
      r.version === 1 &&
      r.projectID === e.PROJECT &&
      r.keyID === e.KEY_ID,
  );
  check(
    valid(/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/, r.submissionID) &&
      r.filename === r.submissionID + ".zip.age",
  );
  check(
    positive(r.zipBytes) &&
      r.zipBytes <= 8388608 &&
      positive(r.ciphertextBytes) &&
      r.ciphertextBytes > r.zipBytes &&
      r.ciphertextBytes <= r.zipBytes + 65536 &&
      digest(r.zipSHA256) &&
      digest(r.ciphertextSHA256),
  );
  return r;
}

async function remote(url, options) {
  const res = await fetch(url, {
    ...options,
    redirect: "manual",
    signal: AbortSignal.timeout(10000),
  });
  check(res.status === 200);
  const parts = [];
  let n = 0;
  for await (const bytes of res.body) {
    n += bytes.length;
    check(n <= 131072 && parts.length < 512);
    parts.push(bytes);
  }
  return JSON.parse(Buffer.concat(parts).toString());
}
async function writer(e) {
  const db = JSON.parse(e.DROPBOX);
  const auth = await remote("https://api.dropboxapi.com/oauth2/token", {
    method: "POST",
    body: new URLSearchParams({
      grant_type: "refresh_token",
      client_id: db.key,
      refresh_token: db.refresh,
    }),
  });
  check(
    valid(/^[!-~]+$/, auth.access_token) &&
      (!auth.account_id || auth.account_id === e.ACCOUNT_ID),
  );
  if (auth.scope)
    check(
      auth.scope.split(" ").sort().join(" ") ===
        "files.content.write files.metadata.read",
    );
  return async (route, args, body) =>
    remote("https://content.dropboxapi.com/2/files/" + route, {
      method: "POST",
      headers: {
        Authorization: "Bearer " + auth.access_token,
        "Content-Type": "application/octet-stream",
        "Dropbox-API-Arg": JSON.stringify({
          ...args,
          content_hash: contentHash(body),
        }),
      },
      body,
    });
}

export default {
  async fetch(req, e) {
    if (e.PINS === "off" && e.ISSUES === "off")
      return response({ disabled: true }, 503);
    try {
      check(
        req.method === "POST" &&
          !req.headers.has("origin") &&
          !req.headers.has("content-encoding"),
      );
      const u = new URL(req.url);
      check(
        u.protocol === "https:" &&
          !u.search &&
          ["/pin", "/admit", "/unit", "/finish"].includes(u.pathname),
      );
      return await e.INBOX.get(e.INBOX.idFromName("standard-v1")).fetch(req);
    } catch {
      return denied();
    }
  },
};

export class Inbox {
  constructor(ctx, e) {
    this.e = e;
    this.store = ctx.storage;
    this.sql = (q, ...args) => ctx.storage.sql.exec(q, ...args).toArray();
    this.sql(
      "CREATE TABLE IF NOT EXISTS records(k TEXT PRIMARY KEY,v TEXT NOT NULL)",
    );
  }
  get(k) {
    const row = this.sql("SELECT v FROM records WHERE k=?", k)[0];
    return row && JSON.parse(row.v);
  }
  put(k, v) {
    this.sql(
      "INSERT OR REPLACE INTO records VALUES(?,?)",
      k,
      JSON.stringify(v),
    );
  }
  throttle(k, max) {
    const window = Math.floor(Date.now() / 1800000);
    const prev = this.get(k);
    const count = prev?.window === window ? prev.count + 1 : 1;
    check(count <= max);
    this.put(k, { window, count });
  }
  async fetch(req) {
    try {
      const e = this.e,
        config = configuration(e);
      const route = new URL(req.url).pathname;
      if (route === "/pin" || route === "/finish")
        check(
          !req.body ||
            (await bounded(req.body, 0, AbortSignal.timeout(3000))).length ===
              0,
        );
      const h = (k) => req.headers.get(k);
      const size = Number(h("content-length"));
      const read = async (limit) => {
        check(positive(size) && size <= limit && req.body);
        return bounded(req.body, size, AbortSignal.timeout(10000));
      };
      if (route === "/pin") {
        check(e.PINS === "on" && equal(h("x-admin"), e.ADMIN) && !size);
        this.throttle("mint", 10);
        const pin = generatePIN();
        check(this.get("pin")?.code !== mac(e.PIN_KEY, pin));
        this.put("pin", {
          code: mac(e.PIN_KEY, pin),
          until: Date.now() + 86400000,
        });
        return response({ pin });
      }
      if (route === "/admit") {
        const raw = await read(16384),
          r = receipt(raw, e);
        const issue = h("x-issue"),
          pin = h("x-pin");
        check((issue === null) !== (pin === null));
        let channel, identity;
        if (issue !== null) {
          check(e.ISSUES === "on" && valid(/^[1-9]\d{0,9}$/, issue));
          this.throttle("github", 60);
          const base = "https://api.github.com/repos/" + e.REPO;
          const info = await remote(base + "/issues/" + issue, {
            headers: {
              Authorization: "Bearer " + e.GITHUB_TOKEN,
              "User-Agent": "Standard-Report",
            },
          });
          check(
            positive(info.id) &&
              info.state === "open" &&
              !info.pull_request &&
              info.number === Number(issue) &&
              info.repository_url?.toLowerCase() === base.toLowerCase(),
          );
          channel = "issue:" + issue;
          identity = "github:" + info.id;
        } else {
          check(e.PINS === "on" && valid(/^\d{6}$/, pin));
          this.throttle("attempt", 10);
          channel = "pin";
        }
        const grant = random();
        this.store.transactionSync(() => {
          const prev = this.get("config");
          check(!prev || prev === config);
          if (channel === "pin") {
            const p = this.get("pin");
            check(p?.until > Date.now() && equal(p.code, mac(e.PIN_KEY, pin)));
          } else {
            check(!this.get(channel) && !this.get(identity));
            this.put(identity, true);
          }
          const cost = (this.get("used") || 0) + raw.length + r.ciphertextBytes;
          check(cost <= Number(e.BUDGET) && !this.get(r.submissionID));
          this.put("config", config);
          this.put("used", cost);
          this.put(channel, true);
          this.put(r.submissionID, {
            secret: sha(grant),
            offset: 0,
            until: Date.now() + 900000,
            channel,
            raw: raw.toString("base64"),
            state: "ready",
          });
        });
        return response({ grant });
      }
      const id = h("x-id"),
        grant = h("x-grant");
      check(valid(/^[a-f0-9-]{36}$/, id) && digest(grant));
      const data = route === "/unit" ? await read(chunk) : Buffer.alloc(0);
      const job = this.store.transactionSync(() => {
        const j = this.get(id);
        check(
          j && equal(j.secret, sha(grant)) && this.get("config") === config,
        );
        check(j.channel === "pin" ? e.PINS === "on" : e.ISSUES === "on");
        if (j.state === "done" && route === "/finish") {
          check(equal(j.hash, h("x-content-hash")));
          return j;
        }
        check(j.state === "ready" && j.until > Date.now());
        const r = receipt(Buffer.from(j.raw, "base64"), e);
        if (route === "/unit") {
          check(
            h("x-offset") === String(j.offset) &&
              data.length === Math.min(chunk, r.ciphertextBytes - j.offset),
          );
          if (!j.offset)
            check(data.subarray(0, agePrefix.length).equals(agePrefix));
        } else
          check(
            route === "/finish" &&
              !size &&
              j.offset === r.ciphertextBytes &&
              digest(h("x-content-hash")),
          );
        // Any interruption after this point freezes the reservation. Never replay a write.
        this.put(id, { ...j, state: "uncertain" });
        return j;
      });
      if (job.state === "done") return response({ stored: id });
      const send = await writer(e);
      const write = (...args) => {
        check(Date.now() < job.until);
        return send(...args);
      };
      const cursor = { session_id: job.session, offset: job.offset };
      if (route === "/unit") {
        if (!job.offset) {
          const start = await write(
            "upload_session/start",
            { close: false },
            data,
          );
          check(valid(/^[!-~]{1,256}$/, start.session_id));
          job.session = start.session_id;
        } else
          check(
            (await write(
              "upload_session/append_v2",
              { cursor, close: false },
              data,
            )) === null,
          );
        job.offset += data.length;
        this.put(id, job);
        return response({ offset: job.offset });
      }
      const raw = Buffer.from(job.raw, "base64"),
        r = receipt(raw, e);
      const dest = (suffix) => ({
        path: "/Reports/" + id + suffix,
        mode: "add",
        autorename: false,
        strict_conflict: true,
      });
      const commit = dest(".zip.age");
      const archive = fileMetadata(
        await write("upload_session/finish", { cursor, commit }, data),
        commit.path,
      );
      check(
        archive.size === r.ciphertextBytes &&
          archive.hash === h("x-content-hash"),
      );
      const target = dest(".receipt.json");
      const meta = fileMetadata(
        await write("upload", target, raw),
        target.path,
      );
      check(meta.size === raw.length && meta.hash === contentHash(raw));
      this.put(id, {
        secret: job.secret,
        channel: job.channel,
        hash: archive.hash,
        state: "done",
      });
      return response({ stored: id });
    } catch {
      return denied();
    }
  }
}
