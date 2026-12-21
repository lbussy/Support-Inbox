import {issuance} from "./issuance.mjs";

// Adapters keep the dashboard readout and both one-time values private.
// No implicit transport, credential store, dashboard action, or production path.
export async function prepareAccess(config, io) {
  config = Object.freeze({...config});
  const gate = issuance(config);
  const attempted = [];
  let role = "none", stage = "plan";
  try {
    for (const expected of ["scripts","observability"]) {
      role = expected;
      stage = "plan";
      const plan = gate.plan(io.now());
      if (plan.role !== role) throw Error();
      stage = "review";
      const {summary,raw} = await io.review(plan);
      stage = "reserve";
      // Must atomically refuse an already charged name, including after restart.
      if (await io.reserveOnce(plan.name) !== true) throw Error();
      stage = "authorization";
      gate.authorize(io.now(),summary,raw);
      attempted.push(plan.name);
      stage = "submission";
      const outcome = await io.submitOnce(plan);
      const earliest = gate.received(io.now(),outcome);
      stage = "validity";
      if (io.now() < earliest) await io.waitUntil(earliest);
      if (io.now() < earliest || io.now() >= config.start + 7200000) throw Error();
      stage = "verification";
      const result = await io.verifyOnce(role);
      gate.verify(io.now(),result);
    }
    return {ready:gate.release(io.now()),attempted};
  } catch {
    gate.stop();
    // Never retry. Caller enters independent closure even on reconciliation failure.
    return {ready:false,role,stage,attempted};
  }
}
