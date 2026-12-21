#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r19-offline.XXXXXXXX)
echo "R19 offline evidence: $out"
prior=${1:-}
if [[ -z "$prior" ]]; then
  bash "$root/../q810-r18/offline.sh" > "$out/inherited.log"
  prior=$(sed -n 's/^R18 offline evidence: //p' "$out/inherited.log")
fi
[[ "$prior" =~ ^/private/tmp/Q810-r18-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"
 echo "f95c1095bf412ce27810800a00e439eaa61d1dc15d966d580ca3f5e3f7d4efdd  SHA256SUMS"|shasum -a 256 -c -
 shasum -a 256 -c SHA256SUMS >/dev/null
 mkdir "$out/grants"
 for f in $(awk '{print $2}' SHA256SUMS); do
  case "$f" in
   *telemetry*|clock*|legacy*|operator12*|notices*|metrics*|evidence*|grants/issuance.test*|roster*|inventory.test*|history*|isolation.test*|envelope.test*) continue;;
  esac
  cp "$f" "$out/$f"
 done)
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
echo "R19 core $digest"
python3 derive.py "$digest"
for t in grants/sequence token-inventory dashboard browser-window driver gate transport;do node "$t.test.mjs";done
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
grep -Fx 'PASS stopped' local.log
grep -Fx 'PASS only twelve offline GitHub fixture calls across tests; no other provider dispatch' local.log
test "$(grep -c '^PASS ' local.log)" = 26
shasum -a 256 *.mjs *.json *.sh *.py grants/*.mjs seed.capnp test.capnp > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
