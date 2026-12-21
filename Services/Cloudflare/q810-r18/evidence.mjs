// The collector already verifies version, execution model, scope, and time.
// A matching console message is optional. A contradictory one is unsafe.
export function measurePair(rows, marker, mark, check) {
  const ids = new Set();
  let measurement;
  for (const {$metadata: meta, $workers: worker, source} of rows) {
    mark("pair.marker");
    const messages = [meta.message, typeof source === "string" ? source : source?.message]
      .filter(value => value !== undefined);
    if (messages.some(value => typeof value === "string" && value.startsWith("q810."))) {
      check(messages.every(value => value === marker));
    }

    mark("pair.request");
    const keys = [meta.requestId, worker.requestId].filter(value => value !== undefined);
    check(keys.length > 0);
    for (const key of keys) {
      check(typeof key === "string" && key.length > 0 && key.trim() === key);
      ids.add(key);
    }
    check(ids.size === 1);

    mark("pair.time");
    const {cpuTimeMs: cpu, wallTimeMs: wall, outcome} = worker;
    if (cpu === undefined && wall === undefined) continue;
    check(outcome === "ok" && Number.isSafeInteger(cpu) && cpu >= 0 &&
      Number.isSafeInteger(wall) && wall >= 0);
    if (measurement) check(cpu === measurement.cpu && wall === measurement.wall);
    measurement = {cpu, wall};
  }
  mark("pair.time");
  check(measurement);
  return measurement;
}
