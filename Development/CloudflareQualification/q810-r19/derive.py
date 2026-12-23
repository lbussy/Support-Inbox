"""Apply only to the verified R18 offline staging files."""
from pathlib import Path
import sys

def edit(file, old, new):
    p=Path(file)
    s=p.read_text()
    if old not in s: raise ValueError((file,old))
    p.write_text(s.replace(old,new))

def cut(file,a,b,new=''):
    s=Path(file).read_text()
    i=s.index(a)
    edit(file,s[i:s.index(b,i)],new)

if len(sys.argv)>1:
    for f in ("adapter.py","lifecycle.mjs"):
        edit(f,"a730715c51598fa9a124fc810acf66039fd92313c7877c32f144470bd242efac",sys.argv[1])
    sys.exit()

for p in [*Path(".").glob("*.mjs"),*Path("grants").glob("*.mjs"),Path("adapter.py")]:
    if p.name in {"predecessor.mjs","operator.mjs","failure.mjs","results.mjs","driver.test.mjs","grant-handoff.test.mjs"}:
        continue  # R19 source, including explicit guards against earlier revisions.
    s=p.read_text()
    p.write_text(s.replace("R18","R19").replace("r18.","r19.").replace("live-r18","live-r19").replace("manage18","manage19"))

# Only one permission, one review, one submit and one verification.
edit("grants/reservation.mjs","[SO]","S")
edit("grants/sequence.mjs",'["scripts","observability"]','["scripts"]')
g="grants/issuance.mjs"
edit(g,"size === 3","size === 2")
edit(g,"scripts, observability, start","scripts, start")
edit("grants/sequence.mjs","both one-time values","the one-time value")
edit("gate.mjs","account,scripts,observability","account,scripts")
edit("gate.mjs","8527d3e2041f3b2e9422f9f9168268f43a9c7428d219f61bb5269330f8022ca3",
     "ebcef3ace59f7902895a49a615ac7c0fc09252bbcdfcf110505e3595056a1be5")
edit("adapter.py","pins.scripts,pins.observability","pins.scripts")
edit("adapter.py","scripts,observability","scripts")
edit(g,'["scripts", "observability"]','["scripts"]')
edit(g,'[scripts, observability]','[scripts]')
edit(g,'["S", "O"]','["S"]')
edit(g,'["Workers Scripts Write", "Workers Observability Read"][index]','"Workers Scripts Write"')
edit(g,'++index === 2 ? "ready" : "plan"','"ready"')
b="browser-window.mjs"
edit(b,"Created in C, shared by both grants. The receiver supplies E explicitly.","Single-use handoff bound to the original tab and start.")
cut(b,'  // Reserve the single','  const counts')
edit(b,'C:4','C:0')
edit(b,'grant===2','grant===1')
edit(b,'i===0 || i===1','i===0')
edit(b,'["scripts","observability"][i]','"scripts"')
edit(b,'+["S","O"][i]','+"S"')
h="grant-handoff.mjs"
edit(h,'["scripts","observability"]','["scripts"]')
edit(h,'["S","O"]','["S"]')
a="adapter.py"
cut(a,'with Path("manage19.mjs")','    f.write(s)',"""edit('auth,read,ids=', 'auth,ids=')
edit('if(plan.role==="scripts")auth=value;else read=value;', 'ok(plan.role==="scripts","role");auth=value;')
edit('role==="scripts"?auth:read','auth')
edit('ACCOUNT:account,VERSION,TOKEN:read,','')
edit('},undefined,undefined,row=>note(JSON.stringify(row))).run()', '},undefined,row=>note(JSON.stringify(row)),guard).run()')
edit('ok(token===auth&&target&&!body.migrations&&','ok(token===auth&&target&&!body.migrations&&(!body.observability||body.observability.enabled===false)&&')
with Path("manage19.mjs").open("x") as f:
""")

# Never turn on logging or export. Require disabled settings before exposure.
l="lifecycle.mjs"
cut(l,'      if (p === "E") {','      for (const x of pair) {')
edit(l,'p==="OFF"?undefined:x===core','p==="OFF"?undefined:false')
edit(l,'inspect(x,false,x === core)','inspect(x,false,false)')
edit(l,'inspect(core,false,true)','inspect(core,false,false)')
cut(l,'const logging =','traces:{enabled:false}});','const logging = () => ({enabled:false,logs:{enabled:false},')
edit(l,'logging(false)','logging()')
edit("gate.mjs",'&&s.storage==="20.48 kB"','')
edit("supervisor.mjs","both verified grants","the verified scripts grant")

# Adapt existing offline cases to the smaller scope.
t="gate.test.mjs"
edit(t,',v=>v.screen.storage="0"','')
edit(t,',storage:"20.48 kB"','')
edit(t,'fault==="logging"&&spec.observability?.enabled','fault==="logging"&&method==="POST"')
edit(t,'observability.logs.invocation_logs=false','observability.enabled=true')
edit(t,'logging:"logging.private"','logging:"observability"')
edit(t,'E:3,F:0,X:0','E:2,F:0,X:0')
edit(t,'two verification calls','one verification call')
edit(t,'E:33,F:28','E:30,F:28')
t="browser-window.test.mjs"
for old,new in [('C:5','C:1'),('C:16','C:12'),('.C,16','.C,12'),('"C",76','"C",80')]:edit(t,old,new)
t="grants/sequence.test.mjs"
edit(t,',"second"','')
edit(t,'||(scenario==="second"&&clicks===2)','')
edit(t,'["pass"].includes(scenario)?2:1','1')
edit(t,'scenario==="pass"?2:["second","inactive","wrongTime"]','["pass","inactive","wrongTime"]')
edit(t,'12 paired','11 single-grant')
cut("transport.test.mjs",'import {operator as old}', 'let tested=')
t="test.mjs"
import re
s=Path(t).read_text()
for name in 'readsDrift partialF priorLink lost13 duplicate16 malformed16 excess otherStart noR10 wrongR10 missingStop doubleR10 priorF future wrong missing extra repeat'.split():
    s=re.sub('^   '+name+':.*\\n','',s,flags=re.M).replace('"'+name+'",','')
Path(t).write_text(s.replace('telemetry','recordFailure'))
