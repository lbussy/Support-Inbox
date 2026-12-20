import { requireThat, random, contentHash } from '../src/contract.mjs';
const pending = new Map();
const destinations = new Set();
let calls = 0;
let anonymousReceipts = 0;
export default {
  async fetch(request,env) {
    if (request.url === "https://mock.invalid/calls") return Response.json(calls);
    calls++;
    requireThat(request.method === 'POST');
    if (request.url === 'https://api.dropboxapi.com/oauth2/token') {
      requireThat(!request.headers.has('authorization'));
      requireThat(await request.text() === 'grant_type=refresh_token&client_id=synthetic&refresh_token=test-refresh');
      return Response.json({access_token:env.WRITER});
    }
    if (request.url === 'https://api.dropboxapi.com/2/files/get_temporary_upload_link') {
      requireThat(request.headers.get('Authorization') === 'Bearer '+env.WRITER);
      const {duration,commit_info:c} = await request.json();
      requireThat(duration === 1800 && c.mode === 'add' && c.strict_conflict && !c.autorename);
      requireThat(/^\/(?:_Qualification\/)?Incoming\/(?:123|anonymous)-[a-f0-9-]{36}\.(tar\.gz\.age|receipt\.json)$/.test(c.path));
      requireThat(!destinations.has(c.path));
      destinations.add(c.path);
      if (c.path.startsWith("/Incoming/anonymous-") && c.path.endsWith(".receipt.json") && ++anonymousReceipts === 2) {
        return new Response(null, {status:503});
      }
      const link = 'https://content.dropboxapi.com/apitul/'+random();
      pending.set(link,c.path);
      return Response.json({link});
    }
    const path = pending.get(request.url);
    if (!path) return new Response(null,{status:409});
    pending.delete(request.url);
    requireThat(!request.headers.has('authorization') && request.headers.get('content-type')==='application/octet-stream');
    const data = Buffer.from(await request.arrayBuffer());
    return Response.json({'content-hash':contentHash(data),testPath:path});
  },
};
