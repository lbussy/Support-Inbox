import { digest, agePrefix, contentHash, mac, MiB, declaration, random, requireThat, sha } from '../src/contract.mjs';
import { partition } from '../src/partition.mjs';
import { verifyPair } from './verifier.mjs';

function fixture(project, size) {
  const data = Buffer.alloc(size, 42);
  agePrefix.copy(data);
  const id = random(16), key = project + '-bundle-2026-01';
  const prefix = project + '-support-ABCD-EFGH-JKMN-' + id;
  const pi = project === 'wsprrypi';
  const receipt = Buffer.from(JSON.stringify({
    schema_version: 1, project_id: project, case_id: 'ABCD-EFGH-JKMN', artifact_id: id,
    created_at_utc: '2026-01-01T00:00:00Z', bundle_encryption_key_id: key,
    encrypted_filename: prefix + (pi ? '.tar.gz.age' : '.zip.age'),
    encrypted_size: size, encrypted_sha256: sha(data), archive_size: 1, archive_sha256: sha('x'),
    ...pi ? { archive_filename: 'test.tar.gz', upload_state: 'encrypted_artifact_downloaded',
      issue_url: 'https://github.com/WsprryPi/WsprryPi/issues/123' } :
      { schema: 'qrssmac.support.receipt', archive_format: 'zip', app_version: 'synthetic' },
  }));
  const hash = contentHash(data);
  return { data, receipt, hash, binding: sha(JSON.stringify(declaration(project, receipt, hash, key))) };
}

export default {
  async test(ctrl, bindings) {
    const credentials = JSON.parse(Buffer.from(bindings.AUTH, 'base64'));
    const pilot = bindings.TRIAL === 'pilot';
    const totals = {};
    if (bindings.TARGET === 'wsprrypi') {
      requireThat(!bindings.qrssmac && Object.keys(credentials).join() === 'wsprrypi');
      const bytes = await exercise(bindings, credentials, 'wsprrypi', pilot);
      requireThat(bytes <= partition('wsprrypi', bindings.TRIAL).campaign);
      console.log('Single WsprryPi committed bytes', bytes);
      return;
    }
    requireThat(bindings.TARGET === 'regression');
    const run = async project => { totals[project] = await exercise(bindings, credentials, project, pilot); };
    if (pilot) {
      await run('wsprrypi');
      await run('qrssmac');
    } else {
      await Promise.all([run('wsprrypi'), run('qrssmac')]);
    }
    requireThat(totals.wsprrypi + totals.qrssmac <= 80 * MiB);
    console.log('Combined committed bytes', totals.wsprrypi + totals.qrssmac);
  },
};

