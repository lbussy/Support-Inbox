import { agePrefix, contentHash, random, requireThat, seal, sha } from './contract.mjs';
import { stopUnsent } from './ledger.mjs';

export async function bounded(source, length, signal) {
  const reader = source.getReader();
  const cancel = () => { void reader.cancel().catch(() => {}); };
  signal.addEventListener('abort', cancel, { once: true });
  const data = Buffer.alloc(length);
  let n = 0;
  try {
    for (let reads = 0; reads < 4096; reads++) {
      signal.throwIfAborted();
      const part = await reader.read();
      if (part.done) {
        requireThat(n === length, 'short');
        return data;
      }
      requireThat(part.value instanceof Uint8Array && part.value.length > 0 &&
        part.value.length <= length - n, 'excess');
      data.set(part.value, n);
      n += part.value.length;
    }
    throw new Error('fragmented');
  } catch (error) {
    void reader.cancel().catch(() => {});
    throw error;
  } finally {
    signal.removeEventListener('abort', cancel);
    reader.releaseLock();
  }
}

// Race uncooperative readers and remote writes against a local deadline.
// A timeout after dispatch never implies that the provider rolled back.
async function timed(limit, external, fn) {
  const controller = new AbortController();
  const signal = external ? AbortSignal.any([external, controller.signal]) : controller.signal;
  const timer = setTimeout(() => controller.abort(), limit);
  let stop;
  try {
    signal.throwIfAborted();
    const abort = new Promise((_, reject) => {
      stop = () => reject(new Error('interrupted'));
      signal.addEventListener('abort', stop, { once: true });
    });
    return await Promise.race([abort, fn(signal)]);
  } finally {
    clearTimeout(timer);
    if (stop) signal.removeEventListener('abort', stop);
  }
}

function object(job, role, meta) {
  const file = role === 'ciphertext';
  const d = job.declaration;
  const path = file ? job.path : job.path + '.receipt.json';
  const size = file ? d.bytes : d.receiptBytes;
  const hash = file ? d.providerHash : d.receiptHash;
  requireThat(meta?.path === path && meta.size === size && meta.hash === hash &&
    typeof meta.id === 'string' && /^id:[!-~]{1,128}$/.test(meta.id) &&
    typeof meta.rev === 'string' && /^[a-z0-9]{1,128}$/.test(meta.rev), 'metadata');
  return { path, size, hash, id: meta.id, rev: meta.rev };
}

export class Coordinator {
  #ledger;
  #provider;
  #key;
  #limit;

  constructor(ledger, provider, signingKey, timeout = 12000) {
    requireThat(Number.isInteger(timeout) && timeout > 0 && timeout <= 12000 &&
      signingKey.asymmetricKeyType === 'ed25519');
    requireThat(provider.namespace === ledger.namespace, 'provider namespace');
    this.#ledger = ledger;
    this.#provider = provider;
    this.#key = signingKey;
    this.#limit = timeout;
  }

