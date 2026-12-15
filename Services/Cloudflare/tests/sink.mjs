import { random, contentHash, requireThat, equal } from '../src/contract.mjs';
import { partition } from '../src/partition.mjs';
import { WorkerEntrypoint } from 'cloudflare:workers';

export class ReadOnly extends WorkerEntrypoint {
  fetch(request) {
    if (request.method !== 'GET' || new URL(request.url).pathname !== '/read')
      return new Response(null, { status: 403 });
    try {
      const args = JSON.parse(request.headers.get('Dropbox-API-Arg'));
      const item = objects.get(args.path);
      requireThat(args.rev === item.meta.rev);
      debit(item.project, this.env.TRIAL, 'read', item.bytes.length);
      return new Response(item.bytes, { headers: { 'x-meta': JSON.stringify(item.meta) } });
    } catch { return new Response(null, { status: 409 }); }
  }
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
  async fetch(request, env) {
    try {
      const project = ['wsprrypi','qrssmac'].find(p => equal(request.headers.get('x-writer'), env[p]));
      requireThat(project);
      const root = partition(project, env.TRIAL).root;
      const data = Buffer.from(await request.arrayBuffer());
      debit(project, env.TRIAL, 'written', data.length);
      const route = new URL(request.url).pathname.slice(1);
      const args = JSON.parse(request.headers.get('Dropbox-API-Arg'));
      if (route === 'metadata' || route === 'upload') requireThat(args.path.startsWith(root));
      if (route === 'metadata') return Response.json(objects.get(args.path).meta);
      requireThat(request.method === 'POST' && contentHash(data) === args.content_hash);
      if (route === 'upload_session/start') {
        const key = random();
        sessions.set(key, { project, parts: [data], offset: data.length });
        return Response.json({ session_id: key });
      }
      let bytes = data;
      if (route !== 'upload') {
        const { session_id, offset } = args.cursor;
        const session = sessions.get(session_id);
        requireThat(session.project === project && session.offset === offset);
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
      requireThat(path.startsWith(root) && target.mode === 'add' && target.autorename === false &&
        target.strict_conflict === true && !objects.has(path));
      const meta = { path, id: 'id:' + random(8), rev: random(8), size: bytes.length, hash: contentHash(bytes) };
      objects.set(path, { project, bytes, meta });
      // Fault injected only on a dedicated synthetic length in the control suite.
      if (route === 'upload_session/finish' && bytes.length === 65537)
        return new Response(null, { status: 503 });
      return Response.json(meta);
    } catch { return new Response(null, { status: 409 }); }
  },
};
export default store;
