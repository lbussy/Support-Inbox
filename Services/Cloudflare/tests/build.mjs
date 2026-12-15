// Private temporary build only. Never print the disposable bindings.
import { generateKeyPairSync } from 'node:crypto';
import { readFileSync, statSync, writeFileSync } from 'node:fs';
import { random, sha } from '../src/contract.mjs';

if (!/^\/private\/tmp\/inbox-worker\.[a-zA-Z0-9]+\/(?:pi-)?(?:controls|pilot)$/.test(process.cwd()) ||
    (statSync('.').mode & 0o077) !== 0) throw new Error('Use test-worker.sh in private scratch');

const expires = Date.now() + 600000;
const code = ['worker', 'provider', 'coordinator', 'ledger', 'partition', 'contract'].map(name => 'src/' + name + '.mjs');
const modules = names => names.map(n => '(name="' + n + '", esModule=embed "' + n + '")').join(',');
const binding = (name, value) => '(name="' + name + '", text="' + value + '")';
const run = process.argv[2];
if (!process.cwd().endsWith('/' + run)) throw new Error('Mismatched trial');
const single = run.startsWith('pi-');
const trial = single ? run.slice(3) : run;
const scope = binding('TARGET', single ? 'wsprrypi' : 'regression');
if (!['controls', 'pilot'].includes(trial)) throw new Error('Select an offline trial');
const flags = 'compatibilityDate="2026-11-01"';
console.log('Worker source SHA-256', sha(JSON.stringify([flags, ...code.map(n => [n, sha(readFileSync(n))])])));
const harness = ['build', 'driver', 'sink', 'verifier'].map(name => 'tests/' + name + '.mjs');
console.log('Trial SHA-256', sha(JSON.stringify([run, flags, ...[...code, ...harness].map(n => [n, sha(readFileSync(n))])])));
const credentials = {}, workers = [], writers = [], targets = [];
for (const project of single ? ['wsprrypi'] : ['wsprrypi', 'qrssmac']) {
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  const writer = random(), reader = random();
  const auth = { DRIVER: random(), OPERATOR: random(), SOURCE: random(), PROOF: random() };
  credentials[project] = { ...auth, READER: reader, PUBLIC: publicKey.export({type:'spki',format:'der'}).toString('base64') };
  targets.push(`(name="${project}",service="${project}")`);
  writers.push(binding(project, writer), binding('read_' + project, reader));
  workers.push(`(name="${project}",worker=(${flags},modules=[${modules(code)}],
    durableObjectNamespaces=[(className="Intake",uniqueKey="gate-b-${project}",enableSql=true)],
    durableObjectStorage=(localDisk="files"),
    bindings=[${scope},(name="LEDGER",durableObjectNamespace="Intake"),(name="STORE",service="sink"),
    ${Object.entries(auth).map(([key,value]) => binding(key,value))},
    ${binding('PROJECT',project)},${binding('TRIAL',trial)},${binding('WRITER',writer)},
    ${binding('RESERVES', Buffer.from(JSON.stringify({ project, measured: Date.now(), free: 1800,
      beta: 64, growth: 32, extra: 16 })).toString('base64'))},
    ${binding('EXPIRES',expires)},${binding('MODE','offline-v1')},
    ${binding('SIGNING',privateKey.export({type:'pkcs8',format:'der'}).toString('base64'))}]))`);
}
writeFileSync('config.capnp', `using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="driver",worker=(${flags}, modules=[${modules(['tests/driver.mjs','tests/verifier.mjs','src/provider.mjs','src/contract.mjs','src/partition.mjs'])}],
 bindings=[${scope},${targets},(name="READ",service=(name="sink",entrypoint="ReadOnly")),
 ${binding('TRIAL',trial)},${binding('AUTH',Buffer.from(JSON.stringify(credentials)).toString('base64'))}])),
${workers},
(name="files",disk=(path="sqlite",writable=true)),
(name="sink",worker=(${flags},bindings=[${scope},${writers},${binding('TRIAL',trial)}],modules=[${modules(['tests/sink.mjs','src/contract.mjs','src/partition.mjs'])}]))
]);`, { mode: 0o600, flag: 'wx' });
