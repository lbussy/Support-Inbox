import { checkIntake } from './intake-check.mjs';
import { runPilot } from './driver.mjs';
import { origin, observation, namespace } from './shared.mjs';
import { requireThat, mac } from '../src/contract.mjs';

export default {
  async test(ctrl, env) {
    const endpoint = origin(env);
    const fixtures = [0,1].map(i=>({data:Buffer.from(env['data'+i]),receipt:Buffer.from(env['receipt'+i])}));
    if (env.MODE === 'intake') return checkIntake(env,fixtures[0]);
    const capacity = ns => ({namespace:ns,measured:Date.now(),available:1500*1048576});
    for (const [at,n] of [[Date.now()-61000,1500],[Date.now(),1301]]) {
      const free = String(n*1048576);
      const tag = mac(env.CAPACITY,namespace(env),env.START,String(at),free);
      let denied = false;
      try { observation(env, [at,free,tag].join('.'), Date.now()); } catch { denied = true; }
      requireThat(denied);
    }
    let admits = 0, stopped = false, corrupted = false;
    for (const headers of [
      {authorization:'Bearer '+env.ACCESS,'x-access':env.DRIVER},
      {authorization:'Bearer '+env.ACCESS,'x-access':env.OPERATOR,'x-capacity':'malformed'},
    ]) {
      const response = await env.TARGET.fetch(endpoint+'/stop',{method:'POST',headers,
        body:headers['x-capacity'] ? 'unexpected' : undefined});
      requireThat(response.status === 403);
    }
    let replay;
    const send = async (url,init) => {
      if (!url.startsWith(endpoint+'/')) {
        const response = await fetch(url,init);
        if (env.FAIL === 'corrupt' && url.endsWith('/download')) {
          const body = new Uint8Array(await response.arrayBuffer());
          body[0] ^= 1;
          corrupted = true;
          return new Response(body,{headers:response.headers});
        }
        return response;
      }
      if (url.endsWith('/admit')) admits++;
      // Reading a committed record is repeatable until the stop latch fires.
      if (url.endsWith('/record')) replay = new Request(url,init);
      const result = await env.TARGET.fetch(url,init);
      if (url.endsWith('/stop') && result.ok) stopped = true;

      return result;
    };
    const checkpoint = ({units,verified}) => units === (verified === 1 ? 1 : 101);
    let expiredDenied = false, outsideCalls = 0;
    try {
      await runPilot({...env, END:String(Date.now()-1)},fixtures,{
        capacity,checkpoint,send:()=>{ outsideCalls++; throw new Error('late dispatch'); },
      });
    } catch { expiredDenied = true; }
    requireThat(expiredDenied && outsideCalls === 0);
    let result;
    try { result = await runPilot(env,fixtures,{capacity,checkpoint,send}); }
    catch (error) {
      if (env.FAIL !== 'corrupt') throw error;
      requireThat(corrupted && stopped && admits === 1);
      requireThat((await env.TARGET.fetch(replay)).status === 403);
      console.log('Rejected corrupted canary and stopped before second admission');
      return;
    }
    requireThat(env.FAIL === 'success' && stopped && admits === 2);
    requireThat(result.requests === 110 && result.verified === 2 && result.units === 101 && result.readerCalls === 6);
    console.log('Verified synthetic F1',JSON.stringify(result));
    requireThat((await env.TARGET.fetch(replay)).status === 403);
    const headers = {authorization:'Bearer '+env.ACCESS,'x-access':env.OPERATOR};
    const response = await env.TARGET.fetch(endpoint+'/stop',{method:'POST',headers});
    requireThat(response.ok && (await response.json()).stopped);
  },
};
