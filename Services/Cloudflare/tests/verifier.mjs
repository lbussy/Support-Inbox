import { fileMetadata } from '../src/provider.mjs';
import { createPublicKey } from 'node:crypto';
import { authenticate, sha, contentHash, requireThat } from '../src/contract.mjs';

export async function verifyPair(reader, publicDER, envelope, expected, data, receipt) {
  const key = createPublicKey({ key: Buffer.from(publicDER, 'base64'), type: 'spki', format: 'der' });
  // Authenticate the signed references before using them for any lookup.
  const record = authenticate(key, envelope, expected);
  requireThat(record.declaration.ciphertextSHA256 === sha(data) && record.declaration.receiptSHA256 === sha(receipt));
  for (const [role, bytes] of [['ciphertext', data], ['receipt', receipt]]) {
    const ref = record[role];
    const response = await reader.fetch('https://content.invalid/2/files/download', {
      method: 'POST', signal: AbortSignal.timeout(5000),
      headers: { 'Dropbox-API-Arg': JSON.stringify({ path: ref.path, rev: ref.rev }) }, redirect: 'manual',
    });
    const raw = response.headers.get('Dropbox-API-Result');
    requireThat(response.status === 200 && raw && raw.length <= 16384);
    const meta = fileMetadata(JSON.parse(raw), ref.path);
    requireThat(meta.size === bytes.length && ['path', 'id', 'rev', 'size', 'hash'].every(k => meta[k] === ref[k]),
      'provider identity');
    const stored = Buffer.alloc(bytes.length);
    let offset = 0;
    for await (const chunk of response.body) {
      requireThat(chunk.length && chunk.length <= stored.length - offset);
      stored.set(chunk, offset);
      offset += chunk.length;
    }
    requireThat(offset === bytes.length);
    requireThat(stored.equals(bytes) && contentHash(stored) === meta.hash);
  }
}
