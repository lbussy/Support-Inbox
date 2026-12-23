#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r8-offline.XXXXXXXX)
echo "R8 offline evidence: $out"
bash "$root/../q810-r7/offline.sh" > "$out/history.log"
prior=$(sed -n 's/^R7 offline evidence: //p' "$out/history.log")
[[ "$prior" =~ ^/private/tmp/Q810-r7-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "8e3872b88ea3b7c7a9be29be16d95e2ab34abdb950ced3211ad550b77650119d  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
mkdir "$out/grants"
cp "$prior"/*.mjs "$prior"/*.json "$out/"
cp "$prior"/grants/*.mjs "$out/grants/"
cp "$root"/{inventory.mjs,inventory.test.mjs,offline.sh} "$out/"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 -I - <<'PY'
import errno,socket
from pathlib import Path
with socket.socket() as sock:
 if sock.connect_ex(("127.0.0.1",1)) not in (errno.EPERM,errno.EACCES):raise RuntimeError()
for f in ["issuance","reservation"]:
 p=Path("grants/"+f+".mjs")
 s=p.read_text()
 if s.count("Q810R7-")!=1:raise RuntimeError()
 p.write_text(s.replace("Q810R7-","Q810R8-"))
# Extend only the fixed management comparison codes in the private supervisor.
p=Path("supervisor.mjs")
s=p.read_text()
needle=r"recovery\.evidence|"
if s.count(needle)!=1:raise RuntimeError()
p.write_text(s.replace(needle,needle+r"inventory\.(envelope|identity|names|creation|incomplete|list|payload|freeze)|"))
PY
node grants/issuance.test.mjs
node grants/sequence.test.mjs
sed -e "s/^function fixture()/export function fixture()/" -e "/^for(const damage of /,\$d" isolation.test.mjs > fixture7.mjs
node inventory.test.mjs
shasum -a 256 *.mjs *.json offline.sh grants/*.mjs > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
