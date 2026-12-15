import assert from 'node:assert/strict';
import test from 'node:test';
import { fixture, lab, stream, transfer, complete } from './model.mjs';
import { spawnSync } from 'node:child_process';
import { MiB, random, sha } from '../src/contract.mjs';

test('stalled receipt metadata cannot outlive the operation deadline or certify storage', async () => {
  const { api, ledger, admit, sink } = lab(100);
  const f = fixture(), g = admit(f);
  await transfer(api, f, g);
  const metadata = sink.metadata.bind(sink);
  sink.metadata = () => new Promise(() => {});
  await assert.rejects(complete(api, f, g), /transfer stopped/);
  assert.equal(sink.objects.size, 2);
  assert.equal(ledger.accounting().uncertain, f.data.length + f.receipt.length);
  await assert.rejects(api.record(g.id), /pending/);
  sink.metadata = metadata;
  assert.equal(await api.reconcile(g.id), 'committed');
  assert.equal(sink.calls, 3);
});

test('expired last unsent attempt stops consuming an active slot without releasing bytes', async () => {
  const { api, ledger, admit, clock, sink } = lab();
  const f = fixture(), g = admit(f);
  for (let i = 0; i < 3; i++) await assert.rejects(transfer(api, f, g, 0, Buffer.alloc(1)));
  const abort = new AbortController();
  const pending = api.transfer(g.id, f.project, g.grants.transfer, 0, new ReadableStream(), abort.signal);
  clock.now += 12001;
  const totals = ledger.accounting();
  abort.abort();
  await assert.rejects(pending);
  assert.equal(totals.abandoned, f.data.length + f.receipt.length);
  assert.equal(totals.active, 0);
  assert.equal(sink.calls, 0);
});

test('exhausted receipt attempts quarantine an already named ciphertext', async () => {
  const { api, ledger, admit, sink } = lab();
  const f = fixture(), g = admit(f);
  await transfer(api, f, g);
  sink.fault = 'lost';
  await assert.rejects(complete(api, f, g));
  assert.equal(await api.reconcile(g.id), 'active');
  for (let i = 0; i < 4; i++)
    await assert.rejects(api.complete(g.id, f.project, g.grants.complete, f.receipt, AbortSignal.abort()));
  assert.equal(sink.objects.size, 1);
  assert.equal(ledger.accounting().quarantine, f.data.length + f.receipt.length);
  assert.throws(() => ledger.release(g.id, { zeroLiability: () => true }), /liability/);
});

test('process exit after durable dispatch preserves uncertainty without a session ID', async () => {
  const file = random(16) + '.sqlite';
  const child = spawnSync(process.execPath, ['tests/interruption.mjs', file], { encoding: 'utf8', timeout: 10000 });
  assert.equal(child.status, 86);
  const [id, charge] = JSON.parse(child.stdout);
  const { ledger, api, clock, sink } = lab(12000, file);
  clock.now += 12001;
  assert.equal(ledger.accounting().uncertain, charge);
  for (let i = 0; i < 3; i++) await api.reconcile(id);
  assert.equal(ledger.accounting().abandoned, charge);
  assert.equal(sink.calls, 0);
});

test('reject surplus admission parameters including path overrides', () => {
  const { request, ledger } = lab();
  const req = request(fixture());
  assert.throws(() => ledger.admit({ ...req, path: 'other' }, 'origin'));
  assert.throws(() => ledger.admit({ ...req, proof: { ...req.proof, extra: 1 } }, 'origin'));
  assert.equal(ledger.accounting().active, 0);
});

