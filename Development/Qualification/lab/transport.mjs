// Local workerd transport fault injection only. No external fetch calls.
import { transfer } from "./stream.mjs";

export default {
  async fetch(req) {
    const scenario = new URL(req.url).pathname.slice(1);
    const cancel = new AbortController();
    let produced = 0, consumed = 0, cancelled = false, ahead = 0;
    let inputBytes = 0, outputBytes = 0, leadBytes = 0;
    if (["stall-source","stall-sink"].includes(scenario)) setTimeout(()=>cancel.abort(),100);
    const size = 8 * 1024 * 1024;
    const chunk = new Uint8Array(16384);
    chunk.set(new TextEncoder().encode("age-encryption.org/v1\n"));
    const body = new ReadableStream({
      pull(controller) {
        if (scenario === "stall-source" && produced === 2) return new Promise(resolve =>
          cancel.signal.addEventListener("abort",resolve,{once:true}));
        if (scenario === "disconnect" && produced === 4) {
          cancel.abort();
          controller.error(new Error("disconnect"));
        } else if (produced === size/chunk.length) controller.close();
        else {
          controller.enqueue(chunk.slice());
          produced++;
          inputBytes += chunk.length;
          leadBytes = Math.max(leadBytes,inputBytes-outputBytes);
          ahead = Math.max(ahead, produced - consumed);
        }
      },
      cancel() { cancelled = true; },
    });
    const db = {
      async send(path, stream, signal) {
        const reader = stream.getReader();
        try {
          for (;;) {
            const part=await reader.read();
            if (part.done) break;
            outputBytes+=part.value.byteLength;
            if (scenario==="stall-sink" && !signal.aborted) {
              await new Promise(resolve=>signal.addEventListener("abort",resolve,{once:true}));
              signal.throwIfAborted();
            }
            consumed++;
            if (scenario === "reject") throw 429;
            if (scenario === "timeout") {
              await new Promise(resolve => setTimeout(resolve, 10));
              cancel.abort();
              signal.throwIfAborted();
            }
            if (scenario === "slow" && consumed === 1) await new Promise(resolve => setTimeout(resolve, 50));
          }
          return true;
        } finally { await reader.cancel().catch(() => {}); }
      },
    };
    const headers = new Headers({ "Content-Type":"application/octet-stream" });
    if (scenario === "length") headers.set("Content-Length", String(size-1));
    let accepted = false;
    try { accepted = await transfer({body,headers}, {size,variant:"B5"}, db, cancel.signal, "/test"); }
    catch { /* Only the outcome and counters leave the isolate. */ }
    return Response.json({ accepted, produced, consumed, cancelled, ahead, leadBytes, inputBytes, outputBytes });
  },
};
