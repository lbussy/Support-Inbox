import { random, contentHash, requireThat } from '../src/contract.mjs';

const files = new Map();
let session, offset, parts, calls = 0;
export default {
  async fetch(request, env) {
    const root = env.MODE === 'intake' ? '/Incoming' : '/_Qualification/Incoming';
    const auth = request.headers.get('authorization');
    const reader = auth === 'Bearer ' + env.READER;
    requireThat(++calls <= 250 && request.method === 'POST' && !request.headers.has('x-writer'));
    const data = Buffer.from(await request.arrayBuffer());
    if (request.url === 'https://api.dropboxapi.com/2/files/get_metadata') {
      requireThat(reader || auth === 'Bearer ' + env.WRITER);
      const {path} = JSON.parse(data);
      if (path === root)
        return Response.json({'.tag':'folder',id:env.FOLDER,path_display:path});
      return Response.json(files.get(path).meta);
    }
    const base = 'https://content.dropboxapi.com/2/files/';
    requireThat(request.url.startsWith(base));
    const op = request.url.slice(base.length);
    const args = JSON.parse(request.headers.get('Dropbox-API-Arg'));
    if (op === 'download') {
      requireThat(reader && !data.length);
      const file = [...files.values()].find(f => args.path === 'rev:' + f.meta.rev);
      return new Response(file.body, {headers:{'Dropbox-API-Result':JSON.stringify(file.meta)}});
    }
    requireThat(auth === 'Bearer ' + env.WRITER && data.length <= 262144 && args.content_hash === contentHash(data));
    if (op === 'upload_session/start') {
      requireThat(!session && !args.close);
      session = random();
      offset = data.length;
      parts = [data];
      return Response.json({session_id:session});
    }
    if (op !== 'upload') {
      requireThat(session && args.cursor.session_id === session && args.cursor.offset === offset);
      if (op === 'upload_session/append_v2') {
        offset += data.length;
        parts.push(data);
        return Response.json(null);
      }
      requireThat(op === 'upload_session/finish' && !data.length);
      session = null;
    }
    const {path,mode,strict_conflict,autorename} = args.commit ?? args;
    requireThat(path.startsWith(root+'/') && !files.has(path) && mode === 'add' &&
      strict_conflict === true && autorename === false && files.size < 4);
    const body = op === 'upload' ? data : Buffer.concat(parts);
    parts = [];
    const meta = {'.tag':'file',path_display:path,path_lower:path.toLowerCase(),size:body.length,
      id:'id:'+random(12), rev:random(10), content_hash:contentHash(body)};
    files.set(path,{body,meta});
    return Response.json(meta);
  },
};
