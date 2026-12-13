"""Validate the complete local population and render a redacted comparison."""
import json
import math
import hashlib
import sys
from pathlib import Path

root = Path(sys.argv[1])
manifest = json.loads((root/"runs/fixtures/manifest.json").read_text())
rows = [json.loads(line) for line in (root/"results.jsonl").read_text().splitlines()]
variants = "A1 A2 B1 B2 B3 B4 B5".split()
sizes = [65536,1048576,5242880,10485760,26214400]
expected = [(variants[(i+r)%7],s,r) for r in range(5) for s in sizes for i in range(7)]
if [(a["variant"],a["size"],a["round"]) for a in rows] != expected:
    raise ValueError("Incomplete or misordered population")
for size in sizes:
    for key, name in [("sha256","bundle"),("receipt_sha256","receipt")]:
        if hashlib.sha256((root/"runs/fixtures"/str(size)/name).read_bytes()).hexdigest()!=manifest[str(size)][key]:
            raise ValueError("Fixture drift")
for a in rows:
    v = a["variant"]
    ops = ["v1/issues/123/uploads"] if v=="A1" else ["authorize","links" if v=="A2" else "upload","finish"]
    if (a["dropbox"]!={"A1":5,"A2":8,"B1":6,"B2":6,"B3":6,"B4":7,"B5":7}[v] or
        a["github"]!=int(v!="A1") or a["outcome"]!="verified" or a["objects"]!=2 or a["sessions"] or
        a["sha256"]!=manifest[str(a["size"])]["sha256"] or
        a["bytes"]!=a["size"]+a["receipt"] or
        [i["action"] for i in a["invocations"]]!=ops or any(i["status"]!=200 for i in a["invocations"])):
        raise ValueError("Unverified sample, retain raw run")
def q(data,p=.5):
    return sorted(data)[math.ceil(len(data)*p)-1]

print("# Local comparison\n")
print("Run",root.name,"with five fresh-runtime attempts per cell. Times are milliseconds. RSS is aggregate child workerd KiB before and after each request sequence. Node CPU includes mock work. Values are nearest-rank medians unless indicated.\n")
print("|Variant|Ciphertext bytes|Verified / attempts|Wall p50|Wall p95|Node CPU|RSS before / after|Worker calls|Dropbox calls|GitHub calls|Stored bytes|Invocation wall times in order|")
print("|---|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|---|")
for v in variants:
    for s in sizes:
        group = [a for a in rows if a["variant"]==v and a["size"]==s]
        first = group[0]
        wall = [a["ms"] for a in group]
        rss = [str(q([a[k] for a in group])) if all(a[k] for a in group) else "unavailable" for k in ["rssBefore","rssAfter"]]
        ops = [i["action"]+" "+str(round(q([a["invocations"][j]["ms"] for a in group]),2)) for j,i in enumerate(first["invocations"])]
        print("|"+"|".join(map(str,[v,s,"5 / 5",round(q(wall),2),round(q(wall,.95),2),
            round(q([a["nodeUs"] for a in group])/1000,2)," / ".join(rss),len(ops),first["dropbox"],first["github"],first["bytes"],", ".join(ops)]))+"|")
print("\nEach five-attempt cell had zero unexpected failures, timeouts, detected terminations, mismatches, or outstanding sessions. Cloudflare invocation telemetry is absent for every local request. Worker CPU median, p95, p99, maximum, violations, isolate memory, and billed SQL counts are unavailable. See the assessment for controls, cost, and limits. No deployed sink or Dropbox attempts.")
