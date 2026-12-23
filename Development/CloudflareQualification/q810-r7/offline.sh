#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r7-offline.XXXXXXXX)
echo "R7 offline evidence: $out"
modules="$PWD/../WsprryPi/support/dropbox-issuer/node_modules"
bash "$root/../q810-r6/offline.sh" > "$out/history.log"
prior=$(sed -n 's/^Private offline evidence //p' "$out/history.log")
[[ "$prior" =~ ^/private/tmp/Q810-r6-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "623aa70e5e217c18bf3b2d672f2f925a1d48a321e3ee85a4fe9e4d8ace02fe85  SHA256SUMS"|shasum -a 256 -c -;shasum -a 256 -c SHA256SUMS >/dev/null)
build=$(sed -n 's/^Offline evidence: //p' "$prior/worker.log")
[[ "$build" =~ ^/private/tmp/Q810-build\.[a-zA-Z0-9]+$ ]]
(cd "$build"; shasum -a 256 -c SHA256SUMS >/dev/null)
cp "$build"/{fixture,invitations,plan,exercise,metrics,front,mock}.mjs "$build"/{offline.capnp,config.json,front.json} "$out/"
cp "$build/telemetry.mjs" "$out/legacy.mjs"
cp "$prior/candidate.mjs" "$out/previous.mjs"
cp "$prior/isolation.mjs" "$out/"
mkdir "$out/grants"
cp "$prior"/grants/*.mjs "$out/grants/"
cp "$root"/*.mjs "$root/offline.sh" "$out/"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" MODULES="$modules" CI=true WRANGLER_SEND_METRICS=false sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 -I - <<'PY'
from pathlib import Path
import errno,socket
with socket.socket() as sock:
 if sock.connect_ex(("127.0.0.1",1)) not in (errno.EPERM,errno.EACCES): raise RuntimeError()
for f in ["issuance","reservation"]:
 p=Path("grants/"+f+".mjs")
 s=p.read_text()
 if s.count("Q810R6-")!=1: raise RuntimeError()
 p.write_text(s.replace("Q810R6-","Q810R7-"))
s=Path("offline.capnp").read_text()
extra=','.join('(name="'+m+'.mjs",esModule=embed "'+m+'.mjs")' for m in ["seed","previous"])
Path("test.capnp").write_text(s.replace('(name="plan.mjs"', extra+',(name="plan.mjs"'))
Path("seed.capnp").write_text('''using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="core",worker=(compatibilityDate="2026-11-01",
 modules=[(name="seed-service.mjs",esModule=embed "seed-service.mjs"),'''+extra+'''],
 durableObjectNamespaces=[(className="Screen",uniqueKey="local-screen",enableSql=true)],durableObjectStorage=(localDisk="files"),
 bindings=[(name="SCREEN",durableObjectNamespace="Screen")])),
(name="files",disk=(path="sqlite",writable=true))]);''')
PY
workerd="$MODULES/@cloudflare/workerd-darwin-arm64/bin/workerd"
echo "760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  $workerd"|shasum -a 256 -c -
node grants/issuance.test.mjs
node grants/sequence.test.mjs
node --input-type=module <<'JS'
import {reserveOnce} from "./grants/reservation.mjs";
import assert from "node:assert/strict";
const n="Q810R7-1000000000000-S";
assert.equal(reserveOnce(process.cwd(),n.replace("R7","R6")),false);
assert.equal(reserveOnce(process.cwd(),n),true);
assert.throws(()=>reserveOnce(process.cwd(),n),{code:"EEXIST"});
JS
node driver.test.mjs
for output in candidate repeat; do
 "$MODULES/esbuild/bin/esbuild" campaign.mjs --bundle --format=esm --external:cloudflare:workers --outfile="$output.mjs"
done
cmp candidate.mjs repeat.mjs
shasum -a 256 candidate.mjs
mkdir sqlite
sed "s/MOCK_TIME/$(date +%s)000/g" test.capnp > local.capnp
for config in seed local; do
 "$workerd" test "$config.capnp" > "$config.log" 2>&1 || { tail -25 "$config.log"; exit 1; }
 if grep -Ei 'uncaught|exception|\[ FAIL \]' "$config.log"; then exit 1; fi
 grep PASS "$config.log" || true
done
node isolation.test.mjs
shasum -a 256 *.mjs *.json offline.sh offline.capnp seed.capnp test.capnp grants/*.mjs > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
