import { random, contentHash, requireThat, equal } from '../src/contract.mjs';
import { partition } from '../src/partition.mjs';
import { WorkerEntrypoint } from 'cloudflare:workers';

export class ReadOnly extends WorkerEntrypoint {
  fetch(request) {
    if (request.method !== 'GET' || new URL(request.url).pathname !== '/read')
      return new Response(null, { status: 403 });
    try {
      const args = JSON.parse(request.headers.get('Dropbox-API-Arg'));
      const project = ['wsprrypi', 'qrssmac'].find(p => equal(request.headers.get('x-reader'), this.env['read_' + p]));
      const { namespace, root } = partition(project, this.env.TRIAL);
      requireThat(request.headers.get('x-namespace') === namespace && validPath(args.path, root));
      const item = objects.get(namespace + args.path);
      requireThat(args.rev === item.meta.rev);
      debit(item.project, this.env.TRIAL, 'read', item.bytes.length);
      return new Response(item.bytes, { headers: { 'x-meta': JSON.stringify(item.meta) } });
    } catch { return new Response(null, { status: 409 }); }
  }
}

function validPath(path, root) {
  return typeof path === 'string' && path.startsWith(root) &&
    /^[a-f0-9]{32}\/[a-zA-Z0-9_-][a-zA-Z0-9._-]*$/.test(path.slice(root.length));
}

const sessions = new Map(), objects = new Map();
// Synthetic per-campaign counters. New process for each trial.
const meters = new Map();
function debit(project, stage, kind, bytes) {
  const caps = partition(project, stage);
  const used = meters.get(project) ?? { calls: 0, read: 0, written: 0 };
  meters.set(project, used);
  used[kind] += bytes;
  requireThat(++used.calls <= caps.provider && used[kind] <= caps.transferBytes);
}

const store = {
  // Exercise the grant boundary inside the synthetic provider. The driver never receives a writer.
  async test(ctrl, env) {
    if (env.TRIAL !== 'controls') return;
    const pi = partition('wsprrypi', env.TRIAL);
    const qr = partition('qrssmac', env.TRIAL);
    const path = pi.root + '0'.repeat(32) + '/collision.age';
    const post = (grant, scope, route, args, body = Buffer.alloc(0)) =>
      store.fetch(new Request('https://store.invalid/' + route, {
        method: 'POST', body, headers: { 'x-writer': grant, 'x-namespace': scope.namespace,
          'Dropbox-API-Arg': JSON.stringify(args) },
      }), env);
    const empty = { content_hash: contentHash(Buffer.alloc(0)) };
    for (const bad of [env.qrssmac, env.read_wsprrypi]) {
      requireThat(!(await post(bad, pi, 'upload_session/start', empty)).ok, 'wrong writer');
    }
    const session = await (await post(env.wsprrypi, pi, 'upload_session/start', empty)).json();
    const cursor = { session_id: session.session_id, offset: 0 };
    requireThat(cursor.session_id && !(await post(env.qrssmac, qr, 'upload_session/append_v2',
      { ...empty, cursor })).ok, 'foreign session');
    for (const scope of [pi, qr]) {
      const data = Buffer.from(scope.project);
      const response = await post(env[scope.project], scope, 'upload',
        { path, mode: 'add', autorename: false, strict_conflict: true, content_hash: contentHash(data) }, data);
      requireThat(response.ok, 'namespace collision');
    }
    for (const scope of [pi, qr]) {
      const meta = await (await post(env[scope.project], scope, 'metadata', { path })).json();
      requireThat(meta.hash === contentHash(Buffer.from(scope.project)), 'wrong metadata');
    }
    console.log('Verified same-path isolation, swapped grants and foreign session rejection');
  },
  async fetch(request, env) {
    try {
      const project = ['wsprrypi','qrssmac'].find(p => equal(request.headers.get('x-writer'), env[p]));
      requireThat(project);
      const { root, namespace } = partition(project, env.TRIAL);
      requireThat(request.headers.get('x-namespace') === namespace);
      const data = Buffer.from(await request.arrayBuffer());
      debit(project, env.TRIAL, 'written', data.length);
      const route = new URL(request.url).pathname.slice(1);
      const args = JSON.parse(request.headers.get('Dropbox-API-Arg'));
      if (route === 'metadata' || route === 'upload') requireThat(validPath(args.path, root));
      if (route === 'metadata') return Response.json(objects.get(namespace + args.path).meta);
      requireThat(request.method === 'POST' && contentHash(data) === args.content_hash);
      if (route === 'upload_session/start') {
        const key = random();
        sessions.set(key, { namespace, parts: [data], offset: data.length });
        return Response.json({ session_id: key });
      }
      let bytes = data;
      if (route !== 'upload') {
        const { session_id, offset } = args.cursor;
        const session = sessions.get(session_id);
        requireThat(session.namespace === namespace && session.offset === offset);
        if (route === 'upload_session/append_v2') {
          session.parts.push(data);
          session.offset += data.length;
          return Response.json(null);
        }
        requireThat(route === 'upload_session/finish' && data.length === 0);
        bytes = Buffer.concat(session.parts);
        sessions.delete(session_id);
      }
      const target = args.commit ?? args;
      const path = target.path;
      requireThat(validPath(path, root) && target.mode === 'add' && target.autorename === false &&
        target.strict_conflict === true && !objects.has(namespace + path));
      const meta = { path, id: 'id:' + random(8), rev: random(8), size: bytes.length, hash: contentHash(bytes) };
      objects.set(namespace + path, { project, bytes, meta });
      // Fault injected only on a dedicated synthetic length in the control suite.
      if (route === 'upload_session/finish' && bytes.length === 65537)
        return new Response(null, { status: 503 });
      return Response.json(meta);
    } catch { return new Response(null, { status: 409 }); }
  },
};
export default store;
