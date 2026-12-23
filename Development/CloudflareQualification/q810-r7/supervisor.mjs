import {report} from "./failure.mjs";
import {recovery} from "./lifecycle.mjs";
import {requireSafe as check} from "./isolation.mjs";

// No ambient credentials, default transport, clock, or automatic execution.
// Invoke only from an authorized supervisor after C and both verified grants.
export async function qualify(io) {
  const flow = recovery(io);
  let phase = "E", step = "baseline", failure, exposed = false, closure;
  const evidence = [];
  try {
    check(await io.authorized("E") === true, "hold");
    await flow.preflight();
    for (const p of ["E","F"]) {
      phase = p;
      step = "stage";
      if (p === "F") check(await io.authorized("F") === true, "hold");
      await flow.stage(p);
      step = "enable";
      check(await io.ready(p) === true, "hold");
      exposed = true;
      await flow.enable(p);
      step = "driver";
      const result = await io.drive(p,flow.current());
      step = "disable";
      await flow.disable(p);
      exposed = false;
      step = "denial";
      check(await io.denied(p) === true, "denial");
      step = "evidence";
      check(await io.accept(p,result) === true, "evidence");
      evidence.push(p);
    }
  } catch (error) {
    // Only allow fixed verifier codes into evidence, never adapter messages.
    const code = step!=="driver" && typeof error?.message === "string" &&
      /^(caller\.(count|shape|id|name)|object\.(count|shape|identity)|references\.(array|shape|external)|history\.(pins|count|split|identity|time|duplicate)|recovery\.evidence|module\.digest|binding\.namespace|denial|evidence|hold)$/.test(error.message)
      ? error.message : "unverified";
    const detail=step==="driver"?report(error):undefined;
    failure = detail?{phase,step,code:detail.reason,detail}:{phase,step,code};
  } finally {
    // Closure uses the separate reserve, even if an operation timed out.
    io.beginClosure();
    closure = await flow.close();
    if (exposed) closure.independentCheckRequired = true;
  }
  return {evidence,failure,closure};
}
