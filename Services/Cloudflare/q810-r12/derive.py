"""Derive only the supervisor layer from the verified R11 build."""
from pathlib import Path

def replace(s, a, b):
    if s.count(a) != 1:
        raise ValueError(a)
    return s.replace(a, b)

def splice(s, left, right, body):
    a = s.index(left)
    return s[:a] + body + s[s.index(right, a):]

p = Path("inventory.mjs")
s = replace(p.read_text(), 'import {inventory,validNames,required}', 'import {inventory}')
s = replace(s, 'const expected=required;\n', '')
s = replace(s, 'core, ingress, production, requireSafe', 'core, ingress, requireSafe')
s = splice(s, "const accountId", "const exact", 'import {reconcile} from "./gate.mjs";\n')
s = splice(s, "const version", "export function freezeInventory", "")
s = replace(s, "view.details.find(d=>d.name===production)", "view.production")
s = splice(s, " for(const name of [core,ingress]){\n  const history", " return pins;", "")
s = replace(s, "const baseline={...io.baseline};", "const baseline={};")
s = replace(s, "Object.assign(baseline,pins);", "Object.assign(baseline,pins,{priorRequests:view.screen.requests,priorClosure:view.priorClosure,priorEOnly:view.priorEOnly});")
p.write_text(s)

p = Path("lifecycle.mjs")
s = 'import {verifyHistory} from "./gate.mjs";\n' + p.read_text()
s = replace(s, "&& v.version_id.startsWith(expected[i])", "&& (original || v.version_id===expected[i])")
s = replace(s, "baseline.noAlternateIngress === true && ", "")
s = splice(s, "        const pins = baseline[x];", "        await checkBindings", """        versions.set(x,await checkDeployment(x,historyWindows[x],true));
""")
s = replace(s, "      for (const x of pair) {\n        versions.set", "      namespace=baseline.namespace;\n      for (const x of pair) {\n        versions.set")
s = replace(s, "        await inspect(x,false,false);\n      }\n    });\n  }\n  async function stage", """        await inspect(x,false,false);
      }
      verifyHistory(baseline.account,versions.get(core),versions.get(ingress));
    });
  }
  async function stage""")
p.write_text(s)
for p in [Path("grants/issuance.mjs"), Path("grants/reservation.mjs"),
          *Path(".").glob("grant-handoff*.mjs"), *Path(".").glob("token-inventory*.mjs")]:
    p.write_text(p.read_text().replace("R11", "R12"))
# Share the bounded UTF-8 and duplicate-key decoder with management responses.
p = Path("envelope.mjs")
s = replace(p.read_text(), '  requireSafe(bytes instanceof Uint8Array && bytes.byteLength <= 98304, "inventory.size");',
    '''  return validateEnvelope(decodeBody(bytes));
}
export function decodeBody(bytes) {
  requireSafe(bytes instanceof Uint8Array && bytes.byteLength <= 98304, "inventory.size");''')
p.write_text(replace(s, '  return validateEnvelope(data);', '  return data;'))
