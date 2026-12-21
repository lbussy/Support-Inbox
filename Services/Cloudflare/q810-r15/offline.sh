#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r15-offline.XXXXXXXX)
echo "R15 offline evidence: $out"
bash "$root/../q810-r14/offline.sh" > "$out/inherited.log"
prior=$(sed -n 's/^R14 offline evidence: //p' "$out/inherited.log")
[[ "$prior" =~ ^/private/tmp/Q810-r14-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "1a35fd1c31fa9de8bb5a71992cc31dc93cc9366e7ecb5797d696e3cfe21beeca  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
cp "$prior"/*.mjs "$prior"/*.json "$prior/adapter.py" "$prior"/{seed,test}.capnp "$out/"
cp -R "$prior/grants" "$out/"
cp "$prior/telemetry.mjs" "$out/r14-telemetry.mjs"
cp "$prior/candidate.mjs" "$out/r14.mjs"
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
echo "R15 core $digest"
python3 derive.py "$digest"
for t in clock grants/issuance grants/sequence token-inventory dashboard browser-window driver gate transport;do node "$t.test.mjs";done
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
grep -Fx 'PASS eight' local.log
grep -Fx 'PASS only eleven offline GitHub fixture calls across tests; no other provider dispatch' local.log
test "$(grep -c '^PASS ' local.log)" = 40
shasum -a 256 *.mjs *.json *.sh *.py grants/*.mjs seed.capnp test.capnp > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
