import {WorkerEntrypoint} from "cloudflare:workers";
const pathFor = (j, part) => j.prefix + (part === "bundle" ? ".tar.gz.age" : ".receipt.json");

// Private loopback only. No object storage or external fetch.
export class Sink extends WorkerEntrypoint {
  async fetch(req) {
    const reader=req.body.getReader();
    const digest=new crypto.DigestStream("SHA-256"), writer=digest.getWriter();
    let n=0;
    while (true) {
      const {done,value}=await reader.read();
      if(done) break;
      if(!n) await new Promise(resolve=>setTimeout(resolve,30));
      n+=value.byteLength;
      check(n<=26214400,413);
      await writer.write(value);
    }
    await writer.close();
    return Response.json({size:n,sha:hex(await digest.digest)});
  }
}
function privateSink(ctx,job,ref){
  let staged, receipt;
  const consume=async (body,signal,size,expected)=>{
    const response=await ctx.exports.Sink.fetch("https://sink.invalid/consume",{method:"POST",body,signal});
    check(response.ok,502);
    const r=await response.json();
    check(r.size===size && r.sha===expected,422);
    return r;
  };
  const bundleMeta={path_lower:pathFor(job,"bundle").toLowerCase(),size:ref.size,content_hash:ref.db};
  return {
    async start(body,signal){
      staged=await consume(body,signal,ref.size,ref.sha);
      return {session_id:"sink"};
    },
    async finish(path,session,size){
      check(staged && session==="sink" && path===pathFor(job,"bundle") && staged.size===size);
      return bundleMeta;
    },
    async send(path,bytes,signal){
      check(path===pathFor(job,"receipt"));
      const r=await consume(bytes,signal,ref.receiptSize,ref.receipt);
      receipt={path_lower:path.toLowerCase(),size:r.size,content_hash:await hash(await crypto.subtle.digest("SHA-256",bytes))};
      return receipt;
    },
    async api(op,{path}){
      check(op==="get_metadata" && job.sent);
      if(path===pathFor(job,"bundle"))return bundleMeta;
      check(path===pathFor(job,"receipt") && receipt);
      return receipt;
    }
  };
}
