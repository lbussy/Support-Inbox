import { existsSync, writeFileSync, readFileSync } from 'node:fs';
import { generate } from '../pilot/fixtures.mjs';
import { random, requireThat } from '../src/contract.mjs';

const config = JSON.parse(readFileSync('candidate.template.json'));
requireThat(config.main === 'src/direct.mjs' && config.vars.MODE === 'disabled' && !config.workers_dev && !config.preview_urls &&
  !config.routes.length && config.vars.BROWSER_ORIGINS.length === 0 && !Object.keys(config.vars.OPEN_ISSUES).length);
const fixtures = generate();
const data = [];
if (existsSync("wire")) data.push('(name="WIRE",data=embed "wire")');
if (existsSync("issue-wire")) data.push('(name="ISSUE_WIRE",data=embed "issue-wire")');
for (const [index,pair] of fixtures.entries()) {
  for (const [role,bytes] of Object.entries(pair)) {
    const name = role + index;
    writeFileSync(name,bytes,{flag:'wx',mode:0o600});
    data.push('(name="'+name+'",data=embed "'+name+'")');
  }
}
const flags = 'compatibilityDate="'+config.compatibility_date+'",globalOutbound="mock"';
const modules = names => names.map(n => '(name="'+n+'.mjs",esModule=embed "'+n+'.mjs")');
const expires = new Date(Date.now()+300000).toISOString();
const issues = JSON.stringify(JSON.stringify({123:{limit:2,expires},124:{limit:1,expires:'2000-01-01'},125:{limit:1,expires}}));
const token = random(), access = random(), admin = random(), reader = random();
// Beta must ignore stale one-pair limits. The PIN fixture omits both
// obsolete bindings, while qualification retains its two-request cap.
const services = ['disabled','qualification','beta','pin','auto'].map(mode=>`
(name="${mode}",worker=(${flags},modules=[${modules(['issuer'])}],
 durableObjectNamespaces=[(className="Inbox",uniqueKey="direct-${mode}",enableSql=true)],
 durableObjectStorage=(localDisk="files"),bindings=[
 (name="INBOX",durableObjectNamespace="Inbox"),(name="MODE",text="${["auto","pin"].includes(mode)?"beta":mode}"),
 (name="BROWSER_ORIGINS",json=${JSON.stringify(JSON.stringify(["https://pi.test"]))}),
 (name="OPEN_ISSUES",json=${issues}),
 ${mode === 'qualification' ? '(name="DAILY_LIMIT",text="2"),' : ''}
 ${mode === 'beta' ? '(name="DAILY_LIMIT",text="1"),(name="PAIR_BUDGET_BYTES",text="26230784"),' : ''}
 ${['beta','pin','auto','disabled'].includes(mode) ? `(name="CLIENT_PROTOCOL",text="2"),(name="POLICY_GENERATION",text="7"),
 (name="POLICY_EXPIRES",text="${Date.parse("2099-12-31T23:59:59Z")}"),
 (name="PIN_READER",text="${reader}"),(name="PIN_ADMIN",text="${admin}"),(name="PIN_KEY",text="${random()}"),` : ''}
 ${mode === 'auto' ? '(name="ISSUE_MODE",text="automatic"),(name="PIN_LIMIT",text="5"),' : ''}
 ${['auto','beta','pin'].includes(mode) ? '(name="DROPBOX_APP_KEY",text="synthetic"),(name="DROPBOX_REFRESH_TOKEN",text="test-refresh")' :
   `(name="ACCESS",text="${access}"),(name="WRITER",text="${token}")`}]))`);
writeFileSync('config.capnp',`using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="driver",worker=(${flags},modules=[${modules(['direct/test','src/contract'])}],
 bindings=[(name="disabled",service="disabled"),(name="qualification",service="qualification"),
 (name="auto",service="auto"),(name="pin",service="pin"),(name="READER",text="${reader}"),(name="ADMIN",text="${admin}"),(name="beta",service="beta"),(name="ACCESS",text="${access}"),${data}])),
${services},
(name="files",disk=(path="sqlite",writable=true)),
(name="mock",worker=(compatibilityDate="${config.compatibility_date}",
 bindings=[(name="WRITER",text="${token}")],modules=[${modules(['direct/dropbox','src/contract'])}]))
]);`,{flag:'wx'});
