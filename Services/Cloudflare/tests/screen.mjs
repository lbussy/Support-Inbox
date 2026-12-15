// Descriptive host observations only. Includes SQLite, runtime, and local provider work.
import assert from 'node:assert/strict';
import { MiB, profiles, units, sha } from '../src/contract.mjs';
import { lab, fixture, transfer, complete } from './model.mjs';

function measure(start) {
  const used = process.cpuUsage(start);
  return used.user + used.system;
}

console.log('unit_KiB,project,artifact_bytes,units,authorization_us,max_unit_us,final_unit_us,complete_us,charge_bytes');
for (const size of units) {
  for (const [project, profile] of profiles) {
    for (const length of [65536, profile.cap - 1, profile.cap]) {
      const { ledger, api, sink, admit } = lab(12000, undefined, project);
      const f = fixture(project, length);
      const before = process.cpuUsage();
      const grant = admit(f, 'screen', size);
      const auth = measure(before);
      let max = 0, last = 0;
      for (let offset = 0; offset < length; offset += size) {
        const start = process.cpuUsage();
        const result = await transfer(api, f, grant, offset);
        last = measure(start);
        if (offset + size <= length) max = Math.max(max, last);
        assert.equal(result.offset, Math.min(offset + size, length));
        assert.equal(sink.objects.size, 0);
      }
      const start = process.cpuUsage();
      await complete(api, f, grant);
      const finish = measure(start);
      const record = JSON.parse((await api.record(grant.id)).payload);
      const liability = ledger.accounting().committed;
      assert.equal(liability, length + f.receipt.length);
      assert.equal(sink.objects.size, 2);
      assert.equal(sink.peak, length);
      assert.equal(sink.calls, Math.ceil(length / size) + 2);
      assert.equal(sha(sink.objects.get(record.ciphertext.path).bytes), sha(f.data));
      assert.deepEqual(sink.objects.get(record.receipt.path).bytes, f.receipt);
      console.log([size / 1024, project, length, sink.calls - 2, auth, max || "", last, finish, liability].join(','));
      ledger.close();
    }
  }
}
