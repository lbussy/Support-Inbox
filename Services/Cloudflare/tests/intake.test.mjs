import test from 'node:test';
import assert from 'node:assert/strict';
import { lab, fixture, stream, transfer, complete } from './model.mjs';
import { authenticate, declaration, MiB, sha } from '../src/contract.mjs';

const unit = 128 * 1024;
const charge = f => f.data.length + f.receipt.length;
const withheld = ledger => Object.values(ledger.accounting()).reduce((a, b) => a + b, 0);

test('both project receipts, whitespace, aliases and exact proof binding', () => {
  const { ledger, request, rule, policy } = lab();
  const f = fixture('wsprrypi', 200, true, true);
  const a = request(f);
  for (const receipt of [
    Buffer.from(f.receipt.toString().replace('{', '{"schema_ver\\u0073ion":1,')),
    Buffer.from(f.receipt.toString().replace('"schema_version": 1', '"schema_version": true')),
    Buffer.from(f.receipt.toString().replace('"encrypted_size": 200', '"encrypted_size": 200.0')),
    Buffer.concat([f.receipt, Buffer.from('x')]), Buffer.alloc(16385),
  ]) assert.throws(() => request({ ...f, receipt }));
  const qr = fixture('qrssmac');
  assert.throws(() => request({ ...qr, project: 'wsprrypi' }));
  assert.throws(() => lab(12000, undefined, 'qrssmac').request({ ...qr, receipt: Buffer.from(qr.receipt.toString().replace('01-01T', '02-30T')) }));
  assert.throws(() => ledger.admit({ ...a, receipt: f.receipt.subarray(0, -1) }, 'origin'), /proof/);
  assert.throws(() => ledger.admit(a, 'other'), /proof/);
  assert.throws(() => ledger.admit({ ...a, providerHash: sha('other') }, 'origin'), /proof/);
  rule.locked = true;
  assert.throws(() => ledger.admit(a, 'origin'), /disabled/);
  rule.locked = false;
  policy.projects.delete('wsprrypi');
  assert.throws(() => ledger.admit(a, 'origin'));
  assert.equal(withheld(ledger), 0);
});

test('proof replay gives no new rights, another SQLite connection sees the reservation', async () => {
  const { ledger, request, open, api, sink, policy, clock } = lab();
  const f = fixture(), req = request(f);
  const g = ledger.admit(req, 'origin');
  const other = open();
  assert.deepEqual(other.admit(req, 'origin'), { id: g.id, duplicate: true });
  assert.throws(() => other.admit(request(f), 'origin'), /conflict/);
  assert.equal(withheld(other), charge(f));
  assert.equal(new Set(Object.values(g.grants)).size, 4);
  await assert.rejects(api.transfer(g.id, 'qrssmac', g.grants.transfer, 0, stream(f.data)), /denied/);
  await assert.rejects(api.transfer(g.id, f.project, g.grants.complete, 0, stream(f.data)), /denied/);
  await assert.rejects(complete(api, f, g), /incomplete/);
  policy.enabled = false;
  await assert.rejects(transfer(api, f, g), /disabled/);
  policy.enabled = true;
  clock.now += 300001;
  assert.throws(() => other.admit(req, 'origin'), /proof/);
  assert.equal(sink.calls, 0);
  other.close();
});

test('fresh provider headroom and configured space both cover exact receipt bytes and reserve', () => {
  for (const [project, other] of [['wsprrypi', 250], ['qrssmac', 200]]) {
    const { policy, ledger, admit, clock } = lab(12000, undefined, project);
    const f = fixture(project);
    policy.free = null;
    assert.throws(() => admit(f), /capacity/);
    policy.free = charge(f) + (1024 + other) * MiB - 1;
    assert.throws(() => admit(f), /capacity/);
    policy.free++;
    clock.now += 60001;
    assert.throws(() => admit(f), /capacity/);
    policy.measured = clock.now;
    const ledgerID = admit(f);
    assert.equal(withheld(ledger), charge(f));
    ledger.cancel(ledgerID.id, project, ledgerID.grants.cancel);
    assert.throws(() => admit(fixture(project), 'new'), /capacity/);
  }
});

