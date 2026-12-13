#!/bin/bash
# Development only. All tests run from a private snapshot under a mandatory sandbox.
set -euo pipefail
umask 077
if [[ $# != 1 || ! -x /usr/bin/sandbox-exec ]]; then
  echo "Usage on macOS: bash qualify.sh PATH_TO_LOCAL_WSPRRYPI_CLONE" >&2
  exit 2
fi
ref=$(cd "$1" && pwd -P)
cd "$(dirname "$0")"
rev=69cc39dec7efee8e18c6ad6a4e6a35b23168ce43
run=$(mktemp -d /private/tmp/inbox.XXXXXXXX)
echo "Private local results: $run"
mkdir "$run"/{reference,lab,runs}
cp package{,-lock}.json worker.mjs "$run/"
cp lab/{bench,lab.test,local,recovery.test,stream,transport,worker,workflow,workflow.test}.mjs lab/{fixtures,summarize}.py "$run/lab/"
mkdir "$run/lab/receipt-check" "$run/lab/screen"
cp lab/receipt-check/{check.py,writer.cpp} "$run/lab/receipt-check/"
cp lab/screen/{dry.mjs,setup.mjs,sink.mjs,observations.json,telemetry.test.mjs} "$run/lab/screen/"
cp qualify.sh "$run/"
for file in scripts/maintainer/inspect_received_support_bundle.py support/dropbox-issuer/client.py src/{json.hpp,support_bundle_private_artifact.cpp,support_bundle_private_artifact.hpp}; do
  GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1 git --no-lazy-fetch -C "$ref" cat-file blob "$rev:$file" > "$run/reference/${file##*/}"
done
blocked=${EXCLUDED_TREE:-$ref}
test -r "$blocked/AGENTS.md" || { echo "Expected a local WsprryPi checkout for isolation check" >&2; exit 1; }
cd "$run"
profile='(version 1)(allow default)(deny file-read* (subpath (param "EXCLUDED_TREE")))(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))'
env -i BLOCKED_PROBE="$blocked/AGENTS.md" PATH="$PATH" HOME="$run" TMPDIR="$run" FIXTURES="$run/runs/fixtures" \
  OPENSSL_ROOT="${OPENSSL_ROOT:-/opt/homebrew/opt/openssl@3}" \
  npm_config_cache="${npm_config_cache:-$HOME/.npm}" WRANGLER_SEND_METRICS=false \
  /usr/bin/sandbox-exec -D "EXCLUDED_TREE=$blocked" -p "$profile" /bin/bash -eu -o pipefail <<'LOCAL'
if head -c 1 "$BLOCKED_PROBE" >/dev/null 2>&1; then
  echo "Reference isolation failed" >&2
  exit 1
fi
unset BLOCKED_PROBE
echo "Excluded source tree unreadable"
npm ci --offline --ignore-scripts --no-audit --no-fund --userconfig=/dev/null --globalconfig="$HOME/empty-global.npmrc"
{
  date -u
  node -v
  python3 --version
  age --version
  node -p 'require("./node_modules/miniflare/package.json").version'
  node_modules/.bin/workerd --version
} > versions
shasum -a 256 package*.json worker.mjs reference/* lab/*.{mjs,py} lab/receipt-check/* lab/screen/* qualify.sh > hashes
cd lab
python3 fixtures.py "$FIXTURES"
python3 receipt-check/check.py
MANIFEST_SHA=$(shasum -a 256 "$FIXTURES/manifest.json" | cut -d' ' -f1)
export MANIFEST_SHA
echo "$MANIFEST_SHA  runs/fixtures/manifest.json" >> ../hashes
node --test lab.test.mjs recovery.test.mjs workflow.test.mjs > ../tests.log 2>&1 || { tail -60 ../tests.log; exit 1; }
tail -9 ../tests.log
grep -Eq 'pass (6[2-9]|[7-9][0-9]|[1-9][0-9]{2,})$' ../tests.log
grep -Eq 'skipped 0$' ../tests.log
node --test screen/telemetry.test.mjs
node screen/dry.mjs
node bench.mjs > ../results.jsonl
cd ..
shasum -a 256 -c hashes > verified
python3 lab/summarize.py "$PWD" > summary.md
echo "Validated local comparison"
LOCAL
