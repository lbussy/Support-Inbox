import { contentHash, requireThat } from '../src/contract.mjs';
export default {
  async test(ctrl,env) {

    for (const service of [env.disabled,env.qualification]) {
      for (const action of ["create","redeem"]) {
        const denied = await buffered(service.fetch("https://support.wsprrypi.net/v1/invitations/"+action,
          {method:"POST",headers:{Authorization:"Bearer "+env.ACCESS}}));
        requireThat(denied.status===403);
      }
    }
    // Disabled recovery can inspect the beta ledger without reopening issuance.
    for (const [action,credential,code] of [
      ["create",env.ADMIN,403],["redeem",env.ADMIN,403],["status",env.READER,404],
      ["status",env.ADMIN,403],["revoke",env.READER,403],["revoke",env.ADMIN,404]
    ]) {
      const response = await buffered(env.disabled.fetch("https://support.wsprrypi.net/v1/invitations/"+action, {
        method:"POST", headers:{"Content-Type":"application/json", Authorization:"Bearer "+credential},
        body:JSON.stringify({id:crypto.randomUUID()})
      }));
      requireThat(response.status === code);
    }
    const declaration = '{"client_protocol":2}';
    const json = {"Content-Type":"application/json"};
    const issue = (service, id=123, headers={}, body=env.ISSUE_WIRE ?? declaration) =>
      rawIssue(service,id,{...json,...headers},body);
    const rawIssue = (service, id, headers, body) =>
      buffered(service.fetch('https://support.wsprrypi.net/v1/issues/'+id+'/uploads',{method:'POST',headers,body}));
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
    const streamed = (...chunks) => new ReadableStream({
      start(controller) {
        for (const chunk of chunks) controller.enqueue(new TextEncoder().encode(chunk));
        controller.close();
      },
    });
    const invalid = [
      streamed(declaration,"x"), streamed(declaration.slice(0,10),declaration.slice(10,-1)),
      undefined, "", "{", "{}", "null", "[]", "bad", declaration.slice(0,-1),
      " "+declaration, declaration+"\n", "\uFEFF"+declaration, declaration+"x".repeat(65536),
      '{"client_protocol":2,"extra":0}', '{"client_protocol":2,"client_protocol":2}',
      ...['"2"', 'true', 'null', '2.0', '2e0', '1', '3'].map(value=>'{"client_protocol":'+value+'}'),
    ];
    for (const [headers,body] of [
      [{},undefined], [{},new Uint8Array(0)], ...invalid.map(body=>[json,body]), [{},new TextEncoder().encode(declaration)],
      [{"Content-Type":"text/plain"},declaration],
      [{"Content-Type":"application/json; charset=utf-8"},declaration],
      [{"Content-Type":"application/json, application/json"},declaration],
      [{...json,"Content-Encoding":"gzip"},declaration],
    ]) {
      const response = await rawIssue(env.beta,123,headers,body);
      requireThat(response.status===400 && response.headers.get("cache-control")==="no-store" &&
        await response.text()==="Issue protocol 2 required");
    }
    requireThat((await issue(env.qualification,123,probe,"")).status===400);
    requireThat(await (await fetch("https://mock.invalid/calls")).json()===0);
    console.log("Incompatible declarations refused before provider access");
    const split = streamed(declaration.slice(0,10),declaration.slice(10));
    const closed = await issue(env.beta,999,{},split);
    requireThat(closed.status===403 && await closed.text()==="Issue closed");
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

    const fromConsole = await issue(env.beta,123,{Origin:"https://pi.test","Content-Type":"Application/JSON"});
    requireThat(fromConsole.headers.get("Access-Control-Allow-Origin")==="https://pi.test" &&
      !fromConsole.headers.has("Access-Control-Allow-Credentials"));
    const pair = await fromConsole.json();
    const result = await fetch(pair.receipt,{method:'POST',headers:{'content-type':'application/octet-stream'},body:env.receipt0});
    requireThat((await result.json()).testPath.startsWith('/Incoming/'));

    const concurrent = await Promise.all([issue(env.beta),issue(env.beta)]);
    requireThat(concurrent.map(x=>x.status).sort().join()==='200,429');
    for (const response of concurrent) await response.arrayBuffer();
    console.log("Issue quota checks complete");
    await invitations(env);
    requireThat((await issue(env.auto,123,{},"{}")).status === 400);
    const before = await (await fetch("https://mock.invalid/calls")).json();
    for (const [id,expected] of [[124,403],[125,403],[126,403],[127,503],[128,503],[129,403]])
      requireThat((await issue(env.auto,id)).status === expected);
    requireThat(await (await fetch("https://mock.invalid/calls")).json() === before);
    const race = await Promise.all([issue(env.auto),issue(env.auto)]);
    requireThat(race.map(r=>r.status).sort().join() === "200,429");
    requireThat((await issue(env.auto)).status === 429);
    const manage = (action,data,key=env.ADMIN) => buffered(env.auto.fetch(
      "https://support.wsprrypi.net/v1/invitations/"+action,
      {method:"POST",headers:{...json,Authorization:"Bearer "+key},body:JSON.stringify(data)}));
    const ids = Array.from({length:6},()=>crypto.randomUUID());
    const pins = await Promise.all(ids.map(id=>manage("create",{id})));
    requireThat(pins.map(r=>r.status).sort().join()==="201,201,201,201,201,409");
    const index = pins.findIndex(r=>r.ok);
    const {pin} = await pins[index].json();
    const redeem = () => buffered(env.auto.fetch("https://support.wsprrypi.net/v1/invitations/redeem",
      {method:"POST",headers:{...json,"CF-Connecting-IP":"192.0.2.8"},
       body:JSON.stringify({pin,case_id:"ABCD-0123-4567",artifact_id:"b".repeat(32)})}));
    requireThat((await Promise.all([redeem(),redeem()])).map(r=>r.status).sort().join()==="200,403");
    requireThat((await manage("grants",{after:"0"})).status===403);
    const {rows} = await (await manage("grants",{after:"0"},env.READER)).json();
    requireThat(rows.length===2 && rows[0].stem.startsWith("123-") &&
      rows[1].invitation===ids[index] && !("pin" in rows[1]));
    const next = await (await manage("grants",{after:"2"},env.READER)).json();
    requireThat(next.rows.length===0);
    const other = pins.findIndex((r,i)=>i!==index && r.ok);
    requireThat((await manage("revoke",{id:ids[other]})).ok);
    requireThat((await manage("create",{id:crypto.randomUUID()})).status===201);
    {
      const grant = rows[0], links = await race.find(r=>r.ok).json();
      for (const [key,suffix,data] of [["bundle",".tar.gz.age",env.data0],["receipt",".receipt.json",env.receipt0]]) {
        const uploaded = await fetch(links[key],{method:"POST",headers:{"Content-Type":"application/octet-stream"},body:data});
        const meta = await uploaded.json();
        requireThat(meta.testPath==="/Incoming/"+grant.stem+suffix && meta["content-hash"]===contentHash(Buffer.from(data)));
      }
    }
    console.log("Automatic issues, simultaneous invitations and grant history passed");
  },
};

