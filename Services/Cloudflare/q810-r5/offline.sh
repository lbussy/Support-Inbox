#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r5-offline.XXXXXXXX)
echo "Private offline evidence $out"
cp "$root"/{issuance,sequence,reservation,issuance.test,sequence.test}.mjs "$root/offline.sh" "$out/"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
python3 -I - <<'PY'
import socket,errno
with socket.socket() as s:
 if s.connect_ex(("127.0.0.1",1)) not in (errno.EPERM,errno.EACCES):
  raise RuntimeError("network denial missing")
PY
node issuance.test.mjs
node sequence.test.mjs
node --input-type=module <<'JS'
import {reserveOnce} from "./reservation.mjs";
import {statSync} from "node:fs";
import assert from "node:assert/strict";
const dir=process.cwd(), name="Q810R5-1000000000000-S";
assert.equal(reserveOnce(dir,"../bad"),false);
assert.equal(reserveOnce(dir,name),true);
assert.equal(statSync(name+".charged").mode & 0o777,0o600);
assert.throws(()=>reserveOnce(dir,name),{code:"EEXIST"});
console.log("PASS exclusive private pre-submit charge");
JS
node --input-type=module <<'JS'
import {reserveOnce} from "./reservation.mjs";
import assert from "node:assert/strict";
assert.throws(()=>reserveOnce(process.cwd(),"Q810R5-1000000000000-S"),{code:"EEXIST"});
console.log("PASS charge survives process replacement");
JS
shasum -a 256 *.mjs offline.sh > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
