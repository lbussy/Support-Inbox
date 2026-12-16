import { generateKeyPairSync } from 'node:crypto';
import { writeFileSync, readFileSync, statSync } from 'node:fs';
import { random, requireThat } from '../src/contract.mjs';
import { generate } from './fixtures.mjs';
import { describe } from './driver.mjs';
requireThat(/^\/private\/tmp\/support-coordinator\.\w+\/(corrupt|success|intake)$/.test(process.cwd()) && !(statSync('.').mode & 63));
const template = JSON.parse(readFileSync('session.template.json'));
requireThat(!template.workers_dev && !template.preview_urls && !template.routes.length && template.vars.MODE === 'disabled' && template.vars.WRITES === 'disabled');
const fixtures = generate();
const [CANARY,LARGE] = fixtures.map(({data,receipt}, i) => {
  writeFileSync('data'+i,data);
  writeFileSync('receipt'+i,receipt);
  return describe(data,receipt).binding;
});
const {publicKey,privateKey} = generateKeyPairSync('ed25519');
const now = Date.now();
const intake = process.argv[2] === 'intake';
const common = { CANARY,LARGE, ORIGIN_ID:random(), MODE:intake ? 'intake' : 'qualification', ACCOUNT_APP:random(), FOLDER:'id:offline',
  ACCESS:random(), DRIVER:random(), OPERATOR:random(), SOURCE:random(), PROOF:random(), CAPACITY:random(),
  FIRST:now-10000, START:now-1000, END:now+600000 };
const grants = { WRITER: random(), READER: random(), FOLDER:common.FOLDER, MODE:common.MODE };
const modules = names => names.map(n => '(name="'+n+'.mjs",esModule=embed "'+n+'.mjs")');
const bindings = obj => Object.entries(obj).map(([k,v]) => '(name="'+k+'",text='+JSON.stringify(String(v))+')');
const flags = 'compatibilityDate="'+template.compatibility_date+'"';
const base = ['src/contract','src/provider','src/partition','pilot/shared'];
const driver = {...common,FAIL:process.argv[2],READER:grants.READER,PUBLIC:publicKey.export({type:'spki',format:'der'}).toString('base64')};
const {CANARY:small,LARGE:large,ORIGIN_ID:source,...settings} = common;
const worker = {...settings,KEY_ID:'wsprrypi-bundle-2026-01',ANONYMOUS:intake ? 'enabled' : 'disabled',
  ISSUES:JSON.stringify([{url:'https://github.com/WsprryPi/WsprryPi/issues/123',limit:2,expires:common.END}]),WRITES:'enabled',WRITER:grants.WRITER,
  SIGNING:privateKey.export({type:'pkcs8',format:'der'}).toString('base64')};
writeFileSync('config.capnp', `using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="driver",worker=(${flags},modules=[${modules(['pilot/check','pilot/intake-check','pilot/driver','tests/verifier',...base])}],
  globalOutbound="mock",bindings=[${bindings(driver)},(name="TARGET",service="worker"),
  ${['data0','data1','receipt0','receipt1'].map(n=>'(name="'+n+'",data=embed "'+n+'")')}])),
(name="worker",worker=(${flags},modules=[${modules(['bundle'])}],
  durableObjectNamespaces=[(className="Inbox",uniqueKey="offline-f1",enableSql=true)],
  durableObjectStorage=(localDisk="files"),globalOutbound="mock",
  bindings=[${bindings(worker)},(name="INBOX",durableObjectNamespace="Inbox")])),
(name="files",disk=(path="sqlite",writable=true)),
(name="mock",worker=(${flags},bindings=[${bindings(grants)}],modules=[${modules(['pilot/mock','src/contract'])}]))
]);`, {flag:'wx',mode:0o600});
