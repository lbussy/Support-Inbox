// No network, clock, browser, token values, or persistent state. Pass metadata only.
// One instance per authorized window. The private external action ledger survives
// process loss. Never reconstruct an instance to replay an uncertain operation.
export function issuance({account, scripts, observability, start}) {
  const minute = 60000;
  const utc = t => new Date(t).toISOString().replace(".000Z", "Z");
  const id = s => typeof s === "string" && /^[a-f0-9]{32}$/.test(s);
  const roles = ["scripts", "observability"];
  const grants = [scripts, observability];
  const names = ["S", "O"].map(s => "Q810R5-" + start + "-" + s);
  const expiry = Math.floor(start / minute) * minute + 239 * minute;
  const endE = start + 120 * minute;
  let state = "plan", index = 0, last = start, begin;
  const verified = new Set();

  function requireCheck(condition) {
    if (!condition) {
      state = "stopped";
      throw Error("Q810 credential check stopped");
    }
  }
  requireCheck([account, ...grants].every(id) && new Set([account, ...grants]).size === 3);
  requireCheck(Number.isSafeInteger(start) && String(start).length === 13 &&
    utc(start).slice(0, 10) === utc(start + 240 * minute).slice(0, 10));

  function step(expected, now) {
    requireCheck(state === expected && Number.isSafeInteger(now) && now >= last && now < endE);
    last = now;
  }
  function plan(now) {
    step("plan", now);
    // Set a prospective start, allowing at least three minutes for form entry.
    begin = (Math.floor(now / minute) + 4) * minute;
    requireCheck(begin + 10 * minute < endE);
    state = "review";
    return Object.freeze({role: roles[index], name: names[index],
      not_before: utc(begin), expires_on: utc(expiry)});
  }
  function authorize(now, summary, raw) {
    step("review", now);
    // Consume before returning control to the single dashboard click.
    state = "stopped";
    requireCheck(now < begin - 1000 && summary.account === account &&
      summary.name === names[index] && summary.absent === true &&
      summary.permission === ["Workers Scripts Write", "Workers Observability Read"][index]);
    requireCheck(typeof raw === "string" && raw.length <= 4096);
    let body;
    try { body = JSON.parse(raw); } catch { requireCheck(false); }
    // Reject duplicate keys and ambiguous serialization. Expected values have no whitespace.
    requireCheck(raw.replace(/[ \t\r\n]/g, "") === JSON.stringify(body));
    const exact = (o, keys) => o !== null && typeof o === "object" &&
      !Array.isArray(o) && Object.keys(o).length === keys.length && keys.every(k => Object.hasOwn(o, k));
    requireCheck(exact(body, ["name","policies","condition","not_before","expires_on"]) &&
      body.name === names[index] && body.not_before === utc(begin) &&
      body.expires_on === utc(expiry) && exact(body.condition, []) &&
      Array.isArray(body.policies) && body.policies.length === 1);
    const policy = body.policies[0];
    const key = "com.cloudflare.api.account." + account;
    requireCheck(exact(policy, ["effect","permission_groups","resources"]) &&
      policy.effect === "allow" && exact(policy.resources, [key]) && policy.resources[key] === "*" &&
      Array.isArray(policy.permission_groups) && policy.permission_groups.length === 1 &&
      exact(policy.permission_groups[0], ["id"]) && policy.permission_groups[0].id === grants[index]);
    state = "issued";
    return roles[index];
  }
  function received(now, outcome) {
    step("issued", now);
    requireCheck(outcome === "single-private-transfer");
    state = "verify";
    return begin + 1000;
  }
  function verify(now, metadata) {
    step("verify", now);
    state = "stopped";
    requireCheck(now >= begin + 1000 && metadata.status === "active" &&
      id(metadata.id) && !verified.has(metadata.id) &&
      metadata.not_before === utc(begin) && metadata.expires_on === utc(expiry));
    verified.add(metadata.id);
    state = ++index === 2 ? "ready" : "plan";
  }
  function release(now) {
    step("ready", now);
    state = "spent";
    return true;
  }
  return Object.freeze({plan, authorize, received, verify, release, stop() { state = "stopped"; }});
}