async function exercise(bindings, credentials, project, pilot) {
  const env = { ...credentials[project], TARGET: bindings[project], READ: {
    fetch(url, options) {
      return bindings.READ.fetch(url, { ...options, headers: {
        ...options.headers, 'x-reader': credentials[project].READER,
        'x-namespace': partition(project, bindings.TRIAL).namespace,
      } });
    },
  } };
  const peer = project === 'wsprrypi' ? 'qrssmac' : 'wsprrypi';
  const limits = partition(project, bindings.TRIAL);
  let requests = 0, sent = 0;
  const send = async (route, fields = {}, body, access = env.DRIVER, status = 200) => {
    sent += body?.length ?? 0;
    requireThat(++requests <= limits.requests && sent <= limits.transferBytes);
    const headers = { 'x-access': access };
    for (const [key, value] of Object.entries(fields)) headers['x-' + key] = value;
    const response = await env.TARGET.fetch('https://' + project + '.invalid/' + route, { method: 'POST', headers, body });
    requireThat([status].flat().includes(response.status), 'unexpected status on ' + route + ': ' + response.status);
    if (response.status === 200) return response.json();
    requireThat((await response.text()) === '');
    return null;
  };
  const admin = (route, fields) => send(route, fields, undefined, env.OPERATOR);
  await send('accounting', {}, undefined, env.DRIVER, 403);
  requireThat((await admin('accounting')).active === 0);
  requireThat((await env.READ.fetch('https://content.invalid/2/files/upload', { method: 'POST' })).status === 403);
  const challenge = (project, hash, binding) => {
    const source = random(), nonce = random(), expires = Date.now() + 240000;
    const proof = mac(env.PROOF, 'admit', limits.namespace, mac(env.SOURCE, source), binding, expires, nonce);
    return { project, hash, source, nonce, expires, proof };
  };
  const snapshot = await admin('accounting');
  requireThat(snapshot.project === project && snapshot.environment === 'qualification' &&
    snapshot.generation === 1 && snapshot.ceiling === limits.initial);
  if (!pilot) {
    await send('accounting', {}, undefined, credentials[peer]?.OPERATOR ?? random(), 403);
    const other = fixture(peer, 65536);
    await send('admit', challenge(peer, other.hash, other.binding), other.receipt, env.DRIVER, 403);
  }
  const cases = pilot ? [['wsprrypi', 65536], ['wsprrypi', 25 * MiB], ['qrssmac', 50 * MiB]]
    : [['wsprrypi', 320 * 1024], ['qrssmac', 320 * 1024]];
  let total = 0;
  for (const [target, size] of cases) {
    if (target !== project) continue;
    const { data, receipt, hash, binding } = fixture(project, size);
    const args = challenge(project, hash, binding);
    if (!pilot) {
      await send('admit', args, receipt, random(), 403);
      await send('admit', { ...args, path: 'untrusted' }, receipt, env.DRIVER, 403);
      await send('admit', { ...args, proof: random() }, receipt, env.DRIVER, 403);
      await send('admit', args, Buffer.alloc(16385), env.DRIVER, 403);
      requireThat((await admin('accounting')).active === 0);
    }
    const admission = await send('admit', args, receipt);
    const { id, grants, unit } = admission;
    requireThat(Object.keys(admission).sort().join() === 'grants,id,unit,until' &&
      Object.keys(grants).sort().join() === 'cancel,complete,renew,transfer' &&
      Object.values(grants).every(digest) && new Set(Object.values(grants)).size === 4 &&
      /^[a-f0-9]{32}$/.test(id) && Number.isSafeInteger(admission.until) && unit === 262144);
    const fields = { project, id, grant: grants.transfer };
    const finish = { ...fields, grant: grants.complete };
    if (!pilot) {
      const replay = await send('admit', args, receipt);
      requireThat(replay.duplicate && replay.id === id && !replay.grants);
      await send('complete', finish, receipt, env.DRIVER, 403);
      await send('record', { id }, undefined, env.DRIVER, 403);
      await send('unit', { ...finish, offset: 0 }, data.subarray(0, unit), env.DRIVER, 403);
      await send('unit', { ...fields, offset: 0 }, data.subarray(0, unit + 1), env.DRIVER, 403);
      await send('unit', { ...fields, offset: 0 }, data.subarray(0, unit - 1), env.DRIVER, 403);
      await send('unit', { ...fields, offset: 1 }, data.subarray(0, unit), env.DRIVER, 403);
    }
    for (let offset = 0; offset < data.length; offset += unit) {
      const result = await send('unit', { ...fields, offset }, data.subarray(offset, offset + unit));
      requireThat(result.offset === Math.min(offset + unit, data.length) && Object.keys(result).length === 1);
    }
    const result = await send('complete', finish, receipt);
    requireThat(result.status === 'stored' && result.id === id && Object.keys(result).length === 2);
    const signed = await admin('record', { id });
    const { ciphertext, receipt: meta } = JSON.parse(signed.payload);
    const pin = { issuer: 'local-' + project, audience: 'support-inbox', namespace: limits.namespace,
      sequence: 1, project, id, declarationHash: binding, ciphertext, receipt: meta };
    const path = '/_Qualification/Incoming/' + id + '/' + JSON.parse(receipt).encrypted_filename;
    requireThat(ciphertext.path === path && meta.path === path + '.receipt.json');
    await verifyPair(env.READ, env.PUBLIC, signed, pin, data, receipt);
    if (!pilot) {
      requireThat((await send('complete', finish, receipt)).status === 'stored');
      await send('complete', finish, Buffer.from('changed'), env.DRIVER, 403);
      for (const [reader, namespace] of [
        [credentials[peer]?.READER ?? random(), limits.namespace],
        [credentials[project].READER, partition(peer, bindings.TRIAL).namespace],
        [credentials[project].READER, partition(project, 'intake').namespace],
      ]) {
        const refused = await bindings.READ.fetch('https://content.invalid/2/files/download', { method: 'POST', headers: {
          'x-reader': reader, 'x-namespace': namespace,
          'Dropbox-API-Arg': JSON.stringify({ path, rev: ciphertext.rev }),
        } });
        requireThat(refused.status === 409, 'foreign reader');
      }
      const altered = { ...signed, payload: signed.payload + ' ' };
      let reads = 0;
      const observer = { fetch(...args) { reads++; return env.READ.fetch(...args); } };
      const rejected = await verifyPair(observer, env.PUBLIC, altered, pin, data, receipt)
        .then(() => false, () => true);
      requireThat(rejected && reads === 0, 'invalid signature triggered a read');
      const replaced = { async fetch(...args) {
        const response = await env.READ.fetch(...args);
        const metadata = JSON.parse(response.headers.get('Dropbox-API-Result'));
        metadata.id = 'id:replacement';
        return new Response(response.body, { headers: { 'Dropbox-API-Result': JSON.stringify(metadata) } });
      } };
      const mismatch = await verifyPair(replaced, env.PUBLIC, signed, pin, data, receipt)
        .then(() => false, error => error.message === 'provider identity');
      requireThat(mismatch, 'changed provider identity passed');
    }
    total += data.length + receipt.length;
    requireThat((await admin('accounting')).committed === total);
    console.log('Verified synthetic pair', project, size, Math.ceil(size / unit));
  }
  if (pilot) {
    if (bindings.TARGET === 'wsprrypi') requireThat(requests === 112 && sent === total + (total - 25 * MiB - 65536));
    console.log('Pilot driver requests and payload bytes', project, requests, sent);
    return total;
  }
  if (project === 'wsprrypi' && bindings.TARGET === 'regression') {
    const cancelled = fixture('wsprrypi', 65536);
    const grant = await send('admit', challenge('wsprrypi', cancelled.hash, cancelled.binding), cancelled.receipt);
    const operation = { project: 'wsprrypi', id: grant.id };
    await send('unit', { ...operation, grant: grant.grants.transfer, offset: 0 }, cancelled.data);
    const renewal = { ...operation, grant: grant.grants.renew };
    requireThat((await send('renew', renewal)).until > grant.until);
    await send('renew', renewal, undefined, env.DRIVER, 403);
    await send('cancel', { ...operation, grant: grant.grants.cancel });
    await send('complete', { ...operation, grant: grant.grants.complete }, cancelled.receipt, env.DRIVER, 403);
    requireThat((await admin('accounting')).abandoned === cancelled.data.length + cancelled.receipt.length);
    return total;
  }
  const { data, receipt, hash, binding } = fixture(project, 65537);
  const { id, grants } = await send('admit', challenge(project, hash, binding), receipt);
  const attempt = () => send('unit', { id, project, offset: 0, grant: grants.transfer },
    data, env.DRIVER, [200, 403]);
  const attempts = await Promise.all([attempt(), attempt()]);
  requireThat(attempts.filter(a => a?.offset === data.length).length === 1);
  const finish = { id, project, grant: grants.complete };
  await send('complete', finish, receipt, env.DRIVER, 403);
  await send('complete', finish, receipt, env.DRIVER, 403);
  const liability = data.length + receipt.length;
  requireThat((await admin('accounting')).uncertain === liability);
  for (const state of ['uncertain', 'uncertain', 'quarantine'])
    requireThat((await admin('reconcile', { id })).state === state);
  await send('record', { id }, undefined, env.OPERATOR, 403);
  const end = await admin('accounting');
  requireThat(end.quarantine === liability && end.committed === total && !end.active && !end.uncertain);
  console.log('Verified contention and charged quarantine after lost finish');
  return total;
}