test('UTC, per-project, concurrent, anonymous, per-issue and attempt limits', () => {
  const { ledger, admit, clock, policy } = lab();
  const a = admit(fixture(), 'a');
  assert.throws(() => admit(fixture(), 'c'), /quota/);
  const stop = (g, p = 'wsprrypi') => ledger.cancel(g.id, p, g.grants.cancel);
  stop(a);
  assert.throws(() => admit(fixture(), 'a'), /anonymous/);
  for (let i = 0; i < 3; i++) stop(admit(fixture('wsprrypi', 100, true), 'issue' + i));
  assert.throws(() => admit(fixture(), 'c'), /quota/);
  clock.now += 86400000;
  policy.measured = clock.now;
  admit(fixture(), 'a');
  const l = lab();
  l.rule.limit = 1;
  const issue = fixture('wsprrypi', 1024, true);
  const first = l.admit(issue);
  l.ledger.cancel(first.id, issue.project, first.grants.cancel);
  assert.throws(() => l.admit(fixture('wsprrypi', 55, true), 'two'), /issue/);
  for (let i = 0; i < 11; i++) assert.throws(() => l.ledger.admit(issue, 'origin'), /proof/);
  assert.throws(() => l.admit(issue), /rate/);
  for (let i = 0; i < 37; i++) assert.throws(() => l.ledger.admit(issue, 'rotated' + i), /proof/);
  assert.throws(() => l.admit(issue, 'last'), /rate/);
});

test('actual bytes, suffixes, short reads, cancellation and retry ceiling precede storage', async () => {
  const { api, admit, ledger, sink } = lab();
  const f = fixture(), g = admit(f);
  const send = (body, signal) => api.transfer(g.id, f.project, g.grants.transfer, 0, body, signal);
  await assert.rejects(send(stream(f.data.subarray(1))));
  await assert.rejects(send(stream(f.data, Buffer.of(0))));
  await assert.rejects(send(stream(Buffer.alloc(f.data.length + 1))));
  await assert.rejects(send(stream(f.data), AbortSignal.abort()));
  await assert.rejects(send(stream(f.data)));
  assert.equal(sink.calls, 0);
  assert.equal(ledger.accounting().abandoned, charge(f));
});

test('stall cancels reader and a live lease excludes concurrent uploads across instances', async () => {
  const { api, admit, open, service, sink } = lab(100);
  const f = fixture(), g = admit(f);
  let cancelled = false;
  const other = open();
  const stalled = api.transfer(g.id, f.project, g.grants.transfer, 0,
    new ReadableStream({ cancel() { cancelled = true; } }));
  await assert.rejects(transfer(service(other), f, g), /busy/);
  await assert.rejects(stalled);
  assert.ok(cancelled);
  await transfer(api, f, g);
  await assert.rejects(transfer(api, f, g), /offset/);
  assert.equal(sink.calls, 1);
  other.close();
});

test('lost append and commits survive restart and settle only with matching operation evidence', async () => {
  const { ledger, api, admit, open, service, sink, publicKey } = lab();
  const f = fixture('wsprrypi', unit + 3), g = admit(f, 'origin', unit);
  await transfer(api, f, g);
  sink.fault = 'lost';
  await assert.rejects(transfer(api, f, g, unit));
  assert.equal(ledger.accounting().uncertain, charge(f));
  ledger.close();
  const next = open(), resumed = service(next);
  await assert.rejects(transfer(resumed, f, g, unit), /busy/);
  assert.equal(await resumed.reconcile(g.id), 'active');
  sink.fault = 'lost';
  await assert.rejects(complete(resumed, f, g));
  assert.equal(await resumed.reconcile(g.id), 'active');
  assert.equal(sink.objects.size, 1);
  sink.fault = 'lost';
  await assert.rejects(complete(resumed, f, g));
  assert.equal(await resumed.reconcile(g.id), 'committed');
  const done = await complete(resumed, f, g);
  assert.deepEqual(done, { id: g.id, status: 'stored' });
  assert.equal(sink.calls, 4);
  assert.equal(sink.objects.size, 2);
  assert.equal(next.accounting().committed, charge(f));
  await assert.rejects(complete(resumed, { ...f, receipt: f.receipt.subarray(0, -1) }, g), /changed/);
  const envelope = await resumed.record(g.id);
  const [ciphertext, receipt] = [...sink.objects.values()].map(v => v.result);
  const d = declaration(f.project, f.receipt, f.providerHash, 'wsprrypi-bundle-2026-01');
  const expected = { id: g.id, project: f.project, declarationHash: sha(JSON.stringify(d)), sequence: 1,
    namespace: '2baecd8ad1b74b62d96215d292688b73b5086b75c144de8e09e64db052c6f50a', issuer: 'local-wsprrypi', audience: 'support-inbox', ciphertext, receipt };
  const record = authenticate(publicKey, envelope, expected);
  assert.equal(record.declaration.receiptSHA256, sha(f.receipt));
  assert.equal(record.declaration.ciphertextSHA256, sha(f.data));
  assert.ok(!envelope.payload.includes('session') && !envelope.payload.includes(g.grants.complete));
  assert.throws(() => authenticate(publicKey, { ...envelope, payload: envelope.payload + ' ' }, expected), /signature/);
  for (const change of [{ project: 'qrssmac' }, { sequence: 2 }, { namespace: 'other' },
    { ciphertext: { ...ciphertext, rev: 'replacement' } }, { receipt: { ...receipt, id: 'other' } }])
    assert.throws(() => authenticate(publicKey, envelope, { ...expected, ...change }), /binding/);
  ciphertext.rev = 'b';
  receipt.rev = 'c';
  await assert.rejects(resumed.record(g.id), /changed/);
  await assert.rejects(complete(resumed, f, g), /changed/);
  next.close();
});

