import { lab, fixture, transfer } from './model.mjs';

// Crash after the SQLite intent commits, before any response is observable.
// Only the non-secret server ID and liability leave the isolated child.
const { admit, api, sink } = lab(12000, process.argv[2]);
const f = fixture();
const g = admit(f);
sink.write = () => {
  process.stdout.write(JSON.stringify([g.id, f.data.length + f.receipt.length]), () => process.exit(86));
  return new Promise(() => {});
};
await transfer(api, f, g);
throw new Error('missing crash');
