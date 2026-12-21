#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r11-offline.XXXXXXXX)
echo "R11 offline evidence: $out"
bash "$root/../q810-r10/offline.sh" > "$out/history.log"
prior=$(sed -n 's/^R10 offline evidence: //p' "$out/history.log")
[[ "$prior" =~ ^/private/tmp/Q810-r10-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "0c57b571b81902569dc3fd5db764fe67c620747f737cb3d0341deee14802dc3d  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
mkdir "$out/grants"
cp "$prior"/*.mjs "$prior"/*.json "$out/"
cp "$prior"/grants/*.mjs "$out/grants/"
modules="$PWD/../WsprryPi/support/dropbox-issuer/node_modules"
base="$prior"
for rev in 9 8 7; do
 base=$(sed -n "s/^R$rev offline evidence: //p" "$base/history.log")
 [[ "$base" =~ ^/private/tmp/Q810-r$rev-offline\.[a-zA-Z0-9]+$ ]]
done
(cd "$base"; echo "8e3872b88ea3b7c7a9be29be16d95e2ab34abdb950ced3211ad550b77650119d  SHA256SUMS"|shasum -a 256 -c -;shasum -a 256 -c SHA256SUMS >/dev/null)
cp "$base"/{test,seed}.capnp "$out/"
cp "$prior"/candidate.mjs "$out/r10.mjs"
cp "$prior"/telemetry.mjs "$out/r10-telemetry.mjs"
cp "$root"/*.mjs "$root/offline.sh" "$out/"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" MODULES="$modules" CI=true WRANGLER_SEND_METRICS=false sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 -I - <<'PY'
import errno,socket
from pathlib import Path
with socket.socket() as sock:
 if sock.connect_ex(("127.0.0.1",1)) not in (errno.EPERM,errno.EACCES):raise RuntimeError()
def replace(file,old,new):
 p=Path(file)
 s=p.read_text()
 if s.count(old)!=1:raise RuntimeError(file)
 p.write_text(s.replace(old,new))
replace("supervisor.mjs",'      exposed = false;\n      step = "denial";','      step = "denial";')
replace("supervisor.mjs",'      step = "evidence";','      exposed = false;\n      step = "evidence";')
replace("supervisor.mjs",r"binding\.namespace|denial",r"binding\.(namespace|constant|service|unexpected)|bindings\.(count|required|type)|worker\.identity|version\.(identity|new)|route|observability|logging\.(private|disabled)|namespace\.unpinned|denial")
for f in ["issuance","reservation"]:
 replace("grants/"+f+".mjs","Q810R10-","Q810R11-")
replace("grants/issuance.mjs","observability, start})","observability, start, reserveDays})")
replace("grants/issuance.mjs", """Number.isSafeInteger(start) && String(start).length === 13 &&
    utc(start).slice(0, 10) === utc(start + 240 * minute).slice(0, 10));""",
"""Number.isSafeInteger(start) && start >= 1000000000000 && start < 10000000000000);
  // One set of charges through closure. No credit for a provider reset.
  const first = utc(start).slice(0,10);
  const lastDay = utc(start + 240 * minute - 1).slice(0,10);
  if (first !== lastDay) {
    requireCheck(Array.isArray(reserveDays) && reserveDays.length === 2 &&
      reserveDays[0] === first && reserveDays[1] === lastDay);
  }""")
replace("grants/issuance.test.mjs","const mutations=[","""// The original late-start rejection still applies without reserve evidence.
for(const [when,end] of [
  ["2026-12-20T20:32:49Z","2026-12-21T00:31:00Z"],
  ["2026-12-20T20:00:00.001Z","2026-12-20T23:59:00Z"],
  ["2026-12-31T23:48:59Z","2027-01-01T03:47:00Z"],
  ["2028-02-29T23:59:00Z","2028-03-01T03:58:00Z"]
]){
  const start=Date.parse(when);
  const days=[when.slice(0,10),new Date(start+14400000-1).toISOString().slice(0,10)];
  for(const reserveDays of [undefined,[],[days[0]],days.slice().reverse(),[days[0],days[0]],true,[...days,days[1]]])
    assert.throws(()=>issuance({...cfg,start,reserveDays}));
  const args={...cfg,start,reserveDays:days};
  const guard=issuance(args);
  const one=success(guard,start+600000);
  const two=success(guard,one.after);
  assert.equal(one.meta.expires_on,end);
  assert.equal(two.meta.expires_on,end);
  assert.equal(guard.release(two.after),true);
  assert.throws(()=>guard.release(two.after));
  assert.throws(()=>issuance(args).plan(start+7200000));
  const stale=issuance(args), f=fixture(stale,start+600000);
  f.body.expires_on=new Date(Date.parse(end)+60000).toISOString().replace(".000Z","Z");
  assert.throws(()=>authorize(stale,f));
}
issuance({...cfg,start:Date.parse("2026-12-20T20:00:00Z")});
console.log("PASS midnight reserve coverage, paired grants, expiry, deadlines and replay");
const mutations=[""")
replace("inventory.test.mjs",'label.replace("R10","R9")','label.replace("R11","R10")')
replace("inventory.test.mjs","Q810R10-","Q810R11-")
replace("inventory.test.mjs","1797786396000","1797792114000")
replace("inventory.mjs","core?5:4","core?7:6")
replace("inventory.mjs","Number.isSafeInteger(start)&&","Number.isSafeInteger(start)&&start>1797792113000&&")
for f in ["test.capnp","seed.capnp"]:
 replace(f,'(name="previous.mjs"', '(name="r10.mjs",esModule=embed "r10.mjs"),(name="previous.mjs"')
for f in ["fixture7.mjs","isolation.test.mjs"]:
 replace(f,"priorRequests:2","priorRequests:4")
 replace(f,'"16:52:37"]','"16:52:37","18:52:09","18:53:36"]')
 replace(f,'"16:52:35"]','"16:52:35","18:52:11","18:53:34"]')
 replace(f,'["OFF","E","OFF","E","OFF"]:["OFF","OFF","E","OFF"]','["OFF","E","OFF","E","OFF","E","OFF"]:["OFF","OFF","E","OFF","E","OFF"]')
 replace(f,'readFileSync("previous.mjs")','readFileSync(i<5?"previous.mjs":"r10.mjs")')
replace("envelope.test.mjs","16:52:39.000001Z","18:53:38.000001Z")
p=Path("campaign.mjs")
if p.read_text().count('"r7."')!=3:raise RuntimeError()
p.write_text(p.read_text().replace('"r7."','"r11."'))
for f in ["inventory.test.mjs","envelope.test.mjs","roster.test.mjs"]:
 p=Path(f)
 p.write_text(p.read_text().replace("PASS R10","PASS R11"))
PY
workerd="$MODULES/@cloudflare/workerd-darwin-arm64/bin/workerd"
echo "760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  $workerd"|shasum -a 256 -c -
node grants/issuance.test.mjs
node grants/sequence.test.mjs
node driver.test.mjs
for output in candidate repeat; do
 "$MODULES/esbuild/bin/esbuild" campaign.mjs --bundle --format=esm --external:cloudflare:workers --outfile="$output.mjs"
done
cmp candidate.mjs repeat.mjs
digest=$(shasum -a 256 candidate.mjs | cut -d' ' -f1)
echo "R11 core $digest"
test "$digest" = "2203055bbb411c33e69e9f5ffdfce2d342bbfced07b06ff9387a626c6b79c937"
mkdir sqlite
sed "s/MOCK_TIME/$(date +%s)000/g" test.capnp > local.capnp
for config in seed local; do
 "$workerd" test "$config.capnp" > "$config.log" 2>&1 || { tail -25 "$config.log"; exit 1; }
 if grep -Ei 'uncaught|exception|\[ FAIL \]' "$config.log"; then exit 1; fi
 if [[ "$config" == seed ]]; then
  grep -F '[ PASS ] core (' seed.log
 else
  grep -F '[ PASS ] test (' local.log
  grep -Fx 'PASS complete' local.log
  grep -Fx 'PASS only eleven offline GitHub fixture calls across tests; no other provider dispatch' local.log
  test "$(grep -c '^PASS ' local.log)" = 28
 fi
done
node isolation.test.mjs
node history.test.mjs
shasum -a 256 *.mjs *.json offline.sh seed.capnp test.capnp grants/*.mjs > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
