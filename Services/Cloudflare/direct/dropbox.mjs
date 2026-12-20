import { requireThat, random, contentHash } from '../src/contract.mjs';
const pending = new Map();
const destinations = new Set();
let calls = 0;
let anonymousReceipts = 0;
export default {
  async fetch(request,env) {
    if (request.url === "https://mock.invalid/calls") return Response.json(calls);
    if (request.url.startsWith("https://api.github.com/repos/WsprryPi/WsprryPi/issues/")) {
      requireThat(request.method === "GET" && !request.headers.has("authorization"));
      const number = Number(request.url.split("/").pop());
      if (number === 128) return new Response(null,{status:429});
      if (number === 129) return Response.redirect("https://mock.invalid/");
      const record = {id:1000+number,url:request.url,number,locked:true,state:number===124?"closed":"open",
        repository_url:"https://api.github.com/repos/WsprryPi/WsprryPi"};
      if (number === 125) record.pull_request = {};
      if (number === 126) record.number++;
      if (number === 127) delete record.id;
      return Response.json(record);
    }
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
