// Identify evidence by content. Provider record labels and ordering are incidental.
export function measurePair(pair, marker, mark, check) {
  mark("pair.marker");
  const markers = new Set();
  for (const row of pair) {
    const {$metadata: meta, source} = row;
    const text = typeof source === "string" ? source : source?.message;
    const fields = [meta.message, text].filter(v => v !== undefined);
    if (fields.includes(marker)) {
      check(fields.every(v => v === marker));
      markers.add(row);
    }
    for (const v of fields) {
      if (typeof v === "string" && v.startsWith("q810.")) check(v === marker);
    }
  }
  check(markers.size > 0);

  mark("pair.request");
  const ids = new Set();
  for (const row of pair) {
    const values = [row.$metadata.requestId, row.$workers.requestId].filter(v => v !== undefined);
    check(values.length > 0);
    for (const id of values) {
      check(typeof id === "string" && id.length > 0 && id.trim() === id);
      ids.add(id);
    }
  }
  check(ids.size === 1);

  mark("pair.time");
  let measurement;
  let distinct = false;
  for (const row of pair) {
    const w = row.$workers;
    const {cpuTimeMs: cpu, wallTimeMs: wall, outcome} = w;
    if (cpu === undefined && wall === undefined) continue;
    check(outcome === "ok" && Number.isSafeInteger(cpu) && cpu >= 0 &&
      Number.isSafeInteger(wall) && wall >= 0);
    if (measurement) check(cpu === measurement.cpu && wall === measurement.wall);
    distinct ||= markers.size === 2 || !markers.has(row);
    measurement = {cpu, wall};
  }
  // A single row cannot supply both roles while the second proves nothing.
  check(measurement && distinct);
  return measurement;
}
