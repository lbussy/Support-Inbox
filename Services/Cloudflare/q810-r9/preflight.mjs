import {core,ingress,requireSafe} from "./isolation.mjs";
import {moduleCheck} from "./lifecycle.mjs";

const check = value => requireSafe(value,"inventory.payload");
const exact = (obj,fields) => obj && Object.keys(obj).length === fields.length &&
  fields.every(key => Object.hasOwn(obj,key));

// Check both complete bodies before the first stage write. OFF is pinned once.
export function checkSpec(name,spec,phase) {
  check([core,ingress].includes(name) && exact(spec,["bindings","compatibility_date","main_module","modules"]));
  moduleCheck(name,spec);
  const m=spec.modules[0];
  check(exact(m,["name","content_base64","content_type"]) &&
    m.content_type==="application/javascript+module");
  const link=name===core?"SCREEN":"CORE";
  const b=spec.bindings;
  check(Array.isArray(b) && b.some(x=>x.name===link));
  if(phase==="OFF") check(b.length===2 && b.some(x=>x.name==="PHASE" &&
    x.type==="plain_text" && x.text==="OFF"));
  for(const item of b) {
    if(item.name!==link) check(exact(item,["name","type","text"]));
    else if(name===core) check(exact(item,["name","type","class_name"]) &&
      item.type==="durable_object_namespace" && item.class_name==="Screen");
    else check(exact(item,["name","type","service"]) &&
      item.type==="service" && item.service===core);
  }
}
