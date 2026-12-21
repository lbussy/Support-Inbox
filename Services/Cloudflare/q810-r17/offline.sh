#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r17-offline.XXXXXXXX)
echo "R17 offline evidence: $out"
bash "$root/../q810-r16/offline.sh" > "$out/inherited.log"
prior=$(sed -n 's/^R16 offline evidence: //p' "$out/inherited.log")
[[ "$prior" =~ ^/private/tmp/Q810-r16-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "5665aeb4d3208dfe31c5d4274f00f49efc23bc2f63c08d02528fcd079cac582b  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
cp "$prior"/*.mjs "$prior"/*.json "$prior/adapter.py" "$prior"/{seed,test}.capnp "$out/"
cp -R "$prior/grants" "$out/"
cp "$prior/telemetry.mjs" "$out/r16-telemetry.mjs"
cp "$prior/candidate.mjs" "$out/r16.mjs"
cp "$root"/*.mjs "$root"/*.sh "$root"/*.py "$out/"
modules="$PWD/../WsprryPi/support/dropbox-issuer/node_modules"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" MODULES="$modules" sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 derive.py
for output in candidate repeat; do
 "$MODULES/esbuild/bin/esbuild" campaign.mjs --bundle --format=esm --external:cloudflare:workers --outfile="$output.mjs"
done
cmp candidate.mjs repeat.mjs
digest=$(shasum -a 256 candidate.mjs | cut -d' ' -f1)
echo "R17 core $digest"
python3 derive.py "$digest"
for t in clock grants/issuance grants/sequence token-inventory dashboard browser-window evidence driver gate transport;do node "$t.test.mjs";done
node grant-handoff.test.mjs --paired
workerd="$MODULES/@cloudflare/workerd-darwin-arm64/bin/workerd"
echo "760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  $workerd"|shasum -a 256 -c -
mkdir sqlite
sed "s/MOCK_TIME/$(date +%s)000/g" test.capnp > local.capnp
for config in seed local; do
 "$workerd" test "$config.capnp" > "$config.log" 2>&1 || { tail -22 "$config.log"; exit 1; }
 if grep -Ei 'uncaught|exception|\[ FAIL \]' "$config.log"; then exit 1; fi
done
grep -F '[ PASS ] core (' seed.log
grep -F '[ PASS ] test (' local.log
grep -Fx 'PASS complete' local.log
grep -Fx 'PASS fifteen' local.log
grep -Fx 'PASS only eleven offline GitHub fixture calls across tests; no other provider dispatch' local.log
test "$(grep -c '^PASS ' local.log)" = 44
shasum -a 256 *.mjs *.json *.sh *.py grants/*.mjs seed.capnp test.capnp > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
