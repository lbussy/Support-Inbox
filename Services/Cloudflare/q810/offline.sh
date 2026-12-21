#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-build.XXXXXXXX)
echo "Offline evidence: $out"
for file in build.mjs campaign.mjs config.json driver.mjs driver.test.mjs exercise.mjs metrics.mjs mock.mjs offline.capnp offline.sh operator.mjs plan.mjs test.mjs; do
 cp "$root/$file" "$out/"
done
set -- "$out"
modules="$PWD/../WsprryPi/support/dropbox-issuer/node_modules"
git rev-parse 83af7ca4069f7bbf27d4b7134fc9f1803e9a7539f2ed6534dbd4e7683a0f57dd:Services/Cloudflare/src | grep -x af0ed6dfa3045ed9d63c99516c1e2d83851112993862bd0b822fef18b9eb28a7
for file in invitations direct; do
 git --no-lazy-fetch show 83af7ca4069f7bbf27d4b7134fc9f1803e9a7539f2ed6534dbd4e7683a0f57dd:Services/Cloudflare/src/$file.mjs > "$1/$file.mjs"
done
cd "$1"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" MODULES="$modules" CI=true WRANGLER_SEND_METRICS=false sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 -I - <<'PY'
import socket,errno
with socket.socket() as s:
 assert s.connect_ex(("127.0.0.1",1)) in (errno.EPERM,errno.EACCES)
PY
workerd="$MODULES/@cloudflare/workerd-darwin-arm64/bin/workerd"
echo "760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  $workerd" | shasum -a 256 -c -
node driver.test.mjs
node build.mjs
node --input-type=module <<'JS'
import {readFileSync} from "node:fs";
import assert from "node:assert/strict";
const config=JSON.parse(readFileSync("config.json"));
assert.deepEqual(config,{name:"si-q810-r1",main:"candidate.mjs",compatibility_date:"2026-11-01",
 workers_dev:false,preview_urls:false,routes:[],send_metrics:false,observability:{enabled:false},
 vars:{PHASE:"OFF"},durable_objects:{bindings:[{name:"SCREEN",class_name:"Screen"}]},
 migrations:[{tag:"q810-v1",new_sqlite_classes:["Screen"]}]});
JS
for out in candidate.mjs repeat.mjs; do
 "$MODULES/esbuild/bin/esbuild" campaign.mjs --bundle --format=esm --external:cloudflare:workers --outfile="$out"
done
cmp candidate.mjs repeat.mjs
shasum -a 256 *.mjs config.json offline.sh offline.capnp > SHA256SUMS
grep ' candidate.mjs$' SHA256SUMS
mkdir -p sqlite
"$workerd" test offline.capnp >workerd.log 2>&1 || { cat workerd.log; exit 1; }
cat workerd.log
if grep -Ei 'uncaught|exception|\[ FAIL \]' workerd.log; then exit 1; fi
CHECK
