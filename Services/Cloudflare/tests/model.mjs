import { DatabaseSync } from 'node:sqlite';
import { generateKeyPairSync, randomBytes } from 'node:crypto';
import { agePrefix, sha, contentHash, mac, random, profiles, MiB, requireThat, declaration } from '../src/contract.mjs';
import { partition } from '../src/partition.mjs';
import { Ledger } from '../src/ledger.mjs';
import { Coordinator } from '../src/coordinator.mjs';

// Deliberately permissive about total session size. The coordinator must
// enforce the reservation before the provider ever sees a byte.
export class Sink {
  sessions = new Map();
  objects = new Map();
  history = new Map();
  calls = 0;
  fault;
  hold;
  peak = 0;

  async write(call, data, signal) {
    this.calls++;
    const proof = { owner: call.owner, id: call.id, offset: call.offset, kind: call.kind,
      hash: call.hash, session: call.session };
    const fault = this.fault;
    this.fault = null;
    if (this.hold) await this.hold; // Can outlive the owner's timeout.
    if (fault === 'throttle') {
      this.history.set(call.owner, { ...proof, status: 'never-applied', delay: 1000 });
      throw new Error('backoff');
    }
    requireThat(contentHash(data) === call.hash);
    let result;
    if (call.kind === 'unit') {
      const session = call.session ?? random();
      if (!call.session) this.sessions.set(session, { id: call.id, parts: [], length: 0 });
      const s = this.sessions.get(session);
      requireThat(s.id === call.id && s.length === call.offset);
      s.parts.push(Buffer.from(data));
      s.length += data.length;
      this.peak = Math.max(this.peak, s.length);
      result = { session, offset: s.length, hash: call.hash };
    } else {
      requireThat(!this.objects.has(call.path), 'conflict');
      let bytes = data;
      if (call.kind === 'finish') {
        const s = this.sessions.get(call.session);
        requireThat(s.id === call.id && s.length === call.offset && data.length === 0);
        bytes = Buffer.concat(s.parts);
        this.sessions.delete(call.session);
      }
      result = { id: 'id:' + random(8), rev: random(8), path: call.path, size: bytes.length, hash: contentHash(bytes) };
      this.objects.set(call.path, { result, bytes });
    }
    this.history.set(call.owner, { ...proof, result: { ...result }, status: 'applied' });
    if (fault === 'lost') throw new Error('response missing');
    if (fault === 'wrong') return { ...result, hash: 'invalid' };
    if (call.kind === 'unit') return call.session ? undefined : { session_id: result.session };
    return result;
  }

  audit(owner) {
    const proof = this.history.get(owner);
    if (proof?.status === 'applied' && proof.kind !== 'unit') {
      const current = this.metadata(proof.result.path);
      if (Object.keys(proof.result).some(k => proof.result[k] !== current?.[k])) return null;
    }
    return proof;
  }

  metadata(path) { return this.objects.get(path)?.result; }
}

export function fixture(project = 'wsprrypi', size = 65536, issue = false, spaced = false) {
  const data = randomBytes(size);
  agePrefix.copy(data);
  const artifact = random(16);
  const key = project + '-bundle-2026-01';
  const f = {
    schema_version: 1, project_id: project, case_id: 'ABCD-EFGH-JKMN', artifact_id: artifact,
    created_at_utc: '2026-01-01T00:00:00Z', bundle_encryption_key_id: key,
    encrypted_filename: project + '-support-ABCD-EFGH-JKMN-' + artifact + '.' + profiles.get(project).suffix + '.age',
    encrypted_size: size, encrypted_sha256: sha(data), archive_size: 1, archive_sha256: sha('x'),
  };
  if (project === 'wsprrypi') Object.assign(f, {
    issue_url: issue ? 'https://github.com/WsprryPi/WsprryPi/issues/123' : null,
    upload_state: 'encrypted_artifact_downloaded', archive_filename: 'test.tar.gz',
  });
  else Object.assign(f, { schema: 'qrssmac.support.receipt', archive_format: 'zip', app_version: 'synthetic' });
  const raw = spaced ? JSON.stringify(f).replaceAll('":', '": ').replaceAll(',"', ', "') : JSON.stringify(f, null, 2);
  return { project, receipt: Buffer.from(raw + '\n'), providerHash: contentHash(data), data };
}

export function stream(...pieces) {
  return new ReadableStream({ start(controller) {
    for (const part of pieces) controller.enqueue(part);
    controller.close();
  } });
}

export function lab(timeout = 12000, file = random(16) + '.sqlite', project = 'wsprrypi', stage = 'intake') {
  const keys = { proof: random(), source: random() };
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  const clock = { now: Date.UTC(2026, 0, 1) };
  const rule = { open: true, locked: false, pullRequest: false, denied: false, limit: 4, expires: clock.now + 86400000 };
  const policy = { enabled: true, anonymous: true, project, stage,
    free: 1800 * MiB, measured: clock.now, issues: new Map([['https://github.com/WsprryPi/WsprryPi/issues/123', rule]]),
    projects: new Map([[project, project + '-bundle-2026-01']]) };
  const sink = new Sink();
  sink.namespace = partition(project, stage).namespace;
  const open = () => {
    const db = new DatabaseSync(file);
    db.exec('PRAGMA busy_timeout=2000; PRAGMA synchronous=FULL; PRAGMA temp_store=MEMORY; PRAGMA max_page_count=4096;');
    db.transaction = fn => {
      db.exec('BEGIN IMMEDIATE');
      try {
        const result = fn();
        db.exec('COMMIT');
        return result;
      } catch (error) {
        db.exec('ROLLBACK');
        throw error;
      }
    };
    try { return new Ledger(db, keys, policy, () => clock.now); }
    catch (error) { db.close(); throw error; }
  };
  const service = ledger => new Coordinator(ledger, sink, privateKey, timeout);
  const ledger = open();
  const api = service(ledger);
  // Trusted synthetic challenge verifier, separate from the reporter.
  function request(input, source = 'origin', namespace = ledger.namespace) {
    const d = declaration(input.project, input.receipt, input.providerHash, policy.projects.get(input.project));
    const expires = clock.now + 300000;
    const nonce = random();
    const tag = mac(keys.proof, 'admit', namespace, mac(keys.source, source), sha(JSON.stringify(d)), expires, nonce);
    return { project: input.project, receipt: input.receipt, providerHash: input.providerHash, proof: { nonce, expires, tag } };
  }
  function admit(input, source = 'origin', unit) {
    return ledger.admit(request(input, source), source, unit);
  }
  return { clock, policy, rule, sink, ledger, api, request, admit, open, service, publicKey };
}

export const transfer = (api, f, g, offset = 0, bytes = f.data.subarray(offset, offset + g.unit)) =>
  api.transfer(g.id, f.project, g.grants.transfer, offset, stream(bytes));
export const complete = (api, f, g) => api.complete(g.id, f.project, g.grants.complete, f.receipt);
