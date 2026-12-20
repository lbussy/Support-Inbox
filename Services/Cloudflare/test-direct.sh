#!/bin/bash
# Run only the independent synthetic model. No provider, package install, or preserved lab.
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
work=$(mktemp -d /private/tmp/support-coordinator.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
modules=$(cd "${1:?Pass local node_modules}" && pwd -P)
cp "$modules/@cloudflare/workerd-darwin-arm64/bin/workerd" workerd
echo '760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  workerd' | shasum -a 256 -c -
mkdir tests sqlite
cp -R "$root"/{src,pilot,direct,candidate.template.json} .
cp "$root"/tests/verifier.mjs tests/
if [[ -n "${2:-}" ]]; then
    cp "$2" producer.py
    echo '5a3a3c5e6a99d99ee44ccc84fc5c7472974c1be567e364f47c5b4e087bd59601  producer.py' | shasum -a 256 -c -
fi
env -i PATH="$PATH" HOME="$work" TMPDIR="$work" XDG_CONFIG_HOME="$work" CI=true MODULES="$modules" WRANGLER_SEND_METRICS=false /usr/bin/sandbox-exec \
  -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'OFFLINE'
python3 -I - <<'PY'
import errno, socket
with socket.socket() as sock:
    assert sock.connect_ex(("127.0.0.1", 1)) in (errno.EPERM, errno.EACCES)
PY
cp candidate.template.json wrangler.json
node "$MODULES/wrangler/bin/wrangler.js" deploy --dry-run --config wrangler.json --outdir out
cp out/direct.js issuer.mjs
if [[ -f producer.py ]]; then python3 -I -B direct/producer.py; fi
node direct/ledger.test.mjs
node direct/cutover.test.mjs
node direct/build.mjs
./workerd test config.capnp
OFFLINE
