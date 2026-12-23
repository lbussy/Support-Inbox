import { DatabaseSync } from "node:sqlite";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import worker, { Inbox, receipt } from "./worker.mjs";
import { random, sha, contentHash, agePrefix } from "../src/contract.mjs";

const e = {
  ...JSON.parse(readFileSync(new URL("wrangler.jsonc", import.meta.url))).vars,
  ACCOUNT_ID: "dbid:test",
  REPO: "sample/weather",
  ADMIN: random(),
  PIN_KEY: random(),
  DROPBOX: JSON.stringify({
    account: "dbid:test",
    key: "test",
    refresh: "test",
  }),
  GITHUB_TOKEN: "test",
};
const db = new DatabaseSync(":memory:");
const store = {
  sql: { exec: (q, ...a) => ({ toArray: () => db.prepare(q).all(...a) }) },
  transactionSync(fn) {
    db.exec("BEGIN");
    try {
      const v = fn();
      db.exec("COMMIT");
      return v;
    } catch (err) {
      db.exec("ROLLBACK");
      throw err;
    }
  },
};
const inbox = new Inbox({ storage: store }, e);
e.INBOX = { get: () => inbox, idFromName: (s) => s };
let parts = [],
  writes = 0,
  fail = "",
  files = new Map();
globalThis.fetch = async (url, opts) => {
  if (url === "https://api.dropboxapi.com/oauth2/token")
    return Response.json({ access_token: "fake" });
  if (url.startsWith("https://api.github.com/repos/sample/weather/issues/")) {
    const number = Number(url.split("/").at(-1));
    return Response.json({
      number,
      id: number === 9 ? 2 : number,
      state: number === 1 ? "closed" : "open",
      repository_url: "https://api.github.com/repos/sample/weather",
    });
  }
  assert.ok(url.startsWith("https://content.dropboxapi.com/2/files/"));
  const arg = JSON.parse(opts.headers["Dropbox-API-Arg"]);
  assert.equal(arg.content_hash, contentHash(opts.body));
  writes++;
  if (fail === "reject") return new Response(null, { status: 409 });
  if (url.endsWith("/start")) {
    parts = [opts.body];
    return Response.json({ session_id: "sample" });
  }
  if (url.endsWith("/append_v2")) {
    assert.equal(arg.cursor.offset, Buffer.concat(parts).length);
    parts.push(opts.body);
    return Response.json(null);
  }
  const { path, mode, autorename, strict_conflict } = arg.commit || arg;
  assert.ok(
    !files.has(path) && mode === "add" && !autorename && strict_conflict,
  );
  const data = arg.commit ? Buffer.concat(parts) : opts.body;
  files.set(path, data);
  if (fail === "lost") throw Error("lost response");
  return Response.json({
    id: "id:test",
    rev: "abc",
    path_display: path,
    path_lower: path.toLowerCase(),
    size: data.length,
    content_hash: contentHash(data),
  });
};
async function send(route, headers = {}, body, status = 403) {
  const r = await worker.fetch(
    new Request("https://example.invalid/" + route, {
      method: "POST",
      headers: { "content-length": String(body?.length || 0), ...headers },
      body,
    }),
    e,
  );
  assert.equal(r.status, status, route);
  return r.json();
}
const mint = async () =>
  (await send("pin", { "x-admin": e.ADMIN }, null, 200)).pin;
function fixture(n = 512) {
  const id = crypto.randomUUID(),
    data = Buffer.concat([agePrefix, Buffer.alloc(n - agePrefix.length)]);
  const obj = {
    version: 1,
    submissionID: id,
    filename: id + ".zip.age",
    projectID: "weather",
    keyID: "demo-key",
    zipBytes: Math.max(1, n - 65536),
    ciphertextBytes: n,
    zipSHA256: random(),
    ciphertextSHA256: sha(data),
  };
  return { data, obj, id, raw: Buffer.from(JSON.stringify(obj)) };
}
const f = fixture(),
  issue = { "x-issue": "2" };
await send("admit", issue, f.raw, 503);
e.PINS = e.ISSUES = "on";
await send("pin", { "x-admin": random() });
await send("admit", { "x-issue": "1" }, f.raw);
for (const change of [
  { projectID: "other" },
  { keyID: "wrong" },
  { ciphertextBytes: 8454145 },
  { zipBytes: 8388609 },
  { filename: "../f" },
])
  await send(
    "admit",
    issue,
    Buffer.from(JSON.stringify({ ...f.obj, ...change })),
  );
