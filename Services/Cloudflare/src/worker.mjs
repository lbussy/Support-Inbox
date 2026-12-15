import { createPrivateKey } from 'node:crypto';
import { digest, equal, MiB, requireThat } from './contract.mjs';
import { Ledger } from './ledger.mjs';
import { Coordinator, bounded } from './coordinator.mjs';
import { Provider } from './provider.mjs';

const fail = () => new Response(null, { status: 403 });
const reply = data => Response.json(data, { headers: { 'cache-control': 'no-store' } });
const routes = ['admit', 'unit', 'complete', 'renew', 'cancel', 'record', 'reconcile', 'accounting'];
// Synthetic offline inputs only. Never refresh an old observation by issuing a request.
export function capacity(snapshot, project, now) {
  const { measured, free, beta, growth, extra } = snapshot;
  requireThat(snapshot.project === project && Number.isSafeInteger(measured) &&
    measured > 0 && measured <= now && now - measured <= 60000);
  requireThat([free, beta, growth, extra].every(n => Number.isSafeInteger(n) && n >= 0 && n <= 2048));
  const available = free - beta - growth - extra;
  requireThat(available > 0);
  return { measured, free: available * MiB };
}

function authorize(request, env) {
  const secrets = [env.DRIVER, env.OPERATOR, env.PROOF, env.SOURCE, env.WRITER];
  requireThat(secrets.every(digest) && new Set(secrets).size === secrets.length);
  requireThat(env.TARGET === 'regression' || (env.TARGET === 'wsprrypi' && env.PROJECT === 'wsprrypi'));
  const url = new URL(request.url);
  const route = url.pathname.slice(1);
  requireThat(['wsprrypi', 'qrssmac'].includes(env.PROJECT) &&
    ['controls', 'pilot'].includes(env.TRIAL) &&
    url.origin === 'https://' + env.PROJECT + '.invalid' && env.MODE === 'offline-v1' && Date.now() < Number(env.EXPIRES) &&
    env.STORE && env.LEDGER && request.method === 'POST' &&
    routes.includes(route) && !url.search && !url.hash && !request.headers.has('content-encoding'));
  const fields = {
    admit: ['project', 'hash', 'source', 'nonce', 'expires', 'proof'],
    unit: ['project', 'id', 'grant', 'offset'], record: ['id'], reconcile: ['id'], accounting: [],
  }[route] ?? ['project', 'id', 'grant'];
  for (const [name, value] of request.headers) {
    if (name.startsWith('x-') && name !== 'x-access')
      requireThat(fields.includes(name.slice(2)) && value.length <= 128);
  }
  if (!['accounting', 'record', 'reconcile'].includes(route))
    requireThat(request.headers.get('x-project') === env.PROJECT);
  const admin = ['record', 'reconcile', 'accounting'].includes(route);
  requireThat(equal(request.headers.get('x-access'), admin ? env.OPERATOR : env.DRIVER));
  return route;
}

export default {
  async fetch(request, env) {
    try {
      authorize(request, env);
      return await env.LEDGER.get(env.LEDGER.idFromName('phase7-' + env.PROJECT)).fetch(request);
    } catch { return fail(); }
  },
};

function database(storage) {
  const exec = (sql, ...args) => storage.sql.exec(sql, ...args);
  return {
    exec,
    transaction: fn => storage.transactionSync(fn),
    prepare: sql => ({
      run: (...args) => exec(sql, ...args),
      all: (...args) => exec(sql, ...args).toArray(),
      get: (...args) => exec(sql, ...args).toArray()[0],
    }),
  };
}

async function receipt(request) {
  const length = Number(request.headers.get('content-length'));
  requireThat(Number.isSafeInteger(length) && length > 0 && length <= 16384);
  return bounded(request.body, length, AbortSignal.any([request.signal, AbortSignal.timeout(5000)]));
}

export class Intake {
  constructor(state, env) {
    this.env = env;
    const cutoff = Number(env.EXPIRES);
    const projects = new Map([[env.PROJECT, env.PROJECT + '-bundle-2026-01']]);
    this.policy = {
      get enabled() { return Date.now() < cutoff; },
      projects, project: env.PROJECT, stage: env.TRIAL, anonymous: true,
      issues: new Map([['https://github.com/WsprryPi/WsprryPi/issues/123',
        { open: true, locked: false, pullRequest: false, denied: false, limit: 4, expires: Number(env.EXPIRES) }]]),
      free: 0, measured: 0 };
    this.ledger = new Ledger(database(state.storage), { proof: env.PROOF, source: env.SOURCE },
      this.policy, () => Date.now());
    const signing = createPrivateKey({ key: Buffer.from(env.SIGNING, 'base64'), type: 'pkcs8', format: 'der' });
    const snapshot = JSON.parse(Buffer.from(env.RESERVES, 'base64'));
    this.checkCapacity = () => capacity(snapshot, env.PROJECT, Date.now());
    const provider = new Provider(env.STORE, env.WRITER, this.ledger.namespace, env.PROJECT, () => {
      requireThat(this.policy.enabled);
      this.checkCapacity();
    });
    this.api = new Coordinator(this.ledger, provider, signing);
  }

  async fetch(request) {
    try {
      const route = authorize(request, this.env);
      const header = key => request.headers.get('x-' + key);
      const project = header('project'), id = header('id'), grant = header('grant');
      const api = this.api;
      if (!['unit', 'admit', 'complete'].includes(route)) requireThat(!request.body);
      if (route === 'accounting') return reply(this.ledger.accounting(true));
      if (route === 'record') return reply(await api.record(id));
      if (route === 'reconcile') return reply({ state: await api.reconcile(id) });
      if (route === 'admit') {
        const raw = await receipt(request);
        const providerHash = header('hash');
        const origin = header('source'), nonce = header('nonce'), expires = Number(header('expires'));
        const tag = header('proof');
        requireThat(digest(origin));
        Object.assign(this.policy, this.checkCapacity());
        return reply(this.ledger.admit({ project, receipt: raw, providerHash, proof: { nonce, expires, tag } }, origin));
      }
      if (route === 'unit') {
        requireThat(/^(0|[1-9][0-9]{0,8})$/.test(header('offset')));
        return reply(await api.transfer(id, project, grant, Number(header('offset')), request.body, request.signal));
      }
      if (route === 'complete') return reply(await api.complete(id, project, grant, await receipt(request), request.signal));
      if (route === 'renew') return reply({ until: this.ledger.renew(id, project, grant) });
      requireThat(route === 'cancel');
      this.ledger.cancel(id, project, grant);
      return reply({ cancelled: true });
    } catch { return fail(); }
  }
}
