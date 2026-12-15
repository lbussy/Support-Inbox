#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd -P)
if (( $# < 1 || $# > 2 )); then
  echo 'Usage: test-worker.sh WORKERD [wsprrypi|all]' >&2
  exit 2
fi
case "${2-all}" in
  wsprrypi) trials="pi-controls pi-pilot" ;;
  all) trials="pi-controls pi-pilot controls pilot" ;;
  *) echo 'Expected wsprrypi or all' >&2; exit 2 ;;
esac
work=$(mktemp -d /private/tmp/inbox-worker.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
cp "${1:?Pass the pinned workerd executable}" "$work/workerd"
cd "$work"
echo '760e30952bedc4fbe7e03ab8347b280e0fc04aaf5923201446425623ed996042  workerd' | shasum -a 256 -c -
mkdir src tests
cp "$root"/src/*.mjs src/
cp "$root"/tests/*.mjs tests/
env -i TRIALS="$trials" PATH="$PATH" HOME="$work" TMPDIR="$work" /usr/bin/sandbox-exec \
  -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'OFFLINE'
python3 -I - <<'PY'
import errno, socket
with socket.socket() as sock:
    if sock.connect_ex(("127.0.0.1", 1)) not in (errno.EPERM, errno.EACCES):
        raise SystemExit("Missing network isolation")
PY
for trial in $TRIALS; do
    echo "Offline trial: $trial"
    mkdir "$trial"
    cd "$trial"
    cp -R ../src ../tests .
    mkdir sqlite
    node tests/build.mjs "$trial"
    ../workerd test config.capnp
    cd ..
done
du -sk .
OFFLINE
