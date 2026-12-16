#!/bin/bash
# Local validation only. Never run Wrangler with an inherited account or network.
set -euo pipefail
umask 077
[[ $# == 1 ]] || { echo 'Expected a local node_modules directory' >&2; exit 2; }
modules=$(cd "$1" && pwd -P)
root=$(cd "$(dirname "$0")" && pwd -P)
work=$(mktemp -d /private/tmp/inbox-control.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir src tests sqlite sqlite/quota sqlite/shutdown
cp "$root/src/gate-e.mjs" src/
cp "$root/gate-e.template.json" wrangler.json
cp "$root"/tests/gate-e*.mjs tests/
cp "$modules/@cloudflare/workerd-darwin-arm64/bin/workerd" workerd
echo '760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  workerd' | shasum -a 256 -c -
env -i PATH="$PATH" HOME="$work" TMPDIR="$work" XDG_CONFIG_HOME="$work" CI=true \
  WRANGLER_SEND_METRICS=false MODULES="$modules" /usr/bin/sandbox-exec \
  -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'OFFLINE'
python3 -I - <<'PY'
import errno, socket
with socket.socket() as sock:
    if sock.connect_ex(("127.0.0.1", 1)) not in (errno.EPERM, errno.EACCES):
        raise SystemExit("Missing network isolation")
PY
node --test tests/gate-e.test.mjs
for scenario in shutdown quota; do
  node tests/gate-e-build.mjs "$scenario"
  ./workerd test "$scenario.capnp"
done
node "$MODULES/wrangler/bin/wrangler.js" deploy --dry-run --config wrangler.json --outdir out
cmp src/gate-e.mjs out/gate-e.mjs
du -sk .
OFFLINE
