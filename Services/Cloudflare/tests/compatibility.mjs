// Only inside the isolated contract launcher. No access to age identities is needed.
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { lab, transfer, complete } from './model.mjs';
import { sha, contentHash } from '../src/contract.mjs';

for (const [folder, project, format] of [['pi', 'wsprrypi', 'browser'],
  ['pi', 'wsprrypi', 'receipt'], ['qr', 'qrssmac', 'receipt']]) {
  const read = name => readFileSync('runs/crypto/' + folder + '/' + name);
  const data = read('bundle'), receipt = read(format);
  const expected = read('expected').toString().split('\n');
  assert.equal(sha(data), expected[2]);
  assert.equal(contentHash(data), expected[3]);
  if (format === 'receipt') {
    assert.equal(sha(receipt), expected[0]);
    assert.equal(contentHash(receipt), expected[1]);
  }
  const f = { project, data, receipt, providerHash: expected[3] };
  const { ledger, api, sink, admit } = lab(12000, undefined, project);
  const g = admit(f, 'offline', 128 * 1024);
  for (let offset = 0; offset < data.length; offset += g.unit) await transfer(api, f, g, offset);
  await complete(api, f, g);
  const record = JSON.parse((await api.record(g.id)).payload);
  assert.equal(record.declaration.ciphertextSHA256, expected[2]);
  assert.equal(record.declaration.receiptSHA256, sha(receipt));
  assert.ok(sink.objects.get(record.ciphertext.path).bytes.equals(data));
  assert.ok(sink.objects.get(record.receipt.path).bytes.equals(receipt));
  ledger.close();
  console.log('Coordinator pair matched:', project, format);
}
