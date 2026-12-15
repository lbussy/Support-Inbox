// Private temporary build only. Never print the disposable bindings.
import { generateKeyPairSync } from 'node:crypto';
import { readFileSync, statSync, writeFileSync } from 'node:fs';
import { random, sha } from '../src/contract.mjs';

if (!/^\/private\/tmp\/inbox-worker\.[a-zA-Z0-9]+\/(controls|pilot)$/.test(process.cwd()) ||
    (statSync('.').mode & 0o077) !== 0) throw new Error('Use test-worker.sh in private scratch');

const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const driver = random(), operator = random(), proof = random(), source = random();
const expires = Date.now() + 600000;
const code = ['worker', 'provider', 'coordinator', 'ledger', 'contract'].map(name => 'src/' + name + '.mjs');
const modules = names => names.map(n => '(name="' + n + '", esModule=embed "' + n + '")').join(',');
const binding = (name, value) => '(name="' + name + '", text="' + value + '")';
const trial = process.argv[2];
if (!['controls', 'pilot'].includes(trial)) throw new Error('Select an offline trial');
const flags = 'compatibilityDate="2026-11-01"';
console.log('Worker source SHA-256', sha(JSON.stringify([flags, ...code.map(n => [n, sha(readFileSync(n))])])));
writeFileSync('config.capnp', `using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="driver",worker=(${flags}, modules=[${modules(['tests/driver.mjs','tests/verifier.mjs','src/contract.mjs'])}],
 bindings=[(name="TARGET",service="worker"),(name="READ",service=(name="sink",entrypoint="ReadOnly")),
 ${binding('DRIVER',driver)},${binding('OPERATOR',operator)},
 ${binding('TRIAL',trial)},${binding('PROOF',proof)},${binding('SOURCE',source)},
 ${binding('PUBLIC',publicKey.export({type:'spki',format:'der'}).toString('base64'))}])),
(name="worker",worker=(${flags},modules=[${modules(code)}],
 durableObjectNamespaces=[(className="Intake",uniqueKey="local-gate-b-only",enableSql=true)],
 durableObjectStorage=(localDisk="files"),
 bindings=[(name="LEDGER",durableObjectNamespace="Intake"),(name="STORE",service="sink"),
 ${binding('DRIVER',driver)},${binding('OPERATOR',operator)},${binding('PROOF',proof)},
 ${binding('SOURCE',source)},${binding('EXPIRES',expires)},${binding('MODE','offline-v1')},
 ${binding('SIGNING',privateKey.export({type:'pkcs8',format:'der'}).toString('base64'))}])),
(name="files",disk=(path="sqlite",writable=true)),\n(name="sink",worker=(${flags},modules=[${modules(['tests/sink.mjs','src/contract.mjs'])}]))
]);`, { mode: 0o600, flag: 'wx' });