test('zero, above-cap, wrong key and stale challenge do not reserve', () => {
  for (const project of ['wsprrypi', 'qrssmac']) {
    const { request, ledger, clock } = lab(12000, undefined, project);
    const f = fixture(project);
    const replace = changes => ({ ...f, receipt: Buffer.from(JSON.stringify({ ...JSON.parse(f.receipt), ...changes })) });
    for (const encrypted_size of [0, (project === 'wsprrypi' ? 25 : 50) * MiB + 1])
      assert.throws(() => request(replace({ encrypted_size })));
    assert.throws(() => request(replace({ bundle_encryption_key_id: project + '-bundle-2026-02' })));
    const a = request(f);
    clock.now += 300000;
    assert.throws(() => ledger.admit(a, 'origin'), /proof/);
    assert.equal(ledger.accounting().active, 0);
  }
});

test('suspension and changed issue eligibility override grants before provider contact', async () => {
  for (const change of [{ open: false }, { locked: true }, { denied: true }, { pullRequest: true }, { expires: 1 }]) {
    const { admit, api, rule, sink } = lab();
    const f = fixture('wsprrypi', 500, true);
    const g = admit(f);
    Object.assign(rule, change);
    await assert.rejects(transfer(api, f, g), /disabled/);
    assert.equal(sink.calls, 0);
  }
});

test('invalid age prefix is blocked before session creation', async () => {
  const { api, admit, sink } = lab();
  const f = fixture(), g = admit(f);
  await assert.rejects(transfer(api, f, g, 0, Buffer.alloc(f.data.length)));
  assert.equal(sink.calls, 0);
});

test('an oversized final unit never reaches storage even with a valid prefix', async () => {
  const { api, sink, admit } = lab(12000, undefined, 'qrssmac');
  const f = fixture('qrssmac', 262145);
  const g = admit(f);
  await api.transfer(g.id, f.project, g.grants.transfer, 0, stream(f.data.subarray(0, 1), f.data.subarray(1, g.unit)));
  await assert.rejects(transfer(api, f, g, g.unit, Buffer.concat([f.data.subarray(g.unit), Buffer.of(0)])));
  await assert.rejects(complete(api, f, g), /incomplete/);
  assert.equal(sink.peak, g.unit);
  assert.equal(sink.objects.size, 0);
  await transfer(api, f, g, g.unit);
  await complete(api, f, g);
  assert.equal(sink.peak, f.data.length);
});

test('no overwrite on conflicting finish, no retry on absence alone', async () => {
  const { api, ledger, sink, admit } = lab();
  const f = fixture();
  const g = admit(f);
  await transfer(api, f, g);
  const path = '/Support Bundle Intake/WsprryPi/Incoming/' + g.id + '/' + JSON.parse(f.receipt).encrypted_filename;
  const original = { result: { path, id: 'id:existing' } };
  sink.objects.set(path, original);
  await assert.rejects(complete(api, f, g));
  assert.strictEqual(sink.objects.get(path), original);
  sink.objects.clear(); // External change in the synthetic double.
  for (let i = 0; i < 3; i++) await api.reconcile(g.id);
  await assert.rejects(complete(api, f, g));
  assert.equal(sink.calls, 2);
  assert.equal(ledger.accounting().quarantine, f.data.length + f.receipt.length);
});

test('lost finish followed by replacement cannot certify a different revision', async () => {
  const { api, admit, sink } = lab();
  const f = fixture(), g = admit(f);
  await transfer(api, f, g);
  sink.fault = 'lost';
  await assert.rejects(complete(api, f, g));
  const [file] = sink.objects.values();
  file.result.rev = 'changed';
  assert.equal(await api.reconcile(g.id), 'uncertain');
  await assert.rejects(api.record(g.id));
  assert.equal(sink.calls, 2);
});

