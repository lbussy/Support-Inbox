import { contentHash, requireThat } from '../src/contract.mjs';
export default {
  async test(ctrl,env) {
    const issue = (service, id=123, headers={}, body) =>
      service.fetch('https://support.wsprrypi.net/v1/issues/'+id+'/uploads',{method:'POST',headers,body});
    // A missing issue distinguishes authorized qualification from a closed route
    // without reserving a link. A bare 403 cannot establish readiness.
    const probe = {authorization:'Bearer '+env.ACCESS};
    for (const [service,headers,message] of [
      [env.disabled,probe,'Closed'],
      [env.qualification,{},'Closed'],
      [env.qualification,probe,'Issue closed'],
    ]) {
      const response = await issue(service,999,headers);
      requireThat(response.status===403 && await response.text()===message);
    }
    requireThat((await issue(env.qualification)).status===403);
    requireThat((await issue(env.beta,124)).status===403);
    requireThat((await issue(env.beta,999)).status===403);
    requireThat((await issue(env.beta,123,{},'bad')).status===400);
    const auth = {authorization:'Bearer '+env.ACCESS};
    for (const i of [0,1]) {
      const response = await issue(env.qualification,123,auth);
      requireThat(response.ok && response.headers.get('cache-control')==='no-store');
      const links = await response.json();
      requireThat(Object.keys(links).sort().join() === 'bundle,receipt');
      let stem;
      for (const [label,key,suffix] of [['bundle','data','.tar.gz.age'],['receipt','receipt','.receipt.json']]) {
        const body = Buffer.from(env[key+i]);
        const result = await fetch(links[label],{method:'POST',headers:{'Content-Type':'application/octet-stream'},body});
        const meta = await result.json();
        requireThat(meta['content-hash']===contentHash(body) && meta.testPath.startsWith('/_Qualification/Incoming/'));
        stem ??= meta.testPath.slice(0,-suffix.length);
        requireThat(meta.testPath===stem+suffix);
      }
      console.log('Verified two direct posts for encrypted bytes',env['data'+i].byteLength);
    }
    requireThat((await issue(env.qualification,125,auth)).status===429);
    for (const Origin of ["null", "http://pi.test", "https://pi.test.evil.invalid"]) {
      const denial = await issue(env.beta,123,{Origin});
      requireThat(denial.status===403 && !denial.headers.has('Access-Control-Allow-Origin'));
    }
    const fromConsole = await issue(env.beta,123,{Origin:"https://pi.test"});
    requireThat(fromConsole.headers.get("Access-Control-Allow-Origin")==="https://pi.test" &&
      !fromConsole.headers.has("Access-Control-Allow-Credentials"));
    const pair = await fromConsole.json();
    const result = await fetch(pair.receipt,{method:'POST',headers:{'content-type':'application/octet-stream'},body:env.receipt0});
    requireThat((await result.json()).testPath.startsWith('/Incoming/'));
    const concurrent = await Promise.all([issue(env.beta),issue(env.beta)]);
    requireThat(concurrent.map(x=>x.status).sort().join()==='200,429');
  },
};
