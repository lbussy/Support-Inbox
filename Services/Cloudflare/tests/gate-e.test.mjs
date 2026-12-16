import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { randomBytes } from 'node:crypto';
import worker, { QualificationControl } from '../src/gate-e.mjs';

const key = () => randomBytes(32).toString('hex');
const base = 'https://wsprrypi-support-qualification.offline-test.workers.dev/';
function setup() {
  const db = new DatabaseSync(':memory:');
  const storage = {
    sql: { exec(query, ...args) {
      const statement = db.prepare(query);
      if (query.startsWith('SELECT')) return { one: () => statement.get() };
      statement.run(...args);
    } },
    transactionSync(fn) {
      db.exec('BEGIN');
      try { const state = fn(); db.exec('COMMIT'); return state; }
      catch (error) { db.exec('ROLLBACK'); throw error; }
    },
  };
  let calls = 0;
  const env = { ACCOUNT_SUBDOMAIN: 'offline-test', PROJECT: 'wsprrypi', MODE: 'control-only', PROBE_KEY: key(), STOP_KEY: key(),
    CAMPAIGN_START_MS: String(Date.now() - 2000), START_MS: String(Date.now() - 1000), END_MS: String(Date.now() + 50000),
    CONTROL: {
      idFromName(name) { calls++; return name; },
      get(id) {
        if (id !== 'wsprrypi-qualification-e') throw Error();
        return { fetch(url, init) {
          assert.deepEqual(Object.keys(init.headers), ['authorization']);
          return new QualificationControl({ storage }, env).fetch(new Request(url, init));
        } };
      },
    },
  };
  const send = (path, secret = env.PROBE_KEY, options = {}) => worker.fetch(new Request(base + path,
    { method: 'POST', headers: { authorization: 'Bearer ' + secret, 'x-ignored': 'discard' }, ...options }), env);
  return { env, storage, send, calls: () => calls };
}

test('Gate E fails closed before forwarding wrong routes, keys, projects, bodies and windows', async () => {
  const { env, send, calls } = setup();
  for (const url of [base.replace('https:', 'http:') + 'probe', base.slice(0, -1) + ':8443/probe',
    base.replace('offline-test', 'other') + 'probe', base.replace('wsprrypi', 'preview-wsprrypi') + 'probe',
    base.replace('workers.dev', 'workers.dev.invalid') + 'probe', 'https://wsprrypi.invalid/probe']) {
    const request = new Request(url, { method: 'POST', headers: { authorization: 'Bearer ' + env.PROBE_KEY } });
    assert.equal((await worker.fetch(request, env)).status, 403);
  }
  for (const route of ['admit','complete','unit','record','accounting','reset','probe?x=1','stop'])
    assert.equal((await send(route)).status, 403);
  for (const options of [{ body: 'x' }, { method: 'GET' }, { headers: {} }])
    assert.equal((await send('probe', env.PROBE_KEY, options)).status, 403);
  const original = { ...env };
  for (const change of [{ PROBE_KEY: undefined }, { STOP_KEY: env.PROBE_KEY }, { STOP_KEY: '' },
    { PROJECT: 'qrssmac' }, { MODE: 'offline-v1' }, { START_MS: undefined }, { CAMPAIGN_START_MS: undefined },
    { CAMPAIGN_START_MS: String(Date.now() - 28 * 86400000) }, { END_MS: 'Infinity' },
    { START_MS: String(Date.now() + 10000) }, { END_MS: String(Date.now() - 1) },
    { END_MS: String(Number(env.START_MS) + 3600001) }]) {
    Object.assign(env, original, change);
    assert.equal((await send('probe')).status, 403);
  }
  assert.equal(calls(), 0);
});

test('Gate E rejects unauthenticated traffic before object lookup', async () => {
  const { env, send, calls } = setup();
  const secret = env.PROBE_KEY;
  for (const headers of [{}, { 'x-control': secret }, { authorization: secret },
    { authorization: 'Basic ' + secret }, { authorization: 'Bearer ' + key() },
    { authorization: 'Bearer ' + secret.slice(1) }, { authorization: 'Bearer ' + secret + '0' },
    [['authorization', 'Bearer ' + secret], ['authorization', 'Bearer ' + secret]]]) {
    const response = await send('probe', secret, { headers });
    assert.equal(response.status, 403);
    assert.equal(response.headers.get('cache-control'), 'no-store');
    assert.equal(await response.text(), '');
  }
  for (const label of [undefined, '', 'other', 'offline-test.', 'a.b', '-bad', '*']) {
    env.ACCOUNT_SUBDOMAIN = label;
    assert.equal((await send('probe')).status, 403);
  }
  assert.equal(calls(), 0);
});

