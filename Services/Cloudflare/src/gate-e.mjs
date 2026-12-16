// Gate E control plane only. No intake, outbound fetch, or arm/reset endpoint.
const origin = 'https://wsprrypi.invalid';
const singleton = 'wsprrypi-qualification-e';
const denied = () => new Response(null, { status: 403 });
const token = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
const timestamp = value => typeof value === 'string' && /^[1-9][0-9]{12}$/.test(value) ? Number(value) : NaN;

function authorized(request, env) {
  const start = timestamp(env.START_MS), end = timestamp(env.END_MS);
  const first = timestamp(env.CAMPAIGN_START_MS);
  const now = Date.now();
  const stop = request.url === origin + '/stop';
  if (!(env.PROJECT === 'wsprrypi' && env.MODE === 'control-only' &&
    first <= start && end <= first + 28 * 86400000 &&
    start <= now && now < end && end - start <= 3600000 &&
    (stop || request.url === origin + '/probe') && request.method === 'POST' &&
    !request.body && !request.headers.has('transfer-encoding') &&
    (request.headers.get('content-length') ?? '0') === '0' &&
    (stop || token(env.PROBE_KEY)) && token(env.STOP_KEY) && env.PROBE_KEY !== env.STOP_KEY)) return false;
  const supplied = request.headers.get('x-control');
  if (!token(supplied)) return false;
  const expected = stop ? env.STOP_KEY : env.PROBE_KEY;
  let diff = 0;
  for (let i = 0; i < 64; i++) diff |= supplied.charCodeAt(i) ^ expected.charCodeAt(i);
  return diff === 0;
}

export default {
  async fetch(request, env) {
    try {
      if (!authorized(request, env)) return denied();
      const id = env.CONTROL.idFromName(singleton);
      const response = await env.CONTROL.get(id).fetch(request.url, {
        method: 'POST', redirect: 'manual', headers: { 'x-control': request.headers.get('x-control') },
      });
      return authorized(request, env) ? response : denied();
    } catch { return denied(); }
  },
};

export class QualificationControl {
  constructor(state, env) {
    this.storage = state.storage;
    this.env = env;
  }

  fetch(request) {
    try {
      const env = this.env;
      if (!authorized(request, env)) return denied();
      const sql = this.storage.sql;
      const stop = request.url === origin + '/stop';
      const result = this.storage.transactionSync(() => {
        // Initialize once. A missing row in an existing table must not reset the stop latch.
        if (!sql.exec("SELECT count(*) AS n FROM sqlite_master WHERE type='table' AND name='gate'").one().n) {
          sql.exec('CREATE TABLE gate (id INTEGER PRIMARY KEY CHECK(id=1), campaign TEXT, start TEXT, end_at TEXT, probes INTEGER, stopped INTEGER)');
          sql.exec('INSERT INTO gate VALUES (1, ?, ?, ?, 0, 0)', env.CAMPAIGN_START_MS, env.START_MS, env.END_MS);
        }
        const row = sql.exec('SELECT * FROM gate WHERE id=1').one();
        // Stop stays available independently of the probe allowance.
        if (stop) {
          if (!row.stopped) sql.exec('UPDATE gate SET stopped=1 WHERE id=1');
          return 'stopped';
        }
        if (row.campaign !== env.CAMPAIGN_START_MS || row.start !== env.START_MS || row.end_at !== env.END_MS ||
            row.stopped !== 0 || !Number.isInteger(row.probes) || row.probes < 0 || row.probes >= 3) return null;
        sql.exec('UPDATE gate SET probes=probes+1 WHERE id=1');
        return 'control-only';
      });
      if (!result || !authorized(request, env)) return denied();
      return Response.json({ state: result }, { headers: { 'cache-control': 'no-store' } });
    } catch { return denied(); }
  }
}
