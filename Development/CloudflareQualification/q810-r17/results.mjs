// Only emit known operation names and expected codes after the driver has
// checked the complete response. Never forward provider bodies or input data.
import {ops, check} from "./plan.mjs";
export function progress(phase, emit) {
  const order = phase === "E" ? ["probe", "stop"] : [...Object.keys(ops), "stop"];
  let index = 0, pending = false;
  return (op, measured) => {
    check(index < order.length && op === order[index] && measured === pending);
    const status = Object.hasOwn(ops, op) ? ops[op] : 200;
    emit(Object.freeze({phase, operation:op, status, functional:true,
      telemetry:measured ? "passed" : "pending"}));
    pending = !measured;
    if (measured) index++;
  };
}
