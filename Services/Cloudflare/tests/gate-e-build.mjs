import assert from 'node:assert/strict';
import { randomBytes, createHash } from 'node:crypto';
import { readFileSync, statSync, writeFileSync } from 'node:fs';

assert.match(process.cwd(), /^\/private\/tmp\/inbox-control\.[A-Za-z0-9]+$/);
assert.equal(statSync('.').mode & 0o077, 0);
const read = file => JSON.parse(readFileSync(file));
assert.equal(read(process.env.MODULES + '/wrangler/package.json').version, '4.171.1');
const config = read('wrangler.json');
assert.deepEqual(config, {
  name: 'wsprrypi-support-qualification', main: 'src/gate-e.mjs', compatibility_date: '2026-11-01',
  no_bundle: true, send_metrics: false, workers_dev: false, preview_urls: false, routes: [],
  observability: { enabled: false }, vars: { PROJECT: 'wsprrypi', MODE: 'control-only' },
  durable_objects: { bindings: [{ name: 'CONTROL', class_name: 'QualificationControl' }] },
  migrations: [{ tag: 'e1', new_sqlite_classes: ['QualificationControl'] }],
});
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
const inputs = [config.main, 'wrangler.json'].map(file => [file, hash(readFileSync(file))]);
console.log('Module and config SHA-256', JSON.stringify(inputs));
const digest = hash(JSON.stringify(inputs));
console.log('Candidate SHA-256', digest);
assert.equal(digest, 'a8a519419a9fc405bc00bc41cf57504d7e3a8fe66947407a5ff547e9210a19b9',
  'Candidate changed. Review both inputs and update the frozen manifest before testing.');

const keys = { PROBE_KEY: randomBytes(32).toString('hex'), STOP_KEY: randomBytes(32).toString('hex') };
const bindings = values => Object.entries(values).map(([name, value]) =>
  '(name="' + name + '",text="' + value + '")').join(',');
const scenario = process.argv[2];
assert.ok(['quota', 'shutdown'].includes(scenario));
const start = Date.now();
const date = config.compatibility_date;
writeFileSync(scenario + '.capnp', `using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="driver",worker=(compatibilityDate="${date}",
 modules=[(name="driver.mjs",esModule=embed "tests/gate-e-driver.mjs")],
 bindings=[(name="TARGET",service="candidate"),${bindings({ ...keys, SCENARIO: scenario })}])),
(name="candidate",worker=(compatibilityDate="${date}",
 modules=[(name="gate-e.mjs",esModule=embed "src/gate-e.mjs")],
 durableObjectNamespaces=[(className="QualificationControl",uniqueKey="e-control",enableSql=true)],
 durableObjectStorage=(localDisk="files"),
 bindings=[(name="CONTROL",durableObjectNamespace="QualificationControl"),
 ${bindings({ ...config.vars, ...keys, CAMPAIGN_START_MS: start, START_MS: start, END_MS: start + 60000 })}])),
(name="files",disk=(path="sqlite/${scenario}",writable=true))
]);`, { mode: 0o600, flag: 'wx' });
