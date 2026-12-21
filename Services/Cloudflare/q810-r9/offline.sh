#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
out=$(mktemp -d /private/tmp/Q810-r9-offline.XXXXXXXX)
echo "R9 offline evidence: $out"
bash "$root/../q810-r8/offline.sh" > "$out/history.log"
prior=$(sed -n 's/^R8 offline evidence: //p' "$out/history.log")
[[ "$prior" =~ ^/private/tmp/Q810-r8-offline\.[a-zA-Z0-9]+$ ]]
(cd "$prior"; echo "f5770d3ea5eb856c7c48e8c6d60f4f73ecd7c67de0cb653cb456bf0ff22c68d5  SHA256SUMS"|shasum -a 256 -c -; shasum -a 256 -c SHA256SUMS >/dev/null)
mkdir "$out/grants"
cp "$prior"/*.mjs "$prior"/*.json "$out/"
cp "$prior"/grants/*.mjs "$out/grants/"
cp "$root"/{offline.sh,preflight.mjs,envelope.mjs,envelope.test.mjs} "$out/"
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
 replace("grants/"+f+".mjs","Q810R8-","Q810R9-")
p=Path("inventory.mjs")
s=p.read_text()
a=s.index("  const p=response?.result_info;")
b=s.index("  return response;",a)+len("  return response;")
p.write_text('import {decodeInventory} from "./envelope.mjs";\nimport {inventory} from "./isolation.mjs";\n'+s[:a]+'''  const data=decodeInventory(response?.status,response?.bytes);
  const ids=inventory(data.result,data.result_info,{
    from:Date.parse("2026-12-20T16:17:12Z"),to:Date.parse("2026-12-20T16:17:34Z")
  });
  check(await io.bindInventory(ids)===true,"inventory.bind");
  return data;'''+s[b:])
codes=r"headers|stream|bind|http|size|json|duplicate|shape|success|errors|messages|info|page|count|total_count|total_pages|per_page|rows|(root|meta)\.(unknown|truncated|cursor|next_cursor|next|next_page|cursors|before|after)"
replace("supervisor.mjs",r"inventory\.(envelope|",r"inventory\.("+codes+"|")
replace("inventory.test.mjs",'label.replace("R8","R7")','label.replace("R9","R8")')
replace("inventory.test.mjs","Q810R8-","Q810R9-")
replace("inventory.test.mjs",r"(envelope|identity)",r"("+codes+"|names|identity)")
replace("inventory.test.mjs","list(path){stats.lists++;return {success:true,errors:[],...f.io.list(path)}}",'''bindInventory(){return true},
  list(path){stats.lists++;return {status:200,bytes:Buffer.from(JSON.stringify({success:true,errors:[],...f.io.list(path)}))}}''')
replace("inventory.test.mjs","const e=structuredClone(original(p));damage(e);return e","const e=JSON.parse(original(p).bytes);damage(e);return {status:200,bytes:Buffer.from(JSON.stringify(e))}")
replace("inventory.test.mjs","function setup()","export function setup()")
replace("inventory.test.mjs","PASS R8","PASS R9")
# Keep all hardening local to the verified R9 output.
replace("inventory.mjs",'const numbers=["OPEN"', '''check(issues && exact(Object.keys(issues),["OPEN","CLOSED","PR"]),"inventory.fixtures");
 const numbers=["OPEN"''')
replace("lifecycle.mjs",'typeof m[0].content_base64 === "string" &&','''typeof m[0].content_base64 === "string" &&
    Buffer.from(m[0].content_base64,"base64").toString("base64") === m[0].content_base64 &&''')
replace("lifecycle.mjs","function moduleCheck(","export function moduleCheck(")
replace("lifecycle.mjs","const t = Date.parse(d.created_on);","")
replace("lifecycle.mjs","check(t >= lo && t <= hi,", "check(validTime(d.created_on,hi) && Date.parse(d.created_on) >= lo && Date.parse(d.created_on) <= hi,")
replace("lifecycle.mjs",'import {createHash}', 'import {validTime} from "./envelope.mjs";\nimport {createHash}')
replace("inventory.mjs",'import {inventory}', 'import {checkSpec} from "./preflight.mjs";\nimport {inventory}')
replace("inventory.mjs","  specs.set(name,spec);","  checkSpec(name,spec,phase); specs.set(name,spec);")
replace("inventory.mjs"," let listed=false", " const shutdown=new Map();\n let listed=false")
replace("inventory.mjs","   ({host,issues}=structuredClone(view));","")
replace("inventory.mjs","   Object.assign(baseline,pins);",'''   Object.assign(baseline,pins);
   ({host,issues}=structuredClone(view));
   for(const name of [core,ingress]){
    const spec=structuredClone(io.payload(name,"OFF",false));
    checkSpec(name,spec,"OFF");
    shutdown.set(name,spec);
   }''')
replace("inventory.mjs",'return io.payload(name,p,false);','return structuredClone(shutdown.get(name));')
replace("supervisor.mjs",'const code = step!=="driver" && typeof error?.message === "string" &&','''let message;
    try { message = Object.getOwnPropertyDescriptor(error,"message")?.value; } catch {}
    const code = step!=="driver" && typeof message === "string" &&''')
replace("supervisor.mjs","test(error.message)","test(message)")
replace("supervisor.mjs","? error.message :", "? message :")
replace("fixture7.mjs","modules:[{name:file,content_base64:",'modules:[{name:file,content_type:"application/javascript+module",content_base64:')
replace("fixture7.mjs",'}:service);','}:{...service});')
PY
node grants/issuance.test.mjs
node grants/sequence.test.mjs
node isolation.test.mjs
node envelope.test.mjs
shasum -a 256 *.mjs *.json offline.sh grants/*.mjs > SHA256SUMS
shasum -a 256 SHA256SUMS
CHECK
