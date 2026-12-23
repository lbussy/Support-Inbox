import {DurableObject} from "cloudflare:workers";
import {seed} from "./seed.mjs";
export class Screen extends DurableObject {
 async prepare(){seed(this.ctx,this.env);return true}
}
export default {async test(_,env){
 if(!await env.SCREEN.get(env.SCREEN.idFromName("Q810-r2")).prepare())throw Error();
}};
