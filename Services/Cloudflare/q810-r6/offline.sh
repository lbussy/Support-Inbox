#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r6-offline.XXXXXXXX)
echo "Private offline evidence $out"
cp "$root"/{isolation,lifecycle,supervisor,isolation.test}.mjs "$root/offline.sh" "$out/"
bash "$root/../q810-r2/offline.sh" > "$out/worker.log"
build=$(sed -n 's/^Offline evidence: //p' "$out/worker.log")
[[ "$build" =~ ^/private/tmp/Q810-build\.[a-zA-Z0-9]+$ ]]
(cd "$build"; echo "de7e89fd4fc8f4c8d7c1066cc396fe5dd072aa9bc0614a789a2f538f435c8182  SHA256SUMS" | shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
cp "$build"/{candidate,front}.mjs "$out/"
mkdir "$out/grants"
cp "$root/../q810-r5"/{issuance,sequence,reservation,issuance.test,sequence.test}.mjs "$out/grants/"
cp "$root/../q810-r5/offline.sh" "$out/grants/"
cd "$out"
env -i HOME="$PWD" PATH="$PATH" TMPDIR="$PWD" sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 -I - <<'PY'
import errno,socket
with socket.socket() as s:
 if s.connect_ex(("127.0.0.1",1)) not in (errno.EPERM,errno.EACCES):
  raise RuntimeError("network denial missing")
PY
node isolation.test.mjs
(cd grants; shasum -a 256 *.mjs offline.sh > SHA256SUMS; echo "1682be05c4638b3e3a5b7e6e50af6ffc3344949e5616dc49a6f6e3d5fe97ae9c  SHA256SUMS" | shasum -a 256 -c -; mv SHA256SUMS ../original-grants.sha256)
python3 -I - <<'PY'
from pathlib import Path
for name in ["issuance.mjs","reservation.mjs","offline.sh"]:
 p=Path("grants")/name
 s=p.read_text()
 if s.count("Q810R5-") != (2 if name=="offline.sh" else 1):
  raise RuntimeError("unexpected grant label count")
 p.write_text(s.replace("Q810R5-","Q810R6-"))
PY
node grants/issuance.test.mjs
node grants/sequence.test.mjs
node --input-type=module <<'JS'
import {reserveOnce} from "./grants/reservation.mjs";
import assert from "node:assert/strict";
const name="Q810R6-1000000000000-S";
assert.equal(reserveOnce(process.cwd(),name.replace("R6","R5")),false);
assert.equal(reserveOnce(process.cwd(),name),true);
assert.throws(()=>reserveOnce(process.cwd(),name),{code:"EEXIST"});
console.log("PASS revision-specific, exclusive charge");
JS
shasum -a 256 front.mjs candidate.mjs isolation.mjs lifecycle.mjs supervisor.mjs isolation.test.mjs offline.sh grants/*.mjs grants/offline.sh > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
