import { createPrivateKey } from 'node:crypto';
import { digest, equal, requireThat, sha, declaration } from '../src/contract.mjs';
import { Coordinator, bounded } from '../src/coordinator.mjs';
import { Ledger } from '../src/ledger.mjs';
import { Provider } from '../src/provider.mjs';
import { project, sizes, namespace, origin, limit, observation, folder, issue } from './shared.mjs';

const deny = () => new Response(null, { status: 403, headers: { 'cache-control': 'no-store' } });
const ok = value => Response.json(value, { headers: { 'cache-control': 'no-store' } });
const fields = { ready: [], admit: ['hash', 'nonce', 'expires', 'proof'], unit: ['id', 'grant', 'offset'],
  complete: ['id', 'grant'], record: ['id'], advance: ['id'], stop: [] };

function live(env) {
  const start = Number(env.START), end = Number(env.END), first = Number(env.FIRST);
  return [first, start, end].every(Number.isSafeInteger) && first > 0 && first <= start &&
    start <= Date.now() && Date.now() < end && end <= start + 7200000 && end <= first + 28 * 86400000;
}

export function authorize(request, env) {
  const route = new URL(request.url).pathname.slice(1);
  requireThat(env.MODE === 'wsprrypi-f1' && live(env) && request.method === 'POST' &&
    Object.hasOwn(fields, route) && request.url === origin(env) + '/' + route);
  const auth = request.headers.get('authorization');
  const keys = [env.DRIVER, env.OPERATOR, env.PROOF, env.SOURCE, env.CAPACITY, env.ACCESS];
  requireThat(keys.every(digest) && new Set(keys).size === keys.length &&
    auth?.startsWith('Bearer ') && equal(auth.slice(7), env.ACCESS));
  const admin = ['ready','record','advance','stop'].includes(route);
  requireThat(equal(request.headers.get('x-access'), admin ? env.OPERATOR : env.DRIVER) &&
    !request.headers.has('content-encoding'));
  for (const name of fields[route]) {
    const value = request.headers.get('x-' + name);
    requireThat(value && value.length <= 128);
  }
  return route;
}

export default {
  async fetch(request, env) {
    try {
      authorize(request, env);
      return await env.PILOT.get(env.PILOT.idFromName('wsprrypi-f1')).fetch(request);
    } catch { return deny(); }
  },
};

const routes = new Map(['upload_session/start','upload_session/append_v2','upload_session/finish','upload']
  .map(name => ['https://content.invalid/2/files/' + name, 'https://content.dropboxapi.com/2/files/' + name]));
routes.set('https://api.invalid/2/files/get_metadata', 'https://api.dropboxapi.com/2/files/get_metadata');

// No reporter-controlled URL, header forwarding, credential refresh, or redirects.
export function writer(env, debit, send = fetch) {
  return { async fetch(url, opts) {
    const target = routes.get(url);
    requireThat(target && opts.method === 'POST' && opts.redirect === 'manual' &&
      opts.headers['x-namespace'] === namespace(env));
    const rpc = url.startsWith('https://api.invalid/');
    const headers = { authorization: 'Bearer ' + env.WRITER, 'content-type': opts.headers['content-type'] };
    if (!rpc) headers['Dropbox-API-Arg'] = opts.headers['Dropbox-API-Arg'];
    debit(rpc ? 0 : opts.body.length);
    return send(target, { ...opts, headers });
  } };
}

export class Pilot {
  constructor(state, env) {
    this.env = env;
    this.storage = state.storage;
    const sql = (q, ...a) => state.storage.sql.exec(q, ...a);
    this.db = { exec: sql, transaction: fn => state.storage.transactionSync(fn),
      prepare: q => ({ run: (...a) => sql(q,...a), all: (...a) => sql(q,...a).toArray(),
        get: (...a) => sql(q,...a).toArray()[0] }) };
    this.pin = sha(JSON.stringify([namespace(env), env.FIRST, env.START, env.END, env.CANARY,
      env.LARGE, env.SIGNING, env.SOURCE, env.PROOF, env.ACCESS, env.OPERATOR, env.DRIVER, env.CAPACITY, env.WRITER, env.LABEL]));
    this.db.transaction(() => {
      if (sql("SELECT name FROM sqlite_master WHERE type='table' AND name='pilot'").toArray().length) return;
      sql('CREATE TABLE pilot(id INTEGER PRIMARY KEY, pin TEXT, stopped INTEGER, calls INTEGER, provider INTEGER, written INTEGER, canary TEXT, ready INTEGER)');
      sql('INSERT INTO pilot VALUES(1,?,0,0,0,0,NULL,0)', this.pin);
    });
    this.read = () => sql('SELECT * FROM pilot WHERE id=1').one();
    const policy = { project, stage: 'pilot', projects: new Map([[project, 'wsprrypi-bundle-2026-01']]),
      get enabled() { return live(env); }, anonymous: false,
      issues: new Map([[issue, { open: true, locked: false, pullRequest: false, denied: false, limit: 2, expires: Number(env.END) }]]) };
    this.policy = policy;
    this.ledger = new Ledger(this.db, { proof: env.PROOF, source: env.SOURCE }, policy, Date.now, namespace(env));
  }