test('whole-object hash mismatch after naming retains liability, ordinary SHA-256 remains a Mac check', async () => {
  const { api, admit, sink, ledger } = lab();
  const f = fixture();
  f.providerHash = sha('wrong');
  const g = admit(f);
  await transfer(api, f, g);
  await assert.rejects(complete(api, f, g));
  assert.equal(sink.objects.size, 1);
  assert.equal(await api.reconcile(g.id), 'quarantine');
  assert.equal(ledger.accounting().quarantine, f.data.length + f.receipt.length);
  await assert.rejects(api.record(g.id));
  const second = fixture('wsprrypi');
  second.receipt = Buffer.from(second.receipt.toString().replace(sha(second.data), sha('fabricated')));
  const b = admit(second, 'another');
  await transfer(api, second, b);
  const result = await complete(api, second, b);
  assert.equal(result.status, 'stored');
  const record = JSON.parse((await api.record(b.id)).payload);
  assert.notEqual(record.declaration.ciphertextSHA256, sha(second.data));
  assert.equal(record.accepted, undefined);
});

test('server crash boundary after dispatch, expired owner and stale response', async () => {
  const { api, service, admit, sink, clock, open } = lab();
  const f = fixture(), g = admit(f);
  const other = open(), recovery = service(other);
  let resume;
  sink.hold = new Promise(resolve => { resume = resolve; });
  const first = transfer(api, f, g);
  await new Promise(resolve => setImmediate(resolve));
  clock.now += 12001;
  assert.equal(other.accounting().uncertain, f.data.length + f.receipt.length);
  assert.equal(await recovery.reconcile(g.id), 'uncertain');
  await assert.rejects(transfer(recovery, f, g), /busy/);
  resume();
  await assert.rejects(first);
  assert.equal(await recovery.reconcile(g.id), 'active');
  assert.equal(sink.calls, 1);
  other.close();
});

test('modeled link time includes the entire unit before dispatch', async () => {
  for (const rate of [500000, 8000000]) {
    for (const size of [128, 256, 512, 1024]) {
      const { clock, admit, api, sink } = lab(12000, undefined, 'qrssmac');
      const f = fixture('qrssmac', size * 1024), g = admit(f, 'slow', size * 1024);
      const body = new ReadableStream({
        pull(controller) {
          clock.now += Math.ceil(8000 * f.data.length / rate);
          controller.enqueue(f.data);
          controller.close();
        },
      });
      const sent = api.transfer(g.id, f.project, g.grants.transfer, 0, body);
      if (size === 1024 && rate === 500000) {
        await assert.rejects(sent);
        assert.equal(sink.calls, 0);
      } else {
        assert.equal((await sent).offset, f.data.length);
      }
    }
  }
});

test('renewed authorization can finish on a slow connection within the hard deadline', async () => {
  const { clock, policy, ledger, admit, api } = lab(12000, undefined, 'qrssmac');
  const f = fixture('qrssmac', 262145), g = admit(f);
  await transfer(api, f, g);
  clock.now += 1799000;
  ledger.renew(g.id, f.project, g.grants.renew);
  clock.now += 100000;
  await transfer(api, f, g, g.unit);
  await complete(api, f, g);
  assert.equal(ledger.accounting().committed, f.data.length + f.receipt.length);
  policy.measured = clock.now;
  policy.free = 1224 * MiB + f.data.length + f.receipt.length;
  assert.throws(() => admit(fixture('qrssmac'), 'other'), /capacity/);
});

test('parallel completion has a single owner and no duplicate object', async () => {
  const { api, sink, admit } = lab();
  const f = fixture(), g = admit(f);
  await transfer(api, f, g);
  const attempts = await Promise.allSettled(Array.from({ length: 8 }, () => complete(api, f, g)));
  assert.equal(attempts.filter(a => a.status === 'fulfilled').length, 1);
  assert.equal(sink.calls, 3);
  assert.equal(sink.objects.size, 2);
});

test('unknown named commit stays quarantined at expiry even without a response', async () => {
  const { ledger, sink, api, admit, clock } = lab();
  const f = fixture(), g = admit(f);
  await transfer(api, f, g);
  sink.fault = 'lost';
  await assert.rejects(complete(api, f, g));
  clock.now = g.until;
  assert.equal(ledger.accounting().quarantine, f.data.length + f.receipt.length);
  assert.throws(() => ledger.release(g.id, { zeroLiability: () => true }));
});
