import {ops,host,within} from "./plan.mjs";
const deny=()=>new Response(null,{status:403});
const encode=s=>new TextEncoder().encode(s);
export default {
 async fetch(req,e){
  try {
   const op=new URL(req.url).pathname.split("/").pop();
   if(!host.test(e.HOST)||!["E","F"].includes(e.PHASE)||!/^\d{13}$/.test(e.START)||
     ![e.DRIVER,e.STOP].every(x=>typeof x==="string"&&/^[a-f0-9]{64}$/.test(x))||e.DRIVER===e.STOP||
     Object.keys(e).sort().join()!=="CORE,DRIVER,HOST,PHASE,START,STOP"||req.url!=="https://"+e.HOST+"/q810/"+op||req.method!=="POST"||
     req.headers.has("Origin")||req.headers.has("transfer-encoding")||
     (req.body!==null && req.headers.get("content-length")!=="0"))return deny();
   if(op!=="stop" && (!within(e)||!(e.PHASE==="E"?op==="probe":Object.hasOwn(ops,op))))return deny();
   const actual=encode(req.headers.get("Authorization")||"");
   const expected=encode("Bearer "+(op==="stop"?e.STOP:e.DRIVER));
   if(actual.length!==expected.length||!crypto.subtle.timingSafeEqual(actual,expected))return deny();
   const result=await e.CORE.dispatch(op,e.PHASE,e.START);
   if(!result || (op!=="stop"&&!within(e)))return deny();
   return Response.json(result,{headers:{"Cache-Control":"no-store"}});
  } catch {return deny()}
 }
};

