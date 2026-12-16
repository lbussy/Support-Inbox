import { floor, partition, pool } from './partition.mjs';
import { digest, equal, mac, positive, profiles, random, requireThat, sha, units, declaration } from './contract.mjs';

const hour = 3600000;
const day = 24 * hour;
const ongoing = job => ['active', 'uncertain'].includes(job.state);

const exposed = job => job.file || (job.op?.sent && job.op.kind === 'finish');

// Use the same retry disposition during live cancellation and crash recovery.
export function stopUnsent(job) {
  requireThat(job.op && !job.op.sent, 'dispatched');
  if (job.attempts >= 4) job.state = exposed(job) ? 'quarantine' : 'abandoned';
  job.op = null;
}

// One local SQLite authority per project across processes. All transactions
// finish before provider I/O. Persistent records contain no reporter bearer.
export class Ledger {
  #db;
  #keys;
  #policy;
  #clock;
  #part;
  #generation;
  #ceiling;

  get project() { return this.#part.project; }
  get namespace() { return this.#part.namespace; }
  get environment() { return this.#part.environment; }

  constructor(database, keys, policy, clock, destinationNamespace) {
    requireThat([keys.proof, keys.source].every(digest) && keys.proof !== keys.source);
    this.#keys = keys;
    this.#policy = policy;
    this.#clock = clock;
    this.#part = partition(policy.project, policy.stage);
    if (destinationNamespace !== undefined) {
      requireThat(policy.project === "wsprrypi" && ['pilot','intake'].includes(policy.stage) && digest(destinationNamespace));
      this.#part = Object.freeze({ ...this.#part, namespace: destinationNamespace,
        // Reserve the full 28 MiB qualification allocation even after a mode change.
        initial: this.#part.initial - (policy.stage === 'intake' ? partition(policy.project, 'pilot').campaign : 0) });
    }
    this.#db = database;
    this.#db.exec('CREATE TABLE IF NOT EXISTS jobs(id TEXT PRIMARY KEY, data TEXT NOT NULL)');
    this.#db.exec('CREATE TABLE IF NOT EXISTS attempts(at INTEGER, source TEXT)');
    this.#db.exec('CREATE TABLE IF NOT EXISTS allocation(id INTEGER PRIMARY KEY, project TEXT, stage TEXT, generation INTEGER, ceiling INTEGER)');
    database.transaction(() => {
      let row = this.#allocation();
      if (!row) {
        requireThat(this.#part.stage !== 'extended' && !database.prepare('SELECT id FROM jobs LIMIT 1').get(), 'unassigned history');
        database.prepare('INSERT INTO allocation VALUES(1,?,?,1,?)')
          .run(this.project, this.#part.stage, this.#part.initial);
        row = this.#allocation();
      }
      requireThat(row.project === this.project && row.stage === this.#part.stage &&
        positive(row.ceiling) && row.ceiling <= pool && positive(row.generation), 'partition');
      this.#generation = row.generation;
      this.#ceiling = row.ceiling;
    });
  }

  #allocation() {
    return this.#db.prepare('SELECT * FROM allocation WHERE id=1').get();
  }

  close() { this.#db.close(); }

  #transaction(fn) {
    return this.#db.transaction(() => {
      const row = this.#allocation();
      requireThat(row.generation === this.#generation && row.ceiling === this.#ceiling &&
        row.stage === this.#part.stage && row.project === this.project, 'stale allocation');
      const now = this.#clock();
      requireThat(positive(now) && now < Number.MAX_SAFE_INTEGER - day, 'clock');
      return fn(now);
    });
  }

  #save(job) {
    this.#db.prepare('INSERT INTO jobs VALUES(?,?) ON CONFLICT(id) DO UPDATE SET data=excluded.data')
      .run(job.id, JSON.stringify(job));
  }

  // Server-only mutation boundary. Never return this record on the reporter channel.
  edit(id, fn) {
    requireThat(typeof id === 'string' && /^[a-f0-9]{32}$/.test(id));
    return this.#transaction(now => {
      const row = this.#db.prepare('SELECT data FROM jobs WHERE id=?').get(id);
      requireThat(row, 'unknown');
      const job = JSON.parse(row.data);
      requireThat(job.declaration.project === this.project, 'partition');
      requireThat(job.namespace === this.namespace && job.id === id && job.path === this.#part.root + id + '/' + job.declaration.filename,
        'destination');
      const result = fn(job, now);
      if (JSON.stringify(job) !== row.data) this.#save(job);
      return result;
    });
  }