test('Gate E keeps a single window and probe bound across instance replacement', async () => {
  const { env, send } = setup();
  assert.equal((await send('probe')).status, 200);
  const campaign = env.CAMPAIGN_START_MS;
  env.CAMPAIGN_START_MS = String(Number(campaign) + 1);
  assert.equal((await send('probe')).status, 403);
  env.CAMPAIGN_START_MS = campaign;
  const end = env.END_MS;
  env.END_MS = String(Number(end) + 1);
  assert.equal((await send('probe')).status, 403);
  env.END_MS = end;
  assert.equal((await send('probe')).status, 200);
  assert.equal((await send('probe')).status, 200);
  assert.equal((await send('probe')).status, 403);
  assert.deepEqual(await (await send('stop', env.STOP_KEY)).json(), { state: 'stopped' });
});

test('Gate E never reinitializes a missing stop record', async () => {
  const { env, storage, send } = setup();
  assert.equal((await send('stop', env.STOP_KEY)).status, 200);
  storage.sql.exec('DELETE FROM gate');
  assert.equal((await send('probe')).status, 403);
  assert.equal((await send('stop', env.STOP_KEY)).status, 403);
});

test('Gate E denies a result that crosses the access deadline', async t => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  const { env, send } = setup();
  const original = env.CONTROL.get;
  let innerStatus;
  env.CONTROL.get = id => ({ async fetch(...args) {
    const response = await original(id).fetch(...args);
    innerStatus = response.status;
    t.mock.timers.tick(50000);
    return response;
  } });
  assert.equal((await send('probe')).status, 403);
  assert.equal(innerStatus, 200);
});

test('Gate E allows operator shutdown after probe credential removal', async () => {
  const { env, send } = setup();
  const probe = env.PROBE_KEY;
  delete env.PROBE_KEY;
  assert.equal((await send('stop', env.STOP_KEY)).status, 200);
  env.PROBE_KEY = probe;
  assert.equal((await send('probe')).status, 403);
});

test('Gate E shutoff survives restart, credential replacement, and reconfiguration', async () => {
  const { env, send, storage } = setup();
  assert.equal((await send('stop', env.STOP_KEY)).status, 200);
  env.PROBE_KEY = key();
  assert.equal((await send('probe')).status, 403);
  env.START_MS = String(Number(env.START_MS) + 1);
  assert.equal((await send('probe')).status, 403);
  assert.equal((await send('stop', env.STOP_KEY)).status, 200);
  storage.transactionSync = () => { throw Error('unavailable'); };
  assert.equal((await send('stop', env.STOP_KEY)).status, 403);
});

test('Diagnostic codes require the correct key and reveal no exception text', async () => {
  const { send, env, storage, calls } = setup();
  async function stage(secret, options, expected) {
    const response = await send('probe', secret, options);
    assert.equal(response.status, 403);
    assert.equal(response.headers.get('x-gate-stage'), expected);
    assert.equal(await response.text(), '');
  }
  await stage(key(), {body:'x'}, null);
  await stage(env.PROBE_KEY, {body:'x'}, 'edge-framing');
  assert.equal(calls(), 0);
  storage.transactionSync = () => { throw Error('private'); };
  await stage(env.PROBE_KEY, {}, 'storage');
  env.CONTROL.get = () => { throw Error('private'); };
  await stage(env.PROBE_KEY, {}, 'dispatch');
  await stage(key(), {}, null);
});

