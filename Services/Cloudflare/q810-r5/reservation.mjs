import {closeSync, fsyncSync, lstatSync, openSync, realpathSync, writeSync} from "node:fs";
import {isAbsolute, join} from "node:path";

// Use one previously created private directory for the entire run, outside Git.
// Files contain only a charge marker. Never remove them to retry issuance.
export function reserveOnce(directory, name) {
  if (!/^Q810R5-[0-9]{13}-[SO]$/.test(name) || !isAbsolute(directory) ||
      realpathSync(directory) !== directory) return false;
  const st = lstatSync(directory);
  if (!st.isDirectory() || (st.mode & 0o077) || st.uid !== process.getuid()) return false;
  const fd = openSync(join(directory,name + ".charged"),"wx",0o600);
  try {
    if (writeSync(fd,"charged\n") !== 8) return false;
    fsyncSync(fd);
    return true;
  } finally { closeSync(fd); }
}
