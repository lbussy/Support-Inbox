// Offline workerd service bindings only. The supervised driver refuses intake mode.
import { random, mac, sha, declaration, contentHash, requireThat } from '../src/contract.mjs';
import { origin, namespace, project } from './shared.mjs';
import { verifyPair } from '../tests/verifier.mjs';

export async function checkIntake(env, {data,receipt}) {
  const ns = namespace(env);
  const other = namespace({...env,MODE:'qualification'});
  requireThat(other !== ns);
  const available = String(1600 * 1048576);
  const at = String(Date.now());
  const send = async (path, args, body, admin = false, denied = false) => {
    const headers = {authorization:'Bearer '+env.ACCESS, 'x-access':admin ? env.OPERATOR : env.DRIVER,
      'x-capacity':[at,available,mac(env.CAPACITY,ns,env.START,at,available)].join('.')};
    for (const [key,value] of Object.entries(args)) headers['x-'+key] = String(value);
    const response = await env.TARGET.fetch(origin()+'/'+path,{method:'POST',headers,body});
    requireThat(response.status === (denied ? 403 : 200),path);
    if (!denied) return response.json();
  };
  const raw = Buffer.from(JSON.stringify({...JSON.parse(receipt),issue_url:null}));
  const hash = contentHash(data);
  const d = declaration(project,raw,hash,'wsprrypi-bundle-2026-01');
  const source = random(), nonce = random(), expires = Date.now()+60000;
  const binding = sha(JSON.stringify(d));
  const args = scope => ({source,hash,nonce,expires,proof:mac(env.PROOF,'admit',scope,
    mac(env.SOURCE,source),binding,expires,nonce)});
  await send('admit',args(other),raw,false,true);
  const {id,grants} = await send('admit',args(ns),raw);
  await send('unit',{id,grant:grants.transfer,offset:0},data);
  await send('complete',{id,grant:grants.complete},raw);
  const signed = await send('record',{id},undefined,true);
  const {ciphertext,receipt:ref} = JSON.parse(signed.payload);
  requireThat(ciphertext.path === '/Incoming/'+id+'/'+d.filename && ref.path === ciphertext.path+'.receipt.json');
  const reader = {fetch(url,init) {
    const {rev} = JSON.parse(init.headers['Dropbox-API-Arg']);
    return fetch('https://content.dropboxapi.com/2/files/download',{...init,
      headers:{authorization:'Bearer '+env.READER,'Dropbox-API-Arg':JSON.stringify({path:'rev:'+rev})}});
  }};
  await verifyPair(reader,env.PUBLIC,signed,{issuer:'local-wsprrypi',audience:'support-inbox',
    namespace:ns,sequence:1,project,id,declarationHash:binding,ciphertext,receipt:ref},data,raw);
  await send('stop',{},undefined,true);
  await send('record',{id},undefined,true,true);
  console.log('Offline intake verified anonymous upload, distinct root, foreign proof denial, and stop');
}