test('Empty streams pass, contradictory framing and payload bytes fail before dispatch', async () => {
  const { send, env, calls } = setup();
  const post = (headers, body) => send('probe', env.PROBE_KEY, {
    headers: { authorization: 'Bearer ' + env.PROBE_KEY, ...headers }, body, duplex: 'half',
  });
  for (const length of ['1', '00', '0, 0', '-1'])
    assert.equal((await post({'content-length':length})).status, 403);
  assert.equal((await post({'transfer-encoding':'chunked'})).status, 403);
  assert.equal((await post({'content-length':'0'}, 'x')).status, 403);
  assert.equal((await post({}, new ReadableStream({start(c) { c.error(Error()); }}))).status, 403);
  assert.equal(calls(), 0);
  for (const headers of [{}, {'content-length':'0'}])
    assert.equal((await post(headers, new ReadableStream({start(c) { c.close(); }}))).status, 200);
});

test('Stalled body is cancelled without waiting for cancellation', {timeout: 3000}, async () => {
  const { send, env, calls } = setup();
  let cancelled = false;
  const body = new ReadableStream({cancel() { cancelled = true; return new Promise(() => {}); }});
  assert.equal((await send('probe', env.PROBE_KEY, { body, duplex: 'half' })).status, 403);
  assert.equal(cancelled, true);
  assert.equal(calls(), 0);
});

test('A mismatched key never reads input and expiry during EOF blocks forwarding', async t => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  const { env, send, calls } = setup();
  let reads = 0;
  const input = () => new ReadableStream({ pull(controller) {
    reads++;
    t.mock.timers.tick(50000);
    controller.close();
  } }, { highWaterMark: 0 });
  assert.equal((await send('probe', key(), {body:input(), duplex:'half'})).status, 403);
  assert.equal(reads, 0);
  assert.equal((await send('probe', env.PROBE_KEY, {body:input(), duplex:'half'})).status, 403);
  assert.equal(reads, 1);
  assert.equal(calls(), 0);
});

test('Object independently checks the stream before changing the stop latch', async () => {
  const { env, storage, send } = setup();
  const object = new QualificationControl({storage}, env);
  const stop = body => object.fetch(new Request(base + 'stop', {
    method:'POST', body, duplex:'half',
    headers: {authorization:'Bearer ' + env.STOP_KEY, 'content-length':'0'},
  }));
  assert.equal((await stop('x')).status, 403);
  assert.equal((await send('probe')).status, 200);
  assert.equal((await stop(new ReadableStream({start(c) { c.close(); }}))).status, 200);
  assert.equal((await send('probe')).status, 403);
});

test('Continuation retains original window, counter, and irreversible shutdown', async t => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
  const { env, send, storage } = setup();
  env.END_MS = String(Number(env.START_MS) + 600000);
  const row = () => storage.sql.exec('SELECT * FROM gate WHERE id=1').one();
  assert.equal((await send('probe')).status, 200);
  const initial = row();
  t.mock.timers.tick(600000);
  env.PROBE_KEY = key();
  env.STOP_KEY = key();
  env.LEDGER_START_MS = env.START_MS;
  env.START_MS = env.END_MS;
  env.END_MS = String(Number(env.START_MS) + 600000);
  const pin = env.LEDGER_START_MS;
  env.LEDGER_START_MS = String(Number(pin) - 1);
  assert.equal((await send('probe')).status, 403);
  assert.equal((await send('stop', env.STOP_KEY)).status, 403);
  assert.deepEqual(row(), initial);
  env.LEDGER_START_MS = pin;
  assert.equal((await send('probe')).status, 200);
  assert.equal(row().probes, 2);
  assert.equal(row().start, pin);
  assert.equal((await send('probe')).status, 200);
  assert.equal((await send('probe')).status, 403);
  for (let i = 0; i < 2; i++) assert.equal((await send('stop', env.STOP_KEY)).status, 200);
  assert.equal(row().stopped, 1);
  assert.equal(row().probes, 3);
  assert.equal((await send('probe')).status, 403);
});

test('Continuation cannot initialize missing storage', async () => {
  const { env, storage, send } = setup();
  env.LEDGER_START_MS = String(Number(env.START_MS) - 600000);
  env.CAMPAIGN_START_MS = env.LEDGER_START_MS;
  assert.equal((await send('probe')).status, 403);
  assert.equal((await send('stop', env.STOP_KEY)).status, 403);
  assert.equal(storage.sql.exec("SELECT count(*) AS n FROM sqlite_master WHERE name='gate'").one().n, 0);
});
