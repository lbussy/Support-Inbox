#!/bin/bash
# No fallback to unsandboxed execution. Use local Git objects only.
set -euo pipefail
umask 077
[[ $# == 2 && -x /usr/bin/sandbox-exec ]] || {
    echo 'Usage on macOS: bash Tests/Contracts/run.sh WSPRRYPI_CLONE QRSSMAC_CLONE' >&2
    exit 2
}
root=$(cd "$(dirname "$0")/../.." && pwd -P)
pi=$(cd "$1" && pwd -P)
qr=$(cd "$2" && pwd -P)
temp=$(mktemp -d /private/tmp/si-contracts.XXXXXXXX)
trap 'rm -rf -- "$temp"' EXIT
cd "$temp"
mkdir reference runs lab
cp "$root"/Tests/Contracts/{checks.py,mocks.py,crypto.py,CryptoProbe.swift,archives.py,ArchiveProbe.swift} .
mkdir persistence security
if [[ "${SUPPORT_TEST_COORDINATOR:-0}" == 1 ]]; then
    mkdir src tests
    cp "$root"/Services/Cloudflare/src/*.mjs src/
    cp "$root"/Services/Cloudflare/tests/{model,compatibility}.mjs tests/
fi
cp "$root"/Packages/IntakePersistence/Sources/IntakePersistence/*.swift persistence/
cp "$root"/Packages/IntakeSecurity/Sources/IntakeSecurity/*.swift security/
cp "$root"/Tests/Fixtures/{generate.py,ManifestFixture.swift} .
cp "$root"/Development/Qualification/lab/fixtures.py lab/
mkdir lab/receipt-check
cp "$root"/Development/Qualification/lab/receipt-check/writer.cpp lab/receipt-check/
cp "$root"/Tests/Contracts/receipt_check.py lab/receipt-check/check.py
env -i pi="$pi" qr="$qr" PATH="$PATH" HOME="$temp" TMPDIR="$temp" FIXTURES="$temp/runs/pi" \
    OPENSSL_ROOT="${OPENSSL_ROOT:-/opt/homebrew/opt/openssl@3}" \
    /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' \
    /bin/bash -eu -o pipefail <<'OFFLINE'
python3 -I - <<'PY'
import errno, socket
with socket.socket() as probe:
    try:
        probe.bind(("127.0.0.1", 0))
    except OSError as error:
        if error.errno not in (errno.EPERM, errno.EACCES):
            raise
    else:
        raise SystemExit("Network isolation missing")
with socket.socket() as probe:
    if probe.connect_ex(("127.0.0.1", 1)) not in (errno.EPERM, errno.EACCES):
        raise SystemExit("Outbound isolation missing")
PY
echo "Network denied, including loopback"
export GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0
for file in scripts/maintainer/inspect_received_support_bundle.py support/dropbox-issuer/client.py src/{support_bundle_private_artifact.cpp,support_bundle_private_artifact.hpp,json.hpp}; do
    git --no-lazy-fetch -C "$pi" cat-file blob "677bc9eb99c2efb4994895798a7de62bbe550c9f:$file" > "reference/${file##*/}"
done
for file in macos/QRSSMacSwiftApp/Sources/{SupportBundleManifest,SupportBundleVendorLogCollector}.swift tests/support_bundle_manifest_tests.swift; do
    git --no-lazy-fetch -C "$qr" cat-file blob "4bc7945c639a60fa1594f12f703729173a7420d1:$file" > "reference/${file##*/}"
done
python3 --version
swiftc --version
age --version
shasum -a 256 crypto.py archives.py CryptoProbe.swift ArchiveProbe.swift security/*.swift persistence/*.swift checks.py mocks.py generate.py ManifestFixture.swift reference/* lab/fixtures.py lab/receipt-check/*
(cd lab && python3 -I fixtures.py "$FIXTURES" && python3 -I receipt-check/check.py)
swiftc -module-cache-path "$TMPDIR/cache" reference/*.swift -o manifest-tests
./manifest-tests
echo "Pinned QRSSMac manifest suite passed"
swiftc -module-cache-path "$TMPDIR/cache" reference/SupportBundleManifest.swift ManifestFixture.swift -o manifest-fixture
./manifest-fixture
python3 -sB checks.py
python3 -sB crypto.py
if [[ -f tests/compatibility.mjs ]]; then node tests/compatibility.mjs; fi
python3 -sB archives.py
swiftc -swift-version 6 -module-cache-path "$TMPDIR/cache" -emit-module -emit-library \
    -module-name IntakePersistence persistence/*.swift -o "$TMPDIR/libIntakePersistence.dylib"
swiftc -swift-version 6 -module-cache-path "$TMPDIR/cache" -parse-as-library -I . -L . \
    -lIntakePersistence security/*.swift CryptoProbe.swift ArchiveProbe.swift -o crypto-probe
python3 -I - <<'PY'
import subprocess
subprocess.run(["./crypto-probe"], check=True, timeout=120)
PY
OFFLINE