async function invitations(env) {
  const call = async (action, data, admin = true, source = "192.0.2.1") =>
    buffered(env.pin.fetch("https://support.wsprrypi.net/v1/invitations/" + action, {
      method:"POST", body:typeof data === "string" ? data : JSON.stringify(data),
      headers:{"Content-Type":"application/json","CF-Connecting-IP":source,
        ...(admin ? {Authorization:"Bearer " + (action === "status" || admin === "reader" ? env.READER : env.ADMIN)} : {})}
    }));
  const first = {id:crypto.randomUUID()}, second = {id:crypto.randomUUID()};
  const fields = {case_id:"ABCD-0123-4567",artifact_id:"b".repeat(32)};
  const redeem = pin => call("redeem",{...fields,pin},false);
  requireThat((await call("create",first,false)).status === 403);
  requireThat((await call("create",first,"reader")).status === 403);
  const before = Date.now();
  const created = await call("create",first);
  requireThat(created.status === 201 && created.headers.get("cache-control")==="no-store");
  const {pin,expires} = await created.json();
  requireThat(expires >= before + 86_400_000 && expires <= Date.now() + 86_400_000);
  requireThat(/^\d{6}$/.test(pin));
  requireThat((await call("create",second)).status === 409);
  requireThat((await call("revoke",first)).ok);
  requireThat((await redeem(pin)).status === 403);
  requireThat((await call("create",first)).status === 409);
  const active = await (await call("create",second)).json();
  requireThat(active.pin && active.pin !== pin);
  const raw = env.WIRE ? new TextDecoder().decode(env.WIRE).replace('"000001"', JSON.stringify(active.pin))
    : JSON.stringify({...fields,pin:active.pin});
  for (const body of [raw.replace("{",'{"pin":"000000",'),raw+" ".repeat(513),
      {...fields,pin:123456},{...fields,pin:active.pin,issue_url:null},{...fields,pin:"12345"}]) {
    requireThat((await call("redeem",body,false)).status === 403);
  }
  for (const headers of [{}, {Origin:"https://pi.test","CF-Connecting-IP":"192.0.2.1"}]) {
    const denied = await buffered(env.pin.fetch("https://support.wsprrypi.net/v1/invitations/redeem", {
      method:"POST",headers:{"Content-Type":"application/json",...headers},body:raw
    }));
    requireThat(denied.status === 403);
  }
  const responses = await Promise.all([call("redeem",raw,false),call("redeem",raw,false)]);
  requireThat(responses.map(x=>x.status).sort().join()==="200,403");
  const record = await (await call("status",second)).json();
  requireThat(record.stem && record.stem !== second.id && record.id === second.id);
  const links = await responses.find(x=>x.ok).json();
  for (const [key,suffix] of [["bundle",".tar.gz.age"],["receipt",".receipt.json"]]) {
    const result = await fetch(links[key],{method:"POST",body:"fixture",headers:{"Content-Type":"application/octet-stream"}});
    requireThat((await result.json()).testPath==="/Incoming/anonymous-"+record.stem+suffix);
  }
  requireThat((await call("status",second,false)).status === 403);
  const row = await (await call("status",{stem:record.stem})).json();
  requireThat(row.state==="consumed" && row.case_id===fields.case_id && row.artifact_id===fields.artifact_id &&
    !("pin" in row) && !("verifier" in row));
  const lost = {id:crypto.randomUUID()};
  const partial = await (await call("create",lost)).json();
  const failure = await redeem(partial.pin);
  requireThat(failure.status===503 && !(await failure.text()).includes("https://"));
  requireThat((await redeem(partial.pin)).status===403);
  requireThat((await (await call("status",lost)).json()).state==="consumed");
  const replacement = await call("create",{id:crypto.randomUUID()});
  requireThat(replacement.status === 201);
  await replacement.arrayBuffer();
  for (let i=0;i<2;i++) requireThat((await redeem(pin)).status===403);
  requireThat((await redeem(pin)).status===429);
  for (let i=0;i<5;i++) requireThat((await call("redeem",{...fields,pin},false,"192.0.2.2")).status===403);
  requireThat((await call("redeem",{...fields,pin},false,"192.0.2.3")).status===429);
  console.log("Invitation lifecycle, replay, authentication, limits and pairing passed");
}

async function buffered(pending) {
  const response = await pending;
  return new Response(await response.arrayBuffer(), {status:response.status,headers:response.headers});
}
