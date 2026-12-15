#!/bin/bash
# Run only the independent synthetic model. No provider, package install, or preserved lab.
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
work=$(mktemp -d /private/tmp/support-coordinator.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir src tests
cp "$root"/src/*.mjs src/
cp "$root"/tests/*.mjs tests/
env -i PATH="$PATH" HOME="$work" TMPDIR="$work" /usr/bin/sandbox-exec \
    -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'OFFLINE'
python3 -I - <<'PY'
import errno, socket
with socket.socket() as sock:
    if sock.connect_ex(("127.0.0.1", 1)) not in (errno.EPERM, errno.EACCES):
        raise SystemExit("Missing network isolation")
PY
node --test tests/*.test.mjs
node tests/screen.mjs
OFFLINE
