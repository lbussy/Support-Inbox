// Gate E control plane only. No intake, outbound fetch, or arm/reset endpoint.
// The approved account label is supplied at runtime. No wildcard or preview hosts.
function endpoint(env) {
  const label = env.ACCOUNT_SUBDOMAIN;
  if (typeof label !== 'string' || !/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label)) return null;
  return 'https://wsprrypi-support-qualification.' + label + '.workers.dev';
}
const singleton = 'wsprrypi-qualification-e';
const denied = stage => new Response(null, { status: 403, headers: {
  'cache-control': 'no-store', ...(stage ? { 'x-gate-stage': stage } : {}),
} });
const token = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
const timestamp = value => typeof value === 'string' && /^[1-9][0-9]{12}$/.test(value) ? Number(value) : NaN;

function authorized(request, env) {
  const origin = endpoint(env);
  if (!origin) return false;
  const start = timestamp(env.START_MS), end = timestamp(env.END_MS);
  const first = timestamp(env.CAMPAIGN_START_MS);
  const now = Date.now();
  const stop = request.url === origin + '/stop';
  if (!(env.PROJECT === 'wsprrypi' && env.MODE === 'control-only' &&
    first <= start && end <= first + 28 * 86400000 &&
    start <= now && now < end && end - start <= 3600000 &&
    (stop || request.url === origin + '/probe') && request.method === 'POST' &&
    (stop || token(env.PROBE_KEY)) && token(env.STOP_KEY) && env.PROBE_KEY !== env.STOP_KEY)) return false;
  const header = request.headers.get('authorization');
  if (header?.length !== 71 || !header.startsWith('Bearer ')) return false;
  const supplied = header.slice(7);
  if (!token(supplied)) return false;
  const expected = stop ? env.STOP_KEY : env.PROBE_KEY;
  let diff = 0;
  for (let i = 0; i < 64; i++) diff |= supplied.charCodeAt(i) ^ expected.charCodeAt(i);
  return diff === 0;
}

// Authenticate before touching input. One read must prove immediate EOF.
// Never drain a payload or wait for an untrusted cancellation handler.
async function emptyInput(request) {
  if (request.headers.has('transfer-encoding') ||
      (request.headers.get('content-length') ?? '0') !== '0' || request.bodyUsed) return false;
  if (request.body === null) return true;
  let reader, timer;
  try {
    reader = request.body.getReader();
    const result = await Promise.race([
      reader.read(),
      new Promise(resolve => { timer = setTimeout(() => resolve(null), 1000); }),
    ]);
    return result?.done === true && result.value === undefined;
  } catch {
    return false;
  } finally {
    clearTimeout(timer);
    if (reader) {
      reader.cancel().catch(() => {});
      reader.releaseLock();
    }
  }
}

export default {
  async fetch(request, env) {
    try {
      if (!authorized(request, env)) return denied();
      if (!await emptyInput(request)) return denied('edge-framing');
      if (!authorized(request, env)) return denied();
      const id = env.CONTROL.idFromName(singleton);
      const response = await env.CONTROL.get(id).fetch(request.url, {
        method: 'POST', redirect: 'manual', headers: { authorization: request.headers.get('authorization') },
      });
      return authorized(request, env) ? response : denied();
    } catch { return denied(authorized(request, env) ? 'dispatch' : null); }
  },
};

export class QualificationControl {
  constructor(state, env) {
    this.storage = state.storage;
    this.env = env;
  }

  async fetch(request) {
    try {
      const env = this.env;
      if (!authorized(request, env)) return denied();
      if (!await emptyInput(request)) return denied('object-framing');
      if (!authorized(request, env)) return denied();
      // A continuation authenticates in its own window but pins the original ledger.
      const resume = env.LEDGER_START_MS !== undefined;
      const ledgerStart = resume ? timestamp(env.LEDGER_START_MS) : timestamp(env.START_MS);
      const ledgerEnd = resume ? ledgerStart + 600000 : timestamp(env.END_MS);
      if (resume && !(ledgerStart >= timestamp(env.CAMPAIGN_START_MS) &&
          ledgerEnd <= timestamp(env.START_MS))) return denied('window-mismatch');
      const sql = this.storage.sql;
      const stop = request.url === endpoint(env) + '/stop';
      const result = this.storage.transactionSync(() => {
        // Initialize once. A missing row in an existing table must not reset the stop latch.
        if (!sql.exec("SELECT count(*) AS n FROM sqlite_master WHERE type='table' AND name='gate'").one().n) {
          if (resume) return 'window-mismatch';
          sql.exec('CREATE TABLE gate (id INTEGER PRIMARY KEY CHECK(id=1), campaign TEXT, start TEXT, end_at TEXT, probes INTEGER, stopped INTEGER)');
          sql.exec('INSERT INTO gate VALUES (1, ?, ?, ?, 0, 0)', env.CAMPAIGN_START_MS, env.START_MS, env.END_MS);
        }
        const row = sql.exec('SELECT * FROM gate WHERE id=1').one();
        if (resume && (row.campaign !== env.CAMPAIGN_START_MS || row.start !== String(ledgerStart) ||
            row.end_at !== String(ledgerEnd))) return 'window-mismatch';
        // Stop stays available independently of the probe allowance.
        if (stop) {
          if (!row.stopped) sql.exec('UPDATE gate SET stopped=1 WHERE id=1');
          return 'stopped';
        }
        if (!resume && (row.campaign !== env.CAMPAIGN_START_MS || row.start !== env.START_MS || row.end_at !== env.END_MS)) return 'window-mismatch';
        if (row.stopped !== 0 || !Number.isInteger(row.probes) || row.probes < (resume ? 1 : 0) || row.probes >= 3) return null;
        sql.exec('UPDATE gate SET probes=probes+1 WHERE id=1');
        return 'control-only';
      });
      if (result === 'window-mismatch' && authorized(request, env)) return denied('window-mismatch');
      if (!result || !authorized(request, env)) return denied();
      return Response.json({ state: result }, { headers: { 'cache-control': 'no-store' } });
    } catch { return denied(authorized(request, this.env) ? 'storage' : null); }
  }
}
