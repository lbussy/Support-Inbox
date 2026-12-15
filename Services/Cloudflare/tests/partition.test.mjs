import assert from 'node:assert/strict';
import test from 'node:test';
import { fixture, lab } from './model.mjs';
import { Ledger } from '../src/ledger.mjs';
import { floor, partition, pool } from '../src/partition.mjs';
import { MiB, random } from '../src/contract.mjs';

const pi = 'wsprrypi', qr = 'qrssmac';
const service = (project, stage = 'intake', file) => lab(12000, file, project, stage);
const charge = f => f.data.length + f.receipt.length;

test('both deployment rows stay within campaign, daily and concurrency limits', () => {
  for (const [stage, count, requests, provider, transfer, capacity] of [
    ['pilot', 3, 500, 700, 80, 80], ['extended', 120, 4000, 6000, 128, 208],
  ]) {
    const parts = [pi, qr].map(p => partition(p, stage));
    const sum = key => parts[0][key] + parts[1][key];
    assert.equal(sum('daily'), 8);
    assert.equal(sum('concurrent'), 2);
    assert.equal(sum('initial'), pool);
    assert.equal(sum('campaign'), capacity * MiB);
    assert.equal(sum('transferBytes'), transfer * MiB);
    assert.equal(sum('requests'), requests);
    assert.equal(sum('provider'), provider);
    assert.equal(sum('reservations'), count);
  }
  assert.throws(() => partition('unassigned', 'intake'));
});

test('independent ledgers sharing one balance reserve for the entire peer exposure', () => {
  const a = service(pi), b = service(qr);
  const x = fixture(pi), y = fixture(qr);
  a.policy.free = b.policy.free = floor + 250 * MiB + charge(x) - 1;
  b.admit(y);
  assert.throws(() => a.admit(x), /capacity/);
  a.policy.free++;
  a.admit(x);
  assert.equal(a.ledger.accounting().active, charge(x));
  assert.equal(b.ledger.accounting().active, charge(y));
  assert.throws(() => a.admit(fixture(pi), 'fresh'), /quota/);
  assert.throws(() => b.admit(fixture(qr), 'fresh'), /quota/);
});

test('project identity and ledger namespace survive reopening and reject peer proofs', () => {
  const file = random(16) + '.sqlite';
  const a = service(pi, 'intake', file), b = service(qr);
  assert.throws(() => service(qr, 'intake', file), /partition/);
  assert.throws(() => service(pi, 'pilot', file), /partition/);
  assert.throws(() => a.ledger.admit(b.request(fixture(qr)), 'origin'), /partition/);
  const f = fixture(pi);
  assert.throws(() => a.ledger.admit(service(pi).request(f), 'origin'), /proof/);
  const g = a.admit(f);
  assert.throws(() => b.ledger.cancel(g.id, pi, g.grants.cancel), /unknown/);
  assert.ok(a.ledger.edit(g.id, j => j.path).startsWith('/Incoming/'));
});

test('even the same signing key cannot authorize a different namespace', () => {
  const a = service(pi), f = fixture(pi);
  for (const other of [partition(pi, 'pilot'), partition(qr, 'intake')]) {
    const request = a.request(f, 'origin', other.namespace);
    assert.throws(() => a.ledger.admit(request, 'origin'), /proof/);
  }
  assert.equal(a.ledger.accounting().active, 0);
  assert.ok(a.admit(f).id);
});

test('a previous root cannot resume or replay but its reservation stays charged', () => {
  const a = service(pi), f = fixture(pi), request = a.request(f);
  const grant = a.ledger.admit(request, 'origin');
  // Simulate reopening a job persisted by the previous offline build.
  a.ledger.edit(grant.id, job => {
    job.path = '/Project Support/WsprryPi' + job.path;
  });
  const reopened = a.open();
  assert.throws(() => reopened.admit(request, 'origin'), /conflict/);
  assert.throws(() => reopened.cancel(grant.id, pi, grant.grants.cancel), /destination/);
  assert.equal(reopened.accounting().active, charge(f));
});

test('swapped provider or environment fails before any provider access', () => {
  const local = service(pi);
  assert.throws(() => local.service(service(qr).ledger), /provider namespace/);
  assert.throws(() => local.service(service(pi, 'pilot').ledger), /provider namespace/);
  assert.equal(local.sink.calls, 0);
});

