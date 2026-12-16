import { digest, equal, mac, MiB, requireThat, sha } from '../src/contract.mjs';

export const project = 'wsprrypi';
export const sizes = [65536, 25 * MiB];
export const root = '/_Qualification/Incoming';
export const issue = 'https://github.com/WsprryPi/WsprryPi/issues/123';
export const limit = 28 * MiB;
export const options = () => ({ method: 'POST', redirect: 'manual', signal: AbortSignal.timeout(12000) });

export function namespace(config) {
  requireThat(digest(config.ACCOUNT_APP) && /^id:[A-Za-z0-9_-]{1,128}$/.test(config.FOLDER));
  return sha(JSON.stringify(['f1', project, config.ACCOUNT_APP, config.FOLDER, root]));
}

export function origin(config) {
  requireThat(/^[a-z0-9][a-z0-9-]{0,62}$/.test(config.LABEL));
  return 'https://wsprrypi-support-qualification.' + config.LABEL + '.workers.dev';
}

// The trusted operator supplies actual free bytes minus bounded nonpilot liabilities.
// Never derive a fresh timestamp from an old observation.
export function observation(config, text, now) {
  const [at, available, signature, ...extra] = text.split('.');
  requireThat(!extra.length && /^\d{13}$/.test(at) && /^\d{1,15}$/.test(available) &&
    Number(at) <= now && now - Number(at) <= 60000 &&
    Number(available) >= 1302 * MiB &&
    equal(signature, mac(config.CAPACITY, namespace(config), config.START, at, available)));
  return { free: Number(available), measured: Number(at) };
}

export async function bytes(response, max) {
  requireThat(response.status === 200 && response.body);
  const out = Buffer.alloc(max);
  let used = 0, parts = 0;
  for await (const part of response.body) {
    requireThat(part.length && ++parts <= 8192 && used + part.length <= max);
    out.set(part, used);
    used += part.length;
  }
  return out.subarray(0, used);
}

export async function folder(send, token, config) {
  const response = await send('https://api.dropboxapi.com/2/files/get_metadata', {
    ...options(), headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' },
    body: JSON.stringify({ path: root }),
  });
  const info = JSON.parse(await bytes(response, 16384));
  requireThat(info['.tag'] === 'folder' && info.id === config.FOLDER && info.path_display === root);
}