await send(
  "admit",
  issue,
  Buffer.from('{"version":1,' + f.raw.toString().slice(1)),
);
await send("admit", issue, Buffer.alloc(16385, 32));
const expired = await mint();
inbox.put("pin", { ...inbox.get("pin"), until: 0 });
await send("admit", { "x-pin": expired }, f.raw);
const pin = await mint();
e.BUDGET = "1";
await send("admit", { "x-pin": pin }, f.raw);
e.BUDGET = "33554432";
const attempts = await Promise.all(
  [f, fixture()].map((t) =>
    inbox.fetch(
      new Request("https://test/admit", {
        method: "POST",
        body: t.raw,
        headers: { "x-pin": pin, "content-length": String(t.raw.length) },
      }),
    ),
  ),
);
assert.deepEqual(attempts.map((r) => r.status).sort(), [200, 403]);
await send("admit", { "x-pin": pin }, fixture().raw);
assert.equal(writes, 0);
async function begin(t, num) {
  const { grant } = await send("admit", { "x-issue": String(num) }, t.raw, 200);
  return { "x-id": t.id, "x-grant": grant };
}
const t = fixture(8454144);
t.raw = Buffer.concat([t.raw, Buffer.alloc(16384 - t.raw.length, 32)]);
const h = await begin(t, 2);
await send("admit", { "x-issue": "9" }, fixture().raw);
await send("admit", issue, fixture().raw);
const first = { ...h, "x-offset": "0" };
await send("unit", first, t.data.subarray(0, 262145));
await send(
  "unit",
  { ...first, "content-length": "262144" },
  t.data.subarray(0, 262143),
);
await send(
  "unit",
  { ...first, "content-length": "262144" },
  t.data.subarray(0, 262145),
);
await send(
  "unit",
  { ...first, "x-grant": random() },
  t.data.subarray(0, 262144),
);
assert.equal(writes, 0);
for (let n = 0; n < t.data.length; n += 262144)
  await send(
    "unit",
    { ...h, "x-offset": String(n) },
    t.data.subarray(n, n + 262144),
    200,
  );
await send("unit", first, t.data.subarray(0, 262144));
const finish = { ...h, "x-content-hash": contentHash(t.data) };
await send("finish", finish, null, 200);
await send("finish", finish, null, 200);
assert.equal(files.size, 2);
assert.deepEqual(files.get("/Reports/" + t.obj.filename), t.data);
assert.deepEqual(files.get("/Reports/" + t.id + ".receipt.json"), t.raw);
for (const mode of ["reject", "lost"]) {
  const a = fixture(),
    auth = await begin(a, mode === "reject" ? 3 : 4);
  const headers = { ...auth, "x-offset": "0" };
  if (mode === "reject") fail = mode;
  await send("unit", headers, a.data, mode === "reject" ? 403 : 200);
  if (mode === "lost") {
    fail = mode;
    await send("finish", { ...auth, "x-content-hash": contentHash(a.data) });
  }
  const count = writes;
  await send("unit", headers, a.data);
  await send("finish", { ...auth, "x-content-hash": contentHash(a.data) });
  assert.equal(writes, count);
  assert.equal(inbox.get(a.id).state, "uncertain");
  fail = "";
}
console.log(
  "Standard admission, limits, exact writes and uncertain outcomes passed",
);
const small = fixture();
const good = await begin(small, 5);
const short = { ...good, "x-offset": "0" };
const prior = writes;
e.ISSUES = "off";
await send("unit", short, small.data);
e.ISSUES = "on";
await send("unit", short, Buffer.alloc(small.data.length));
assert.equal(writes, prior);
await send("unit", short, small.data, 200);
await send("finish", { ...good, "x-content-hash": random() });
assert.equal(files.has("/Reports/" + small.id + ".receipt.json"), false);
assert.throws(() =>
  receipt(
    Buffer.from(
      JSON.stringify(f.obj).replace('"version"', '"version":1,"version"'),
    ),
    e,
  ),
);
e.REPO = "other/repo";
await send("admit", { "x-issue": "8" }, fixture().raw);
console.log("Channel shutdown, hash mismatch and repository isolation passed");
