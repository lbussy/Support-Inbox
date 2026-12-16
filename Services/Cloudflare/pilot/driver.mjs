import { random, sha, digest, mac, contentHash, declaration, requireThat } from '../src/contract.mjs';
import { verifyPair } from '../tests/verifier.mjs';
import { issue, project, sizes, namespace, origin, rootFor, folder, options, bytes, limit } from './shared.mjs';

export function describe(data, receipt) {
  const hash = contentHash(data);
  const d = declaration(project, receipt, hash, 'wsprrypi-bundle-2026-01');
  requireThat(d.issue === issue && d.ciphertextSHA256 === sha(data) && d.bytes === data.length);
  return { hash, binding: sha(JSON.stringify(d)), filename: d.filename };
}

// The host supplies test-only fixtures, capacity readings, and a telemetry decision.
// This module has no CLI, environment lookup, management access, or writer token.
export async function runPilot(config, fixtures, { capacity, checkpoint, send = fetch }) {
  requireThat(config.MODE === 'qualification');
  const root = rootFor(config);
  const ns = namespace(config), endpoint = origin(config);
  requireThat(typeof capacity === 'function' && typeof checkpoint === 'function' &&
    typeof send === 'function' && config.PUBLIC && config.CANARY !== config.LARGE);
  for (const [i, binding] of [config.CANARY,config.LARGE].entries()) {
    const {data,receipt} = fixtures[i];
    requireThat(data.length === sizes[i] && describe(data,receipt).binding === binding);
  }
  requireThat(fixtures.length === 2 && config.READER && !config.WRITER && !config.SIGNING &&
    [config.DRIVER, config.ACCESS, config.SOURCE, config.OPERATOR, config.PROOF, config.CAPACITY].every(digest));
  const assertWindow = () => requireThat(Date.now() >= Number(config.START) && Date.now() < Number(config.END));
  assertWindow();
  const counts = { requests: 0, sent: 0, readerCalls: 0, read: 0, units: 0, verified: 0 };
  const read = (url, init) => {
    assertWindow();
    requireThat(++counts.readerCalls <= 6);
    return send(url, init);
  };
  let sample;
  async function command(route, args = {}, body, admin = false, negative = false) {
    requireThat(++counts.requests <= (route === 'stop' ? 180 : 179));
    counts.sent += body?.length ?? 0;
    requireThat(counts.sent <= limit);
    const headers = { authorization: 'Bearer ' + (negative ? random() : config.ACCESS),
      'x-access': admin ? config.OPERATOR : config.DRIVER };
    if (route !== 'stop' && !negative) {
      assertWindow();
      if (!sample || Date.now() - sample.measured > 40000) sample = await capacity(ns);
      const { measured, available, namespace: observed } = sample;
      requireThat(observed === ns && Number.isSafeInteger(measured) && measured <= Date.now() &&
        Date.now() - measured <= 60000 && Number.isSafeInteger(available) && available >= 1302 * 1048576);
      headers['x-capacity'] = [measured, available,
        mac(config.CAPACITY, ns, config.START, String(measured), String(available))].join('.');
    }
    for (const [key, value] of Object.entries(args)) headers['x-' + key] = String(value);
    // A capacity refresh may have consumed the remaining window.
    if (route !== 'stop') assertWindow();
    const result = await send(endpoint + '/' + route, { ...options(), headers, body });
    if (negative) {
      requireThat(result.status === 403 && result.headers.get('cache-control') === 'no-store');
      if (result.body) await bytes(new Response(result.body), 0);
      return;
    }
    requireThat(result.headers.get('cache-control') === 'no-store');
    return JSON.parse(await bytes(result, 32768));
  }
  try {
    await command('ready', {}, undefined, true, true);
    const ready = await command('ready', {}, undefined, true);
    requireThat(ready.ready === true && ready.namespace === ns && ready.start === config.START);
    for (const [i, { data, receipt }] of fixtures.entries()) {
      requireThat(data.length === sizes[i]);
      const { hash, binding, filename } = describe(data, receipt);
      requireThat(binding === (i ? config.LARGE : config.CANARY));
      await folder(read, config.READER, config);
      const nonce = random(), expires = Date.now() + 240000;
      const proof = mac(config.PROOF, 'admit', ns, mac(config.SOURCE, config.ORIGIN_ID), binding, expires, nonce);
      const admission = await command('admit', { source:config.ORIGIN_ID, hash, nonce, expires, proof }, receipt);
      const { id, grants, unit } = admission;
      requireThat(Object.keys(admission).length === 3 && Object.keys(grants).length === 2);
      requireThat(/^[a-f0-9]{32}$/.test(id) && unit === 262144 && digest(grants.transfer) && digest(grants.complete));
      for (let offset = 0; offset < data.length; offset += unit) {
        const part = data.subarray(offset, offset + unit);
        const result = await command('unit', { id, offset, grant: grants.transfer }, part);
        requireThat(result.offset === offset + part.length && Object.keys(result).length === 1);
        counts.units++;
      }
      const result = await command('complete', { id, grant: grants.complete }, receipt);
      requireThat(Object.keys(result).length === 2 && result.status === 'stored' && result.id === id);
      const signed = await command('record', { id }, undefined, true);
      const { ciphertext, receipt: ref } = JSON.parse(signed.payload);
      requireThat(ciphertext.path === root + '/' + id + '/' + filename &&
        ref.path === ciphertext.path + '.receipt.json' && ref.id !== ciphertext.id);
      const pin = { issuer:'local-wsprrypi', audience:'support-inbox', namespace:ns, sequence:1,
        project, id, declarationHash:binding, ciphertext, receipt:ref };
      const reader = { fetch(url, init) {
        requireThat(url === 'https://content.invalid/2/files/download');
        const args = JSON.parse(init.headers['Dropbox-API-Arg']);
        const expected = args.path === ciphertext.path ? ciphertext : ref;
        requireThat(args.path === expected.path && args.rev === expected.rev &&
          expected.size === (expected === ciphertext ? data.length : receipt.length));
        counts.read += expected.size;
        requireThat(counts.read <= limit);
        return read('https://content.dropboxapi.com/2/files/download', { ...init,
          headers: { authorization:'Bearer ' + config.READER,
            'Dropbox-API-Arg':JSON.stringify({ path: 'rev:' + args.rev }) } });
      } };
      await verifyPair(reader, config.PUBLIC, signed, pin, data, receipt);
      counts.verified++;
      requireThat(await checkpoint({ ...counts }) === true);
    }
    requireThat(counts.units === 101 && counts.verified === 2);
  } finally {
    requireThat((await command('stop', {}, undefined, true)).stopped === true);
  }
  return counts;
}