  allowed(job, now) {
    const d = job.declaration;
    const rule = this.#policy.issues.get(d.issue);
    return job.namespace === this.namespace && job.path === this.#part.root + job.id + '/' + d.filename &&
      d.project === this.project && this.#policy.enabled === true && this.#policy.projects.get(d.project) === d.key &&
      (d.issue === null ? this.#policy.anonymous === true :
        rule?.open === true && rule.locked === false && rule.pullRequest === false &&
        rule.denied === false && positive(rule.expires) && now < rule.expires) &&
      now >= job.created && now < job.until;
  }

  #all(now) {
    const jobs = this.#db.prepare('SELECT data FROM jobs').all().map(row => JSON.parse(row.data));
    for (const j of jobs) {
      if (!ongoing(j)) continue;
      requireThat(j.created <= now, 'clock');
      if (now >= j.until) {
        j.state = exposed(j) ? 'quarantine' : 'abandoned';
        j.op = null;
      } else if (j.op && now >= j.op.deadline && j.state === 'active') {
        if (j.op.sent) j.state = 'uncertain';
        else stopUnsent(j);
      } else continue;
      this.#save(j);
    }
    return jobs;
  }

  accounting(report = false) {
    return this.#transaction(now => {
      const total = { active: 0, uncertain: 0, committed: 0, abandoned: 0, quarantine: 0, released: 0 };
      for (const j of this.#all(now)) if (j.state !== 'released') total[j.state] += j.charge;
      if (!report) return total;
      return { ...total, project: this.project, environment: this.environment, measured: now,
        generation: this.#generation, ceiling: this.#ceiling, limit: Math.min(this.#ceiling, this.#part.campaign) };
    });
  }

  // Move the existing test ledger forward. Never reset the daily or byte counters.
  advancePilot() {
    this.#transaction(now => {
      requireThat(this.#part.stage === 'pilot' && !this.#policy.enabled &&
        !this.#all(now).some(ongoing), 'pilot still active');
      this.#db.prepare("UPDATE allocation SET stage='extended', generation=generation+1 WHERE id=1").run();
    });
  }

  // Offline operator only. Lower the donor first. A failed second transaction
  // leaves unused space, never extra grants. Reopen handles after either change.
  static reallocate(donor, recipient, bytes) {
    requireThat(donor.project !== recipient.project && positive(bytes) &&
      donor.#part.stage === 'intake' && recipient.#part.stage === 'intake' &&
      donor.#generation === recipient.#generation && donor.#ceiling + recipient.#ceiling <= pool &&
      bytes < donor.#ceiling, 'schedule');
    const resize = (ledger, next) => ledger.#transaction(now => {
      const jobs = ledger.#all(now);
      requireThat(!ledger.#policy.enabled && !jobs.some(ongoing) &&
        jobs.reduce((n, j) => n + (j.state === 'released' ? 0 : j.charge), 0) <= next, 'liability');
      ledger.#db.prepare('UPDATE allocation SET ceiling=?, generation=generation+1 WHERE id=1').run(next);
    });
    requireThat(!recipient.#policy.enabled, 'recipient enabled');
    resize(donor, donor.#ceiling - bytes);
    resize(recipient, recipient.#ceiling + bytes);
  }

  // No cleanup permission. Only a trusted local audit can certify zero
  // residual exposure, including in-flight writes and unnamed sessions.
  release(id, audit) {
    const path = this.edit(id, job => {
      if (job.state === 'released') return null;
      requireThat(job.state === 'abandoned', 'liability');
      return job.path;
    });
    if (!path) return false;
    requireThat(audit.zeroLiability(id, path, this.namespace) === true, 'liability');
    return this.edit(id, job => {
      if (job.state === 'released') return false;
      requireThat(job.state === 'abandoned' && job.path === path, 'liability');
      job.state = 'released';
      return true;
    });
  }

  admit(input, trustedSource, unit = 256 * 1024) {
    requireThat(typeof trustedSource === 'string' && trustedSource.length > 0 && trustedSource.length <= 128);
    const source = mac(this.#keys.source, trustedSource);
    // Account for rejected attempts independently of the admission transaction.
    this.#transaction(now => {
      this.#db.prepare('DELETE FROM attempts WHERE at<=?').run(now - hour);
      const recent = this.#db.prepare('SELECT source FROM attempts').all();
      requireThat(recent.length < 50 && recent.filter(r => r.source === source).length < 12, 'rate');
      this.#db.prepare('INSERT INTO attempts VALUES(?,?)').run(now, source);
    });
    const { project, receipt, providerHash, proof } = input;
    requireThat(proof && Object.keys(proof).length === 3, 'proof');
    requireThat(Object.keys(input).length === 4 && units.includes(unit) && profiles.has(project));
    requireThat(project === this.project, 'partition');
    const d = declaration(project, receipt, providerHash, this.#policy.projects.get(project));
    const binding = sha(JSON.stringify(d));
    return this.#transaction(now => {
      const p = this.#policy;
      const jobs = this.#all(now);
      const prior = jobs.find(j => j.declaration.project === project && j.declaration.artifact === d.artifact);
      requireThat(proof && positive(proof.expires) && proof.expires > now && proof.expires <= now + 300000 &&
        digest(proof.nonce) && equal(proof.tag, mac(this.#keys.proof, 'admit', this.namespace, source,
          binding, proof.expires, proof.nonce)), 'proof');
      if (prior) {
        requireThat(prior.binding === binding && prior.source === source && prior.unit === unit &&
          prior.proof === sha(proof.tag) && prior.state === 'active' && this.allowed(prior, now), 'conflict');
        return { id: prior.id, duplicate: true };
      }
      const id = random(16);
      const path = this.#part.root + id + '/' + d.filename;
      const job = { id, path, namespace: this.namespace, source, proof: sha(proof.tag), declaration: d, binding, unit,
        stage: this.#part.stage, state: 'active', created: now, until: now + hour / 2, offset: 0, attempts: 0,
        charge: d.bytes + d.receiptBytes, op: null, grants: {} };
      requireThat(this.allowed(job, now), 'disabled');
      requireThat(jobs.length < 4096 && !jobs.some(j => j.id === id || j.proof === job.proof), 'replay');
      const today = jobs.filter(j => Math.floor(j.created / day) === Math.floor(now / day));
      const own = jobs.filter(j => j.source === source);
      requireThat(today.length < this.#part.daily && jobs.filter(j => j.stage === this.#part.stage).length < this.#part.reservations &&
        jobs.filter(ongoing).length < this.#part.concurrent && !own.some(ongoing) &&
        own.filter(j => j.created > now - hour).length < 3, 'quota');
      if (d.issue) {
        const rule = p.issues.get(d.issue);
        requireThat(positive(rule.limit) && jobs.filter(j => j.declaration.issue === d.issue &&
          j.created > now - 7 * day).length < Math.min(rule.limit, 4), 'issue');
      } else {
        requireThat(!own.some(j => !j.declaration.issue && j.created > now - day), 'anonymous');
      }
      const used = jobs.reduce((sum, j) => sum + (j.state === 'released' ? 0 : j.charge), 0);
      // The entire other allocation can race this provider snapshot.
      const peer = pool - this.#ceiling;
      const after = used + job.charge;
      requireThat(positive(p.free) && positive(p.measured) && p.measured <= now && now - p.measured <= 60000 &&
        after <= this.#ceiling && after <= this.#part.campaign &&
        after <= p.free - floor - peer, 'capacity');
      const grants = {};
      for (const action of ['transfer', 'complete', 'renew', 'cancel']) {
        grants[action] = random();
        job.grants[action] = sha(grants[action]);
      }
      this.#save(job);
      return { id, grants, unit, until: job.until };
    });
  }

  check(job, now, project, action, token) {
    requireThat(job.declaration.project === project && digest(token) && equal(job.grants[action], sha(token)), 'denied');
    requireThat(this.allowed(job, now), 'disabled');
  }

  renew(id, project, token) {
    return this.edit(id, (j, now) => {
      this.check(j, now, project, 'renew', token);
      requireThat(j.state === 'active' && j.offset > 0 && !j.op && !j.renewed, 'renewal');
      j.renewed = true;
      j.until = j.created + hour;
      return j.until;
    });
  }

  cancel(id, project, token) {
    this.edit(id, (j, now) => {
      this.check(j, now, project, 'cancel', token);
      requireThat(ongoing(j), 'terminal');
      j.state = exposed(j) ? 'quarantine' : 'abandoned';
      j.op = null;
    });
  }
}