  async fetch(request) {
    try {
      const env = this.env, route = authorize(request, env);
      const get = name => request.headers.get('x-' + name);
      const sql = this.db.exec;
      const active = () => {
        const row = this.read();
        requireThat(row.pin === this.pin && !row.stopped && live(env));
        return row;
      };
      const signal = AbortSignal.any([request.signal, AbortSignal.timeout(12000)]);
      if (['ready','stop','record','advance'].includes(route) && request.body)
        await bounded(request.body, 0, signal);
      if (route === 'stop') {
        requireThat(this.read().pin === this.pin);
        sql('UPDATE pilot SET stopped=1 WHERE id=1');
        return ok({ stopped: true });
      }
      requireThat((route === 'ready' || active().calls > 0) && active().calls < 179 && env.WRITES === 'enabled' && env.WRITER);
      const fresh = () => observation(env, get('capacity'), Date.now());
      fresh();
      sql('UPDATE pilot SET calls=calls+1 WHERE id=1');
      if (route === 'ready') {
        const row = active();
        requireThat(row.calls === 1 && row.provider === 0 && !row.canary && !row.ready);
        return ok({ ready: true, namespace: namespace(env), start: env.START });
      }
      const debit = length => this.db.transaction(() => {
        const row = active();
        fresh();
        requireThat(row.provider < 244 && row.written + length <= limit);
        sql('UPDATE pilot SET provider=provider+1,written=written+? WHERE id=1', length);
      });
      const provider = new Provider(writer(env, debit), env.ACCESS, namespace(env), project,
        active, namespace(env));
      const key = createPrivateKey({ key: Buffer.from(env.SIGNING, 'base64'), type:'pkcs8', format:'der' });
      const api = new Coordinator(this.ledger, provider, key);
      const id = get('id');
      if (route === 'unit') {
        requireThat(/^(0|[1-9]\d{0,7})$/.test(get('offset')));
        return ok(await api.transfer(id, project, get('grant'), Number(get('offset')), request.body, signal));
      }
      if (route === 'record') return ok(await api.record(id));
      if (route === 'advance') {
        requireThat(id === active().canary && !active().ready);
        await api.record(id);
        active();
        sql('UPDATE pilot SET ready=1 WHERE id=1');
        return ok({ ready: true });
      }
      const n = Number(request.headers.get('content-length'));
      requireThat(Number.isSafeInteger(n) && n > 0 && n <= 16384);
      const raw = await bounded(request.body, n, signal);
      active();
      if (route === 'complete') return ok(await api.complete(id, project, get('grant'), raw, signal));
      requireThat(route === 'admit');
      const d = declaration(project, raw, get('hash'), 'wsprrypi-bundle-2026-01');
      const index = active().ready;
      requireThat((index || !active().canary) && d.issue === issue && d.bytes === sizes[index] &&
        equal(sha(JSON.stringify(d)), index ? env.LARGE : env.CANARY));
      debit(0);
      await folder(fetch, env.WRITER, env);
      requireThat(active().ready === index);
      Object.assign(this.policy, fresh());
      const proof = { nonce: get('nonce'), expires: Number(get('expires')), tag: get('proof') };
      const job = this.ledger.admit({ project, receipt: raw, providerHash: get('hash'), proof }, env.SOURCE);
      requireThat(!job.duplicate);
      if (!index) sql('UPDATE pilot SET canary=? WHERE id=1', job.id);
      const { transfer, complete } = job.grants;
      return ok({ id: job.id, grants: { transfer, complete }, unit: job.unit });
    } catch { return deny(); }
  }
}
export { QualificationControl } from '../src/gate-e.mjs';
