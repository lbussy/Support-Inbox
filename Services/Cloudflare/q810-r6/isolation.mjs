// Only the existing, disabled Q810 pair is eligible for revision 6.
export const ingress = "si-q810-r2", core = ingress + "-core";
export const production = "wsprrypi-support";
export const pair = Object.freeze([core, ingress]);
export function requireSafe(value, code) {
  if (!value) throw Error(code);
}
const check = requireSafe;
const object = value => value !== null && typeof value === "object" && !Array.isArray(value);
const exact = (value, keys) => object(value) && Object.keys(value).length === keys.length &&
  keys.every(key => Object.hasOwn(value, key));
const id = value => typeof value === "string" && /^[a-f0-9]{32}$/.test(value);
const known = ["workers","durable_objects","domains","routes","queues","dispatch_namespace_outbounds"];

export function inventory(rows, page, window) {
  check(Array.isArray(rows) && rows.length === 3 && page?.page === 1 &&
    page.total_count === 3 && page.count === 3, "inventory.incomplete");
  check(rows.every(row => object(row) && id(row.id)) &&
    new Set(rows.map(row => row.id)).size === 3, "inventory.identity");
  const ids = {};
  for (const target of [...pair, production]) {
    const hits = rows.filter(row => row.name === target);
    check(hits.length === 1, "inventory.names");
    if (target !== production) {
      const created = Date.parse(hits[0].created_on);
      check(created >= window.from && created <= window.to, "inventory.creation");
      ids[target] = hits[0].id;
    }
  }
  return Object.freeze(ids);
}

export function identity(target, worker, ids) {
  check(pair.includes(target) && exact(ids, pair) && pair.every(x => id(ids[x])) &&
    ids[core] !== ids[ingress] && worker?.id === ids[target] && worker.name === target, "worker.identity");
}

export function isolation(target, worker, ids, namespace) {
  identity(target, worker, ids);
  const refs = worker.references;
  check(object(refs) && Object.keys(refs).every(key => known.includes(key)), "references.shape");
  function list(key) {
    if (!Object.hasOwn(refs, key)) return [];
    check(Array.isArray(refs[key]), "references.array");
    return refs[key];
  }
  for (const key of known.slice(2)) check(list(key).length === 0, "references.external");
  const callers = list("workers");
  // Workers service bindings use id/name. No alternate or name-only match.
  check(callers.length === (target === core ? 1 : 0), "caller.count");
  if (target === core) {
    const caller = callers[0];
    check(exact(caller, ["id","name"]), "caller.shape");
    check(caller.id === ids[ingress], "caller.id");
    check(caller.name === ingress, "caller.name");
    check(id(namespace), "namespace.unpinned");
  }
  const objects = list("durable_objects");
  // Self references may be absent. The forward SCREEN binding is mandatory.
  check(objects.length <= (target === core ? 1 : 0), "object.count");
  for (const ref of objects) {
    check(exact(ref, ["worker_id","worker_name","namespace_id","namespace_name"]), "object.shape");
    check(ref.worker_id === ids[core] && ref.worker_name === core &&
      ref.namespace_id === namespace && ref.namespace_name === core + "_Screen", "object.identity");
  }
}

export function bindings(target, actual, expected, pinned) {
  check(pair.includes(target) && Array.isArray(actual) && Array.isArray(expected) &&
    actual.length === expected.length && actual.every(object) &&
    new Set(expected.map(b => b.name)).size === expected.length, "bindings.count");
  const required = target === ingress ? "CORE" : "SCREEN";
  check(expected.some(b => b.name === required), "bindings.required");
  for (const spec of expected) {
    const b = actual.find(item => item.name === spec.name);
    check(b && b.type === spec.type, "bindings.type");
    if (b.name === "CORE") {
      check(target === ingress && b.type === "service" && b.service === core &&
        b.entrypoint == null && (b.environment == null || b.environment === "production") &&
        b.props == null && b.version_id == null && b.namespace == null, "binding.service");
    } else if (b.name === "SCREEN") {
      check(target === core && b.type === "durable_object_namespace" &&
        b.class_name === "Screen" && b.script_name == null && b.environment == null &&
        id(b.namespace_id) && (pinned === undefined || pinned === b.namespace_id), "binding.namespace");
      pinned = b.namespace_id;
    } else if (spec.type === "plain_text") {
      check(b.text === spec.text, "binding.constant");
    } else check(spec.type === "secret_text", "binding.unexpected");
  }
  return pinned;
}

// Independently report containment even when a caller check fails.
// An isolation failure always blocks progression, including after shutdown.
export function controls(target, worker, ids, enabled, logging) {
  identity(target, worker, ids);
  const s = worker.subdomain, o = worker.observability;
  check((target === ingress || !enabled) && s?.enabled === enabled &&
    s.previews_enabled === false && s.url === "https://" + target + ".wsprrypi.workers.dev", "route");
  const none = value => value === undefined || (Array.isArray(value) && value.length === 0);
  check(worker.logpush === false && none(worker.tail_consumers) && o?.enabled === logging &&
    !o.traces?.enabled && none(o.logs?.destinations) && none(o.traces?.destinations), "observability");
  if (logging) check(target === core && o.logs?.enabled === true &&
    o.logs.invocation_logs === true && o.logs.head_sampling_rate === 1, "logging.private");
  else check(!o.logs?.enabled, "logging.disabled");
}
