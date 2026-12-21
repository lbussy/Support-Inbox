// Only emit known operation names and expected codes after the driver has
// checked the complete response. Never forward provider bodies or input data.
import {ops, check} from "./plan.mjs";
export function progress(phase, emit) {
  const order = phase === "E" ? ["probe", "stop"] : [...Object.keys(ops), "stop"];
  const completed = {
    repeat: "open issue",
    replay: "follow-up PIN",
    private: "direct PIN"
  };
  let index = 0;
  return op => {
    check(index < order.length && op === order[index]);
    const status = Object.hasOwn(ops, op) ? ops[op] : 200;
    emit(Object.freeze({phase, operation:op, status, functional:true,
      ...(Object.hasOwn(completed, op) ? {workflow:completed[op]} : {})}));
    index++;
  };
}