  #claim(id, project, token, kind, offset) {
    return this.#ledger.edit(id, (j, now) => {
      this.#ledger.check(j, now, project, kind === 'unit' ? 'transfer' : 'complete', token);
      requireThat(j.state === 'active' && !j.op && j.attempts < 4, 'busy');
      requireThat(now >= (j.retryAt ?? 0), 'backoff');
      const d = j.declaration;
      if (kind === 'unit') {
        requireThat(offset === j.offset && offset < d.bytes && !j.file, 'offset');
      } else {
        requireThat(j.offset === d.bytes && (kind === 'receipt') === !!j.file, 'incomplete');
      }
      const length = kind === 'unit' ? Math.min(j.unit, d.bytes - j.offset) :
        kind === 'receipt' ? d.receiptBytes : 0;
      j.attempts++;
      j.op = { owner: random(), kind, offset: j.offset, length, sent: false, checks: 0,
        deadline: Math.min(now + this.#limit, j.until) };
      return { owner: j.op.owner, path: j.path, length, timeout: j.op.deadline - now };
    });
  }

  #observe(path) {
    return Promise.all([this.#provider.metadata(path), this.#provider.metadata(path + '.receipt.json')]);
  }

  #settle(j, op, result, now, observed) {
    const d = j.declaration;
    if (op.kind === 'unit') {
      requireThat(typeof result?.session === 'string' && /^[!-~]{1,256}$/.test(result.session) &&
        (!j.session || result.session === j.session) && result.offset === op.offset + op.length &&
        result.hash === op.hash && result.offset <= d.bytes, 'offset');
      j.session = result.session;
      j.offset = result.offset;
    } else if (op.kind === 'finish') {
      j.file = object(j, 'ciphertext', result);
    } else {
      const receipt = object(j, 'receipt', result);
      requireThat(j.file.id !== receipt.id, 'metadata');
      for (const [index, expected] of [j.file, receipt].entries()) {
        const current = observed[index];
        requireThat(Object.keys(expected).every(k => expected[k] === current?.[k]), 'changed');
      }
      j.record = seal(this.#key, {
        protocol: 'support-inbox.local.v2', issuer: 'local-' + this.#ledger.project, audience: 'support-inbox',
        namespace: j.namespace, status: 'committed', sequence: 1, id: j.id,
        declaration: d, declarationHash: j.binding, authorized: j.created,
        expires: j.until, completed: now, ciphertext: j.file, receipt,
      });
    }
    j.state = j.record ? 'committed' : 'active';
    j.op = null;
    j.attempts = 0;
    delete j.pinned;
    delete j.retryAt;
  }

  async #write(id, project, token, kind, offset, source, signal) {
    let lease;
    try {
      lease = this.#claim(id, project, token, kind, offset);
    } catch (error) {
      if (kind === 'unit' && source instanceof ReadableStream) void source.cancel().catch(() => {});
      throw error;
    }
    try {
      let observed;
      const result = await timed(lease.timeout, signal, async abort => {
        let bytes;
        if (kind === 'unit') {
          bytes = await bounded(source, lease.length, abort);
          if (offset === 0) requireThat(bytes.subarray(0, agePrefix.length).equals(agePrefix), 'prefix');
        } else bytes = source;
        abort.throwIfAborted();
        const hash = contentHash(bytes);
        const call = this.#ledger.edit(id, (j, now) => {
          const op = j.op;
          requireThat(op?.owner === lease.owner && !op.sent && j.state === 'active' &&
            now < op.deadline && this.#ledger.allowed(j, now), 'fenced');
          requireThat(bytes.length === op.length && (!j.pinned || j.pinned === hash), 'changed');
          if (kind === 'receipt') requireThat(hash === j.declaration.receiptHash, 'changed');
          j.pinned = hash;
          op.hash = hash;
          op.sent = true;
          return { ...op, id, session: j.session, path: kind === 'receipt' ?
            j.path + '.receipt.json' : j.path };
        });
        const response = await this.#provider.write(call, bytes, abort);
        if (kind === 'receipt') observed = await this.#observe(lease.path);
        if (kind !== 'unit') return response;
        // A successful sequential append is void. The accepted per-call
        // hash and exact offset in the request identify the confirmed unit.
        requireThat(call.session ? response === undefined : typeof response?.session_id === 'string');
        return { session: call.session ?? response.session_id, offset: offset + bytes.length, hash };
      });
      this.#ledger.edit(id, (j, now) => {
        requireThat(j.state === 'active' && j.op?.owner === lease.owner &&
          now < j.op.deadline && this.#ledger.allowed(j, now), 'fenced');
        this.#settle(j, j.op, result, now, observed);
      });
    } catch {
      if (kind === 'unit' && source instanceof ReadableStream && !source.locked)
        void source.cancel().catch(() => {});
      this.#ledger.edit(id, j => {
        if (j.op?.owner !== lease.owner) return;
        if (j.op.sent) j.state = 'uncertain';
        else stopUnsent(j);
      });
      throw new Error('transfer stopped');
    }
  }

  async transfer(id, project, token, offset, stream, signal) {
    await this.#write(id, project, token, 'unit', offset, stream, signal);
    return this.#ledger.edit(id, j => ({ offset: j.offset }));
  }

  async complete(id, project, token, raw, signal) {
    requireThat(Buffer.isBuffer(raw) && raw.length > 0 && raw.length <= 16384);
    const receipt = Buffer.from(raw);
    const stage = this.#ledger.edit(id, (j, now) => {
      this.#ledger.check(j, now, project, 'complete', token);
      requireThat(j.declaration.receiptSHA256 === sha(receipt), 'changed');
      return j.record ? 'done' : j.file ? 'receipt' : 'finish';
    });
    if (stage === 'finish') await this.#write(id, project, token, 'finish', null, Buffer.alloc(0), signal);
    if (stage !== 'done') await this.#write(id, project, token, 'receipt', null, receipt, signal);
    if (stage === 'done') await this.record(id);
    return { id, status: 'stored' };
  }

  // Private operator simulation. A trusted audit is stronger than an offset
  // hint or a missing path. Production availability of this proof is open.
  async reconcile(id) {
    const op = this.#ledger.edit(id, (j, now) => {
      requireThat(j.state === 'uncertain' && j.op?.sent && this.#ledger.allowed(j, now), 'blocked');
      requireThat(j.op.checks < 3 && now >= (j.retryAt ?? 0), 'backoff');
      j.op.checks++;
      return { ...j.op, path: j.path };
    });
    let proof, observed;
    try {
      proof = await this.#provider.audit(op.owner);
      // A destination lookup can reveal a conflict but cannot prove operation ownership.
      if (op.kind === 'finish' && !proof) observed = await this.#provider.metadata(op.path);
      if (op.kind === 'receipt') observed = await this.#observe(op.path);
    } catch { proof = null; }
    return this.#ledger.edit(id, (j, now) => {
      requireThat(j.state === 'uncertain' && j.op?.owner === op.owner, 'fenced');
      if (op.kind === 'finish' && !proof && observed) {
        try { object(j, 'ciphertext', observed); } catch { j.state = 'quarantine'; }
      }
      if (proof?.owner === op.owner && proof.id === id && proof.kind === op.kind &&
        proof.offset === op.offset && proof.session === j.session && proof.hash === op.hash &&
        now < j.until && this.#ledger.allowed(j, now)) {
        if (proof.status === 'applied') {
          try {
            this.#settle(j, op, proof.result, now, observed);
            return j.state;
          } catch { j.state = 'quarantine'; }
        } else if (proof.status === 'never-applied' && j.attempts < 4 &&
             Number.isSafeInteger(proof.delay) && proof.delay >= 0 && proof.delay <= 3600000) {
          j.retryAt = now + proof.delay;
          j.state = 'active';
          j.op = null;
          return j.state;
        }
      }
      if (op.checks >= 3 || j.state === 'quarantine') {
        j.state = op.kind === 'unit' ? 'abandoned' : 'quarantine';
        j.op = null;
      }
      return j.state;
    });
  }

  // Maintainer-only read. Recheck both current objects even on replay.
  async record(id) {
    const { signed, path } = this.#ledger.edit(id, j => {
      requireThat(j.state === 'committed', 'pending');
      return { signed: j.record, path: j.path };
    });
    const data = JSON.parse(signed.payload);
    requireThat(data.protocol === 'support-inbox.local.v2' && data.namespace === this.#ledger.namespace &&
      data.id === id && data.declaration.project === this.#ledger.project &&
      data.ciphertext.path === path && data.receipt.path === path + '.receipt.json', 'destination');
    for (const role of ['ciphertext', 'receipt']) {
      const expected = data[role];
      const current = await this.#provider.metadata(expected.path);
      requireThat(Object.keys(expected).every(k => expected[k] === current?.[k]), 'changed');
    }
    return signed;
  }
}
