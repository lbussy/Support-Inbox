import { createPublicKey } from 'node:crypto';
import { authenticate, sha, contentHash, requireThat } from '../src/contract.mjs';

export async function verifyPair(reader, publicDER, envelope, expected, data, receipt) {
  const key = createPublicKey({ key: Buffer.from(publicDER, 'base64'), type: 'spki', format: 'der' });
  // Authenticate the signed references before using them for any lookup.
  const record = authenticate(key, envelope, expected);
  requireThat(record.declaration.ciphertextSHA256 === sha(data) && record.declaration.receiptSHA256 === sha(receipt));
  for (const [role, bytes] of [['ciphertext', data], ['receipt', receipt]]) {
    const ref = record[role];
    const response = await reader.fetch('https://store.invalid/read', {
      headers: { 'Dropbox-API-Arg': JSON.stringify({ path: ref.path, rev: ref.rev }) }, redirect: 'manual',
    });
    requireThat(response.ok);
    const meta = JSON.parse(response.headers.get('x-meta'));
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
