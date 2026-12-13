// SPDX-License-Identifier: MIT
const hex = bytes => Array.from(new Uint8Array(bytes), x => x.toString(16).padStart(2, "0")).join("");
const utf8 = s => new TextEncoder().encode(s);
const check = (ok, status = 400) => { if (!ok) throw status; };

// Hold one byte until EOF so an excess suffix cannot race a successful commit.
// Await each write. A full archive is never accumulated in JS.
async function pump(body, writable, job, hashing, signal) {
  const reader = body.getReader(), writer = writable.getWriter();
  const stream = hashing ? new crypto.DigestStream("SHA-256") : null;
  const digester = stream?.getWriter();
  const cancel = () => {
    reader.cancel().catch(() => {});
    writer.abort().catch(() => {});
  };
  signal.addEventListener("abort", cancel, { once: true });
  let count = 0, last;
  const magic = utf8("age-encryption.org/v1\n");
  try {
    while (true) {
      signal.throwIfAborted();
      const { done, value } = await reader.read();
      if (done) break;
      if (!value.byteLength) continue;
      check(count + value.byteLength <= job.size, 413);
      for (let i = 0; i < value.length && count+i < magic.length; i++)
        check(value[i] === magic[count+i], 422);
      count += value.length;
      if (digester) await digester.write(value);
      if (count === job.size) {
        last = value.slice(-1);
        if (value.length > 1) await writer.write(value.subarray(0, -1));
      } else await writer.write(value);
    }
    check(last && count >= magic.length, 422);
    if (digester) {
      await digester.close();
      check(hex(await stream.digest) === job.sha, 422);
    }
    await writer.write(last);
    await writer.close();
  } catch (e) {
    await Promise.allSettled([reader.cancel(), writer.abort()]);
    throw e;
  } finally {
    signal.removeEventListener("abort", cancel);
  }
}

export async function transfer(req, job, db, signal, path) {
  check(req.body && req.headers.get("Content-Type") === "application/octet-stream");
  const length = req.headers.get("Content-Length");
  check(length === null || length === String(job.size), 422);
  let meta;
  if (job.variant === "B1") {
    meta = await db.send(path, req.body, signal);
  } else {
    const pipe = new FixedLengthStream(job.size);
    const stop = new AbortController();
    signal = AbortSignal.any([signal, stop.signal]);
    const copying = job.variant === "B2" ? req.body.pipeTo(pipe.writable, { signal }) :
      pump(req.body, pipe.writable, job, job.variant !== "B5", signal);
    const sending = db.send(path, pipe.readable, signal).catch(error => {
      stop.abort();
      throw error;
    });
    const [source, destination] = await Promise.allSettled([copying, sending]);
    if (source.status === "rejected" && typeof source.reason === "number") throw source.reason;
    if (destination.status === "rejected") throw destination.reason;
    if (source.status === "rejected") throw source.reason;
    meta = destination.value;
  }
  return meta;
}