test('identical relative paths cannot resume in a foreign or unversioned namespace', () => {
  assert.equal(partition(pi, 'intake').root, partition(qr, 'intake').root);
  for (const foreign of [partition(qr, 'intake').namespace, partition(pi, 'pilot').namespace, undefined]) {
    const a = service(pi), f = fixture(pi), request = a.request(f);
    const grant = a.ledger.admit(request, 'origin');
    a.ledger.edit(grant.id, job => { job.namespace = foreign; });
    const reopened = a.open();
    assert.throws(() => reopened.admit(request, 'origin'), /conflict/);
    assert.throws(() => reopened.cancel(grant.id, pi, grant.grants.cancel), /destination/);
    assert.equal(reopened.accounting().active, charge(f));
  }
});

test('full projects cannot borrow, including the last receipt byte', () => {
  for (const [project, maximum, count] of [[pi, 25, 8], [qr, 50, 5]]) {
    const { ledger, policy, clock, admit } = service(project);
    const limit = partition(project, 'intake').initial;
    for (let n = 0; n < count; n++) {
      if (n === 4) { clock.now += 86400000; policy.measured = clock.now; }
      // Reserve declared lengths without allocating hundreds of MiB.
      const f = fixture(project);
      const raw = JSON.parse(f.receipt);
      raw.encrypted_size = maximum * MiB;
      f.receipt = Buffer.from(JSON.stringify(raw));
      if (n === count - 1) {
        raw.encrypted_size = limit - ledger.accounting().abandoned - f.receipt.length + 1;
        f.receipt = Buffer.from(JSON.stringify(raw));
        assert.throws(() => admit(f, 'source' + n), /capacity/);
        raw.encrypted_size--;
        f.receipt = Buffer.from(JSON.stringify(raw));
      }
      const g = admit(f, 'source' + n);
      ledger.cancel(g.id, project, g.grants.cancel);
    }
    assert.equal(ledger.accounting().abandoned, limit);
  }
});

test('offline reallocation preserves liabilities, daily counts and fences stale handles', () => {
  const a = service(pi), b = service(qr), stale = a.open();
  const f = fixture(pi), g = a.admit(f);
  a.ledger.cancel(g.id, pi, g.grants.cancel);
  a.policy.enabled = b.policy.enabled = false;
  assert.throws(() => Ledger.reallocate(a.ledger, b.ledger, 200 * MiB - charge(f) + 1), /liability/);
  Ledger.reallocate(a.ledger, b.ledger, MiB);
  assert.throws(() => stale.accounting(), /stale/);
  assert.throws(() => Ledger.reallocate(a.ledger, b.ledger, MiB), /stale/);
  const next = a.open(), other = b.open();
  assert.equal(next.accounting(true).ceiling, 199 * MiB);
  assert.equal(other.accounting(true).ceiling, 251 * MiB);
  assert.equal(next.accounting(true).generation, 2);
  assert.equal(next.accounting().abandoned, charge(f));
  a.policy.enabled = true;
  assert.throws(() => next.admit(a.request(fixture()), 'origin'), /anonymous/);
});

test('interrupted resize leaves only unused space', () => {
  const a = service(pi), b = service(qr);
  b.admit(fixture(qr));
  a.policy.enabled = b.policy.enabled = false;
  assert.throws(() => Ledger.reallocate(a.ledger, b.ledger, MiB), /liability/);
  assert.equal(a.open().accounting(true).ceiling + b.open().accounting(true).ceiling, pool - MiB);
});

test('extended qualification requires the pilot ledger and carries all outstanding charges', () => {
  assert.throws(() => service(qr, 'extended'), /history/);
  const a = service(qr, 'pilot');
  const f = fixture(qr), g = a.admit(f);
  a.ledger.cancel(g.id, qr, g.grants.cancel);
  assert.throws(() => a.admit(fixture(qr), 'other'), /quota/);
  a.policy.enabled = false;
  a.ledger.advancePilot();
  assert.throws(a.open, /partition/);
  a.policy.stage = 'extended';
  const extended = a.open();
  assert.equal(extended.accounting(true).limit, 128 * MiB);
  assert.equal(extended.accounting().abandoned, charge(f));
  assert.throws(() => a.ledger.accounting(), /stale/);
});

test('F2 traffic shares cover the proposed base and carry the pilot at its limit', () => {
  for (const [project, cap] of [[pi, 25], [qr, 50]]) {
    const extended = partition(project, 'extended'), pilot = partition(project, 'pilot');
    assert.equal(extended.campaign, pilot.campaign + extended.transferBytes);
    // One maximum and 49 two-unit cases per project. Count receipts twice on the driver.
    assert.ok(extended.transferBytes >= cap * MiB + 49 * 320 * 1024 + 100 * 16384);
  }
});
