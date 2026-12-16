import { createPrivateKey } from 'node:crypto';
import { digest, equal, requireThat, sha, mac, declaration } from './contract.mjs';
import { Coordinator, bounded } from './coordinator.mjs';
import { Ledger } from './ledger.mjs';
import { Provider } from './provider.mjs';
import { project, namespace, origin, limit, observation, folder } from '../pilot/shared.mjs';

const deny = () => new Response(null, { status: 403, headers: { 'cache-control': 'no-store' } });
const ok = value => Response.json(value, { headers: { 'cache-control': 'no-store' } });
const fields = { ready: [], admit: ['source', 'hash', 'nonce', 'expires', 'proof'], unit: ['id', 'grant', 'offset'],
  complete: ['id', 'grant'], record: ['id'], stop: [] };

function live(env) {
  const start = Number(env.START), end = Number(env.END), first = Number(env.FIRST);
  return [first, start, end].every(Number.isSafeInteger) && first > 0 && first <= start &&
    start <= Date.now() && Date.now() < end && (env.MODE === 'intake' || (end <= start + 7200000 && end <= first + 28 * 86400000));
}

export function authorize(request, env) {
  const route = new URL(request.url).pathname.slice(1);
  requireThat(['qualification','intake'].includes(env.MODE) && live(env) && request.method === 'POST' &&
    Object.hasOwn(fields, route) && request.url === origin(env) + '/' + route);
  const auth = request.headers.get('authorization');
  const keys = [env.DRIVER, env.OPERATOR, env.PROOF, env.SOURCE, env.CAPACITY, env.ACCESS];
  requireThat(keys.every(digest) && new Set(keys).size === keys.length &&
    auth?.startsWith('Bearer ') && equal(auth.slice(7), env.ACCESS));
  const admin = ['ready','record','stop'].includes(route);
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
      return await env.INBOX.get(env.INBOX.idFromName('wsprrypi-' + env.MODE)).fetch(request);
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

export class Inbox {
  constructor(state, env) {
    this.env = env;
    this.storage = state.storage;
    const sql = (q, ...a) => state.storage.sql.exec(q, ...a);
    this.db = { exec: sql, transaction: fn => state.storage.transactionSync(fn),
      prepare: q => ({ run: (...a) => sql(q,...a), all: (...a) => sql(q,...a).toArray(),
        get: (...a) => sql(q,...a).toArray()[0] }) };
    const testing = env.MODE === 'qualification';
    this.stage = testing ? 'pilot' : 'intake';
    this.pin = sha(JSON.stringify([namespace(env), env.FIRST]));
    this.db.transaction(() => {
      if (sql("SELECT name FROM sqlite_master WHERE type='table' AND name='control'").toArray().length) return;
      sql('CREATE TABLE control(id INTEGER PRIMARY KEY, pin TEXT, stopped INTEGER, calls INTEGER, provider INTEGER, written INTEGER)');
      sql('INSERT INTO control VALUES(1,?,0,0,0,0)', this.pin);
    });
    this.read = () => sql('SELECT * FROM control WHERE id=1').one();
    const issues = new Map();
    const approved = JSON.parse(env.ISSUES);
    requireThat(Array.isArray(approved) && approved.length <= 100);
    for (const { url, limit, expires } of approved) {
      requireThat(!issues.has(url) && Number.isSafeInteger(expires) && expires <= Number(env.END) &&
        Number.isSafeInteger(limit) && limit >= 1 && limit <= 4);
      issues.set(url, { open:true, locked:false, pullRequest:false, denied:false, limit, expires });
    }
    const policy = { project, stage:this.stage, projects:new Map([[project, env.KEY_ID]]),
      get enabled() { return live(env); }, anonymous:env.ANONYMOUS === 'enabled', issues };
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
      if (['ready','stop','record'].includes(route) && request.body)
        await bounded(request.body, 0, signal);
      if (route === 'stop') {
        requireThat(this.read().pin === this.pin);
        sql('UPDATE control SET stopped=1 WHERE id=1');
        return ok({ stopped: true });
      }
      const testing = this.stage === 'pilot';
      requireThat((!testing || active().calls < 179) && env.WRITES === 'enabled' && env.WRITER);
      active();
      const fresh = () => observation(env, get('capacity'), Date.now());
      fresh();
      sql('UPDATE control SET calls=calls+1 WHERE id=1');
      if (route === 'ready') {
        const row = active();
        if (testing) requireThat(row.provider === 0);
        return ok({ ready: true, namespace: namespace(env), start: env.START });
      }
      const debit = length => this.db.transaction(() => {
        const row = active();
        fresh();
        if (testing) requireThat(row.provider < 244 && row.written + length <= limit);
        sql('UPDATE control SET provider=provider+1,written=written+? WHERE id=1', length);
      });
      const provider = new Provider(writer(env, debit), env.ACCESS, namespace(env), project,
        active, namespace(env), this.stage);
      const key = createPrivateKey({ key: Buffer.from(env.SIGNING, 'base64'), type:'pkcs8', format:'der' });
      const api = new Coordinator(this.ledger, provider, key);
      const id = get('id');
      if (route === 'unit') {
        requireThat(/^(0|[1-9]\d{0,7})$/.test(get('offset')));
        return ok(await api.transfer(id, project, get('grant'), Number(get('offset')), request.body, signal));
      }
      if (route === 'record') return ok(await api.record(id));
      const n = Number(request.headers.get('content-length'));
      requireThat(Number.isSafeInteger(n) && n > 0 && n <= 16384);
      const raw = await bounded(request.body, n, signal);
      active();
      if (route === 'complete') return ok(await api.complete(id, project, get('grant'), raw, signal));
      requireThat(route === 'admit');
      const source = get('source');
      requireThat(digest(source));
      const d = declaration(project, raw, get('hash'), env.KEY_ID);
      const proof = { nonce: get('nonce'), expires: Number(get('expires')), tag: get('proof') };
      // Verify the issuer binding before spending even a metadata request.
      requireThat(digest(proof.nonce) && Number.isSafeInteger(proof.expires) &&
        proof.expires > Date.now() && proof.expires <= Date.now() + 300000 &&
        equal(proof.tag, mac(env.PROOF, 'admit', namespace(env), mac(env.SOURCE, source),
          sha(JSON.stringify(d)), proof.expires, proof.nonce)));
      debit(0);
      await folder(fetch, env.WRITER, env);
      active();
      Object.assign(this.policy, fresh());
      const job = this.ledger.admit({ project, receipt: raw, providerHash: get('hash'), proof }, source);
      requireThat(!job.duplicate);
      const { transfer, complete } = job.grants;
      return ok({ id: job.id, grants: { transfer, complete }, unit: job.unit });
    } catch { return deny(); }
  }
}
