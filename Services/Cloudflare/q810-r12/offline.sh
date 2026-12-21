#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r12-offline.XXXXXXXX)
echo "R12 offline evidence: $out"
bash "$root/../q810-r11/offline.sh" > "$out/inherited.log"
prior=$(sed -n 's/^R11 offline evidence: //p' "$out/inherited.log")
[[ "$prior" =~ ^/private/tmp/Q810-r11-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "063db8fcc02f91a53e01f62e1ea76b7ae537b56cd8b595050f56b5ab80d0749a  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
cp "$prior"/*.mjs "$prior"/*.json "$root"/*.mjs "$root"/*.sh "$root"/*.py "$out/"
cp -R "$prior/grants" "$out/"
cp "$root"/../q810-r11/dashboard/token-inventory.test.mjs "$root"/../q810-r11/preflight/clock*.mjs "$out/"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
echo "849367b7acd8c4ee34dc15d510c714e10536f52fd59e083db83ff6d7502d0d42  clock.mjs"|shasum -a 256 -c -
python3 derive.py
node clock.test.mjs
node grants/issuance.test.mjs
node grants/sequence.test.mjs
node token-inventory.test.mjs
node dashboard.test.mjs
node grant-handoff.test.mjs --paired
node gate.test.mjs
node driver.test.mjs
shasum -a 256 *.mjs *.json *.sh *.py grants/*.mjs > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
