#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r10-offline.XXXXXXXX)
echo "R10 offline evidence: $out"
bash "$root/../q810-r9/offline.sh" > "$out/history.log"
prior=$(sed -n 's/^R9 offline evidence: //p' "$out/history.log")
[[ "$prior" =~ ^/private/tmp/Q810-r9-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "7e81bcf162653c04b1e40b3aa5895bd0078f0bdc43f9ef95c7c7126d96fb1a87  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
mkdir "$out/grants"
cp "$prior"/*.mjs "$prior"/*.json "$out/"
cp "$prior"/grants/*.mjs "$out/grants/"
cp "$root"/{offline.sh,roster.test.mjs} "$out/"
cd "$out"
env -i PATH="$PATH" HOME="$PWD" TMPDIR="$PWD" sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'CHECK'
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
for f in ["issuance","reservation"]:
 replace("grants/"+f+".mjs","Q810R9-","Q810R10-")

# The dashboard and API can observe different unrelated resources.
iso="isolation.mjs"
replace(iso,"export function requireSafe",'''export const required = Object.freeze([...pair, production]);
export function validNames(names) {
  return Array.isArray(names) && names.length <= 10 &&
    Array.from(names).every(n => typeof n === "string" && /^[a-zA-Z0-9_-]+$/.test(n) &&
      (!required.includes(n.toLowerCase()) || required.includes(n))) &&
    new Set(names.map(n=>n.toLowerCase())).size === names.length;
}
export function requireSafe''')
replace(iso,"rows.length === 3","rows.length >= required.length && rows.length <= 10")
replace(iso,"page.total_count === 3 && page.count === 3","page.total_count === rows.length && page.count === rows.length")
replace(iso,"rows.every(row => object(row)",'validNames(rows.map(r=>r?.name)) && rows.every(row => object(row)')
replace(iso,"new Set(rows.map(row => row.id)).size === 3","new Set(rows.map(row => row.id)).size === rows.length")
replace(iso,"of [...pair, production]","of required")
replace(iso,"if (target !== production)","if (pair.includes(target))")

env="envelope.mjs"
replace(env,"core, ingress, production, requireSafe","required, pair, validNames, requireSafe")
replace(env,'check(p.count === 3, "count");','''const rows = response.result;
  check(Array.isArray(rows) && rows.length >= required.length && rows.length <= 10, "rows");
  check(p.count === rows.length, "count");''')
replace(env,"p.total_count === 3","p.total_count === rows.length")
replace(env,"p.per_page >= 3","p.per_page >= rows.length")
replace(env,'''  const rows = response.result;
  check(Array.isArray(rows) && rows.length === 3, "rows");
  check([core,ingress,production].every''','''  check(validNames(rows.map(r=>r?.name)) && required.every''')
replace(env,"row.name !== production","pair.includes(row.name)")

view="inventory.mjs"
replace(view,"import {inventory}","import {inventory,validNames,required}")
replace(view,"const expected=[core,ingress,production];","const expected=required;")
replace(view,"check(total===null||total===3,\"inventory.total\");",'''check(validNames(rows) && rows.includes(core) && rows.includes(production),"inventory.rows");
 const missing = !rows.includes(ingress);
 const size = rows.length + Number(missing);
 check(size<=10 && (total===null || total===size),"inventory.total");''')
replace(view,"if(exact(rows,[core,production]))","if(missing)")
replace(view,"exact(rows,expected)&&search===null","search===null")
replace(view,"(exact(search.rows,[ingress])||exact(search.rows,[ingress,core]))",'''validNames(search.rows) &&
    search.rows.includes(ingress) && search.rows.every(n=>n===ingress ||
      (rows.includes(n) && n.startsWith(ingress)))''')
replace(view,"only two exist","the ingress is absent")

for f in ["isolation.test.mjs","fixture7.mjs"]:
 replace(f,"{id:prod,name:production}]",'{id:prod,name:production},{id:"e".repeat(32),name:"documentation-nexus"}]')
 replace(f,"count:3,page:1,total_count:3","count:4,page:1,total_count:4")
 replace(f,"...page,total_count:4","...page,total_count:3")
 replace(f,"[rows[0],rows[0],rows[2]]","[rows[0],rows[0],rows[2],rows[3]]")
t="inventory.test.mjs"
replace(t,"Q810R9-","Q810R10-")
replace(t,'label.replace("R9","R8")','label.replace("R10","R9")')
replace(t,"rows:[core,production]",'rows:[core,production,"documentation-nexus"]')
replace(t,"v=>v.total=4","v=>v.total=3")
replace(t,"v=>v.total=3,v=>v.search.rows.reverse()","v=>v.total=4,v=>v.search.rows.reverse()")
replace(t,"view.total=3","view.total=4")
replace(t,"e.result_info.total_count=4","e.result_info.total_count=3")
replace(t,'v=>v.rows.push("unknown")','v=>v.rows.push(core)')
replace(t,"PASS R9","PASS R10")
t="envelope.test.mjs"
replace(t,'count:[2,4,"3"],total_count:[2,4,null]','count:[3,5,"4"],total_count:[3,5,null]')
replace(t,"per_page:[null,2,11","per_page:[null,3,11")
replace(t,"PASS R9 empty","PASS R10 empty")
replace(t,"PASS R9 staging","PASS R10 staging")
PY
node grants/issuance.test.mjs
node grants/sequence.test.mjs
node isolation.test.mjs
node roster.test.mjs
shasum -a 256 *.mjs *.json offline.sh grants/*.mjs > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