test('throttling preserves immutable unit and enforces provider retry delay', async () => {
  const { api, admit, sink, clock } = lab();
  const f = fixture(), g = admit(f);
  sink.fault = 'throttle';
  await assert.rejects(transfer(api, f, g));
  assert.equal(await api.reconcile(g.id), 'active');
  await assert.rejects(transfer(api, f, g), /backoff/);
  clock.now += 1000;
  const altered = Buffer.from(f.data);
  altered[altered.length - 1] ^= 1;
  await assert.rejects(transfer(api, f, g, 0, altered));
  await transfer(api, f, g);
  assert.equal(sink.calls, 2);
});

test('an offset hint cannot settle an uncertain append or release liability', async () => {
  const { api, admit, sink, ledger } = lab();
  const f = fixture(), g = admit(f);
  sink.fault = 'lost';
  await assert.rejects(transfer(api, f, g));
  sink.audit = () => ({ status: 'applied', offset: f.data.length });
  for (let i = 0; i < 3; i++) await api.reconcile(g.id);
  assert.equal(ledger.accounting().abandoned, charge(f));
  assert.throws(() => ledger.release(g.id, { zeroLiability: () => false }), /liability/);
  assert.equal(withheld(ledger), charge(f));
});

test('bounded renewal for a slow transfer and no timer-only reclamation', async () => {
  const { api, admit, ledger, clock } = lab(12000, undefined, 'qrssmac');
  const f = fixture('qrssmac', unit + 1), g = admit(f, 'origin', unit);
  await transfer(api, f, g);
  clock.now += 1799000;
  ledger.renew(g.id, f.project, g.grants.renew);
  assert.throws(() => ledger.renew(g.id, f.project, g.grants.renew));
  clock.now += 1801000;
  await assert.rejects(transfer(api, f, g, unit));
  assert.equal(ledger.accounting().abandoned, charge(f));
});

test('late success after cancellation cannot advance the ledger', async () => {
  const { api, admit, ledger, sink } = lab();
  const f = fixture(), g = admit(f);
  let release;
  sink.hold = new Promise(resolve => { release = resolve; });
  const pending = transfer(api, f, g);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(sink.calls, 1);
  ledger.cancel(g.id, f.project, g.grants.cancel);
  release();
  await assert.rejects(pending);
  assert.equal(ledger.accounting().abandoned, charge(f));
  assert.equal(sink.objects.size, 0);
});

test('no residual charge released twice and daily quota survives release', () => {
  const { ledger, admit } = lab();
  const f = fixture(), g = admit(f);
  ledger.cancel(g.id, f.project, g.grants.cancel);
  const confirmed = { zeroLiability: (id, path, namespace) => id === g.id && namespace === ledger.namespace };
  assert.ok(ledger.release(g.id, confirmed));
  assert.equal(ledger.release(g.id, confirmed), false);
  assert.equal(withheld(ledger), 0);
  assert.throws(() => admit(fixture()), /anonymous/);
});
