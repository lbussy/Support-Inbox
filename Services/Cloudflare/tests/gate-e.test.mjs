import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { randomBytes } from 'node:crypto';
import worker, { QualificationControl } from '../src/gate-e.mjs';

const key = () => randomBytes(32).toString('hex');
const base = 'https://wsprrypi.invalid/';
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
  const env = { PROJECT: 'wsprrypi', MODE: 'control-only', PROBE_KEY: key(), STOP_KEY: key(),
    CAMPAIGN_START_MS: String(Date.now() - 2000), START_MS: String(Date.now() - 1000), END_MS: String(Date.now() + 50000),
    CONTROL: {
      idFromName(name) { calls++; return name; },
      get(id) {
        if (id !== 'wsprrypi-qualification-e') throw Error();
        return { fetch(url, init) {
          assert.deepEqual(Object.keys(init.headers), ['x-control']);
          return new QualificationControl({ storage }, env).fetch(new Request(url, init));
        } };
      },
    },
  };
  const send = (path, secret = env.PROBE_KEY, options = {}) => worker.fetch(new Request(base + path,
    { method: 'POST', headers: { 'x-control': secret, 'x-ignored': 'discard' }, ...options }), env);
  return { env, storage, send, calls: () => calls };
}

test('Gate E fails closed before forwarding wrong routes, keys, projects, bodies and windows', async () => {
  const { env, send, calls } = setup();
  for (const url of ['https://qrssmac.invalid/probe', 'http://wsprrypi.invalid/probe', 'https://wsprrypi.invalid:8443/probe']) {
    const request = new Request(url, { method: 'POST', headers: { 'x-control': env.PROBE_KEY } });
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
