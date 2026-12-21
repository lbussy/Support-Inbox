import {core, ingress, production, requireSafe} from "./isolation.mjs";

// Only JSON data from the bounded Worker list. Never format a provider value.
const object = x => x !== null && typeof x === "object" && !Array.isArray(x);
const empty = x => x === undefined || x === null || x === "";
const fields = ["truncated","cursor","next_cursor","next","next_page","cursors"];
const pageKeys = ["page","count","total_count","total_pages","per_page"];
function pagination(v, location, keys) {
  const check = (ok, field) => requireSafe(ok, "inventory."+location+"."+field);
  check(Object.keys(v).every(k => keys.includes(k) || fields.includes(k)), "unknown");
  check(v.truncated === undefined || v.truncated === false, "truncated");
  for (const k of ["cursor","next_cursor","next","next_page"]) check(empty(v[k]), k);
  const c = v.cursors;
  if (c === undefined || c === null) return;
  check(object(c) && Object.keys(c).every(k => k === "before" || k === "after"), "cursors");
  check(empty(c.before), "before");
  check(empty(c.after), "after");
}

export function validateEnvelope(response) {
  const check = (ok, field) => requireSafe(ok, "inventory."+field);
  check(object(response), "shape");
  check(response.success === true, "success");
  for (const key of ["errors","messages"]) {
    const value = response[key];
    // A null optional collection carries no entries. Never discard a warning.
    check(value === undefined || value === null || (Array.isArray(value) && !value.length), key);
  }
  const p = response.result_info;
  check(object(p), "info");
  check(p.page === 1, "page");
  check(p.count === 3, "count");
  check(p.total_count === 3, "total_count");
  check(p.total_pages === undefined || p.total_pages === 1, "total_pages");
  check(p.per_page === undefined ||
    (Number.isInteger(p.per_page) && p.per_page >= 3 && p.per_page <= 10), "per_page");
  pagination(response, "root", ["success","errors","messages","result","result_info"]);
  pagination(p, "meta", pageKeys);
  const rows = response.result;
  check(Array.isArray(rows) && rows.length === 3, "rows");
  check([core,ingress,production].every(name => rows.some(row => row?.name === name)), "names");
  for (const row of rows) if (row.name !== production)
    requireSafe(validTime(row.created_on,Date.parse("2026-12-20T16:17:34Z")), "inventory.creation");
  return response;
}

export function decodeInventory(status, bytes) {
  requireSafe(status === 200, "inventory.http");
  requireSafe(bytes instanceof Uint8Array && bytes.byteLength <= 98304, "inventory.size");
  let text, data;
  try {
    text = new TextDecoder("utf-8", {fatal:true}).decode(bytes);
    data = JSON.parse(text);
  } catch {
    throw Error("inventory.json");
  }
  // JSON.parse keeps the last duplicate. Check keys in each object before use.
  const stack = [];
  const tokens = /"(?:[^"\\]|\\.)*"\s*:?|[{}]|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/g;
  let countKey, info = false;
  for (const [token] of text.matchAll(tokens)) {
    if (countKey && /^[-0-9]/.test(token))
      requireSafe(/^(0|[1-9]\d*)$/.test(token), "inventory."+countKey);
    countKey = undefined;
    if (token === "{") stack.push(new Set());
    else if (token === "}") stack.pop();
    else if (token.endsWith(":")) {
      const key = JSON.parse(token.slice(0,-1));
      const keys = stack.at(-1);
      requireSafe(!keys.has(key), "inventory.duplicate");
      keys.add(key);
      if (stack.length === 1) info = key === "result_info";
      if (info && stack.length === 2 && pageKeys.includes(key)) countKey = key;
    }
  }
  return validateEnvelope(data);
}

// The caller still reserves the entire exchange before dispatch. No network here.
export async function readInventory(response) {
  requireSafe(response?.status === 200, "inventory.http");
  requireSafe(!response.redirected && !response.headers?.has("content-range") &&
    !response.headers?.has("link"), "inventory.headers");
  const bytes = new Uint8Array(98304);
  let size = 0;
  try {
    for await (const chunk of response.body) {
      if (!(chunk instanceof Uint8Array)) throw Error();
      if (chunk.byteLength > bytes.length-size) {
        size = bytes.length+1;
        break;
      }
      bytes.set(chunk,size);
      size += chunk.byteLength;
    }
  } catch {
    throw Error("inventory.stream");
  }
  requireSafe(size <= bytes.length, "inventory.size");
  return {status:200, bytes:bytes.subarray(0,size)};
}

// Accept UTC fractional precision without coercing values through Date.parse.
export function validTime(value,upper) {
  if (typeof value !== "string" ||
      !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,9})?Z$/.test(value)) return false;
  const ms = Date.parse(value);
  // Sub-millisecond digits must not round down onto an inclusive endpoint.
  if (ms === upper && /\.\d{3}\d*[1-9]\d*Z$/.test(value)) return false;
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0,19) === value.slice(0,19);
}
