import assert from 'node:assert/strict';
import test from 'node:test';
import worker, { capacity } from '../src/worker.mjs';
import { Provider, fileMetadata } from '../src/provider.mjs';
import { MiB, random, contentHash } from '../src/contract.mjs';
import { partition } from '../src/partition.mjs';
import { lab, fixture, transfer, complete } from './model.mjs';

const project = 'wsprrypi', now = 100000;
const snapshot = { project, measured: now, free: 1414, beta: 64, growth: 32, extra: 16 };
const { root, namespace } = partition(project, 'pilot');
const id = random(16);
const path = root + id + '/wsprrypi-support-ABCD-EFGH-JKMN-' + random(16) + '.tar.gz.age';
const data = Buffer.alloc(1024);
const unit = { id, path, offset: 0, kind: 'unit', length: data.length, hash: contentHash(data) };
const file = { '.tag': 'file', path_display: path, path_lower: path.toLowerCase(),
  content_hash: unit.hash, id: 'id:example', rev: 'abc', size: data.length };
const adapter = (fetch, check = () => {}) => new Provider({ fetch }, random(), namespace, project, check);

test('single target fails closed before dispatch on missing or mismatched deployment binding', async () => {
  let calls = 0;
  const env = { PROJECT: 'qrssmac', MODE: 'offline-v1', TRIAL: 'pilot', EXPIRES: Date.now() + 10000,
    STORE: {}, LEDGER: { idFromName() { calls++; } }, SOURCE: random(), PROOF: random(), WRITER: random(), DRIVER: random(), OPERATOR: random() };
  for (const TARGET of [undefined, 'wsprrypi', 'unknown']) {
    const req = new Request('https://qrssmac.invalid/accounting', { method: 'POST', headers: { 'x-access': env.OPERATOR } });
    assert.equal((await worker.fetch(req, { ...env, TARGET })).status, 403);
  }
  assert.equal(calls, 0);
});

test('wrong origin and overlapping credentials cannot reach the ledger', async () => {
  let calls = 0;
  const env = { PROJECT: project, TARGET: project, MODE: 'offline-v1', TRIAL: 'pilot', EXPIRES: Date.now() + 10000,
    STORE: {}, LEDGER: { idFromName() { calls++; } }, SOURCE: random(), PROOF: random(), WRITER: random(),
    DRIVER: random(), OPERATOR: random() };
  for (const origin of ['http://wsprrypi.invalid', 'https://wsprrypi.invalid:8443', 'https://wsprrypi.invalid']) {
    const req = new Request(origin + '/accounting', { method: 'POST', headers: { 'x-access': env.OPERATOR } });
    const config = origin === 'https://wsprrypi.invalid' ? { ...env, WRITER: env.DRIVER } : env;
    assert.equal((await worker.fetch(req, config)).status, 403);
  }
  assert.equal(calls, 0);
});

test('preserve measurement time and deduct every synthetic liability before ledger admission', () => {
  assert.deepEqual(capacity(snapshot, project, now + 60000), { measured: now, free: 1302 * MiB });
  for (const change of [{ measured: now + 1 }, { measured: now - 60001 }, { free: 112 },
    { project: 'qrssmac' }, { growth: -1 }, { beta: undefined }, { extra: 0.5 }, { free: Infinity }])
    assert.throws(() => capacity({ ...snapshot, ...change }, project, now));
});

test('foreign roots, swapped artifacts, oversized units, stale capacity and cancellation never dispatch', async () => {
  let calls = 0;
  const fetch = () => { calls++; return Response.json({}); };
  assert.throws(() => new Provider({ fetch }, random(), partition('qrssmac', 'pilot').namespace, project, () => {}));
  assert.throws(() => new Provider({ fetch }, random(), partition(project, 'intake').namespace, project, () => {}));
  for (const change of [{ id: random(16) }, { path: path.replace(root, '/Incoming/') },
    { path: path.replace('wsprrypi', 'qrssmac') }, { path: path + '.receipt.json' },
    { path: path + '/../sibling' }, { offset: 1 }, { offset: 25 * MiB, session: 's' },
    { offset: 1024, session: 'bad session' }, { kind: 'delete' }])
    await assert.rejects(adapter(fetch).write({ ...unit, ...change }, data));
  await assert.rejects(adapter(fetch).write({ ...unit, length: 262145 }, Buffer.alloc(262145)));
  await assert.rejects(adapter(fetch, () => capacity(snapshot, project, now + 60001)).write(unit, data));
  await assert.rejects(adapter(fetch).write(unit, data, AbortSignal.abort()));
  assert.equal(calls, 0);
});

test('metadata requires exact identity fields and rejects ambiguous response shapes', async () => {
  assert.equal(fileMetadata(file, path).path, path);
  for (const change of [{ '.tag': 'deleted' }, { path_display: path.toLowerCase() }, { path_lower: path },
    { content_hash: 'bad' }, { rev: '' }, { size: '1024' }, { id: 'foreign' }])
    assert.throws(() => fileMetadata({ ...file, ...change }, path));
  // Keep the JSON valid so rejection must come from the specific boundary under test.
  const json = JSON.stringify(file);
  const atLimit = adapter(() => new Response(json.padEnd(16384)));
  assert.deepEqual(await atLimit.metadata(path), fileMetadata(file, path));
  const malformed = Buffer.concat([Buffer.from(json.slice(0, -1) + ',"note":"'), Buffer.from([255]), Buffer.from('"}')]);
  for (const response of [new Response(json, { status: 302 }), new Response(json, { status: 429 }),
    new Response(json.padEnd(16385)), new Response(malformed),
    Response.json({ ...file, '.tag': undefined })]) {
    let sent;
    const provider = adapter((url, options) => {
      sent = { url, options };
      return response;
    });
    await assert.rejects(provider.metadata(path));
    assert.equal(sent.url, 'https://api.invalid/2/files/get_metadata');
    assert.equal(sent.options.redirect, 'manual');
    assert.deepEqual(JSON.parse(sent.options.body), { path });
  }
});

test('lost finish checks its precise destination and quarantines a conflicting object without proof', async () => {
  const { api, admit, ledger, sink } = lab();
  const f = fixture(), grant = admit(f);
  await transfer(api, f, grant);
  sink.fault = 'lost';
  await assert.rejects(complete(api, f, grant));
  sink.audit = () => null;
  const [stored] = sink.objects.values();
  let observed;
  sink.metadata = key => { observed = key; return { ...stored.result, hash: random() }; };
  assert.equal(await api.reconcile(grant.id), 'quarantine');
  assert.equal(observed, stored.result.path);
  assert.equal(ledger.accounting().quarantine, f.data.length + f.receipt.length);
  assert.equal(sink.calls, 2);
});
