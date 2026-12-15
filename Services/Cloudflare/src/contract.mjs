// Local qualification model. No HTTP entry point or provider credentials.
import { createHash, createHmac, randomBytes, sign, verify, timingSafeEqual } from 'node:crypto';

export const agePrefix = Buffer.from('age-encryption.org/v1\n');
export const MiB = 1024 * 1024;
export const units = [128, 256, 512, 1024].map(k => k * 1024);
export const profiles = new Map([
  ['wsprrypi', { folder: 'WsprryPi', suffix: 'tar.gz', cap: 25 * MiB }],
  ['qrssmac', { folder: 'QRSSMac', suffix: 'zip', cap: 50 * MiB }],
]);
export const sha = data => createHash('sha256').update(data).digest('hex');
export const random = (length = 32) => randomBytes(length).toString('hex');
export const mac = (key, ...fields) => createHmac('sha256', key).update(JSON.stringify(fields)).digest('hex');
export const digest = value => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
export const equal = (a, b) => digest(a) && digest(b) && timingSafeEqual(Buffer.from(a), Buffer.from(b));
export const positive = n => Number.isSafeInteger(n) && n > 0;

export function requireThat(ok, reason = 'invalid') {
  if (!ok) throw new Error(reason);
}

export function contentHash(data) {
  const outer = createHash('sha256');
  for (let n = 0; n < data.length; n += 4 * MiB)
    outer.update(createHash('sha256').update(data.subarray(n, n + 4 * MiB)).digest());
  return outer.digest('hex');
}

// Both v1 contracts are flat. Consume a narrow JSON grammar so decoded key
// aliases, floats, nested objects and trailing material cannot silently pass.
function fields(bytes) {
  const text = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(bytes);
  const out = Object.create(null);
  const token = /[ \t\r\n]*("(?:[^"\\\x00-\x1f]|\\(?:["\\\/bfnrt]|u[0-9a-fA-F]{4}))*"|[1-9]\d*|null|[{},:])/y;
  let pos = 0;
  function take() {
    token.lastIndex = pos;
    const match = token.exec(text);
    requireThat(match);
    pos = token.lastIndex;
    return match[1];
  }
  requireThat(take() === '{');
  for (let i = 0; i < 14; i++) {
    const key = JSON.parse(take());
    requireThat(typeof key === 'string' && !Object.hasOwn(out, key) && take() === ':');
    const value = JSON.parse(take());
    requireThat(value === null || positive(value) || (typeof value === 'string' && /^[ -~]+$/.test(value)));
    out[key] = value;
    requireThat(take() === (i === 13 ? '}' : ','));
  }
  requireThat(/^[ \t\r\n]*$/.test(text.slice(pos)));
  return out;
}

export function declaration(project, raw, providerHash, approvedKey) {
  requireThat(Buffer.isBuffer(raw) && raw.length > 0 && raw.length <= 16384 && digest(providerHash));
  const p = profiles.get(project);
  requireThat(p && typeof approvedKey === 'string');
  const f = fields(raw);
  const name = project + '-support-' + f.case_id + '-' + f.artifact_id + '.' + p.suffix + '.age';
  requireThat(f.project_id === project && f.schema_version === 1 &&
    typeof f.case_id === 'string' && /^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){2}$/.test(f.case_id) &&
    typeof f.artifact_id === 'string' && /^[a-f0-9]{32}$/.test(f.artifact_id) &&
    f.encrypted_filename === name && f.bundle_encryption_key_id === approvedKey &&
    /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(f.created_at_utc) &&
    positive(f.encrypted_size) && f.encrypted_size > agePrefix.length && f.encrypted_size <= p.cap && digest(f.encrypted_sha256) &&
    positive(f.archive_size) && digest(f.archive_sha256));
  if (project === 'wsprrypi') {
    requireThat(/^wsprrypi-bundle-\d{4}-\d{2}$/.test(approvedKey) &&
      f.archive_size <= 64 * MiB && typeof f.archive_filename === 'string' &&
      /^[^/\\]*\.tar\.gz$/.test(f.archive_filename) && f.archive_filename.length <= 255 &&
      f.upload_state === 'encrypted_artifact_downloaded' &&
      (f.issue_url === null || /^https:\/\/github\.com\/WsprryPi\/WsprryPi\/issues\/[1-9]\d{0,9}$/.test(f.issue_url)));
  } else {
    requireThat(/^qrssmac-bundle-\d{4}-(0[1-9]|1[0-2])$/.test(approvedKey) &&
      f.schema === 'qrssmac.support.receipt' && f.archive_format === 'zip' &&
      typeof f.app_version === 'string' && f.app_version.length <= 128 && f.archive_size < f.encrypted_size &&
      !f.created_at_utc.startsWith('0000') && Number.isFinite(Date.parse(f.created_at_utc)) &&
      new Date(f.created_at_utc).toISOString() === f.created_at_utc.replace('Z', '.000Z'));
  }
  return { project, caseID: f.case_id, artifact: f.artifact_id, key: approvedKey,
    issue: f.issue_url ?? null, filename: name, bytes: f.encrypted_size,
    ciphertextSHA256: f.encrypted_sha256, providerHash, receiptBytes: raw.length,
    receiptSHA256: sha(raw), receiptHash: contentHash(raw) };
}

export function seal(key, record) {
  const payload = JSON.stringify(record);
  return { payload, signature: sign(null, Buffer.from(payload), key).toString('base64') };
}

// The expected binding and current metadata must come from independent trusted inputs.
export function authenticate(publicKey, envelope, expected) {
  const { payload, signature } = envelope;
  requireThat(typeof payload === 'string' && payload.length <= 16384 &&
    typeof signature === 'string' && signature.length === 88 &&
    verify(null, Buffer.from(payload), publicKey, Buffer.from(signature, 'base64')), 'signature');
  const record = JSON.parse(payload);
  requireThat(record.protocol === 'support-inbox.local.v1' && record.status === 'committed' &&
    record.issuer === expected.issuer && record.audience === expected.audience &&
    record.namespace === expected.namespace && record.id === expected.id &&
    record.declaration.project === expected.project && record.declarationHash === expected.declarationHash &&
    record.declarationHash === sha(JSON.stringify(record.declaration)) &&
    record.sequence === expected.sequence && positive(expected.sequence) &&
    ['ciphertext', 'receipt'].every(role => ['path', 'id', 'rev', 'size', 'hash'].every(
      key => record[role][key] === expected[role][key])), 'binding');
  return record;
}
