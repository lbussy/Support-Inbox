#!/bin/bash
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")/../.." && pwd -P)
dir=$(mktemp -d /private/tmp/si-delivery.XXXXXXXX)
echo "$dir"
cd "$dir"
mkdir persistence security
integration="$root/Packages/DropboxIntegration/Sources/DropboxIntegration"
cp "$root/Packages/DropboxIntegration/Tests/DropboxIntegrationTests/LoopbackCallback.swift" .
sed -n '/^extension String {$/,/^}$/p' "$integration/Provider.swift" > Wire.swift
cp "$root"/Packages/IntakePersistence/Sources/IntakePersistence/*.swift persistence/
cp "$root"/Packages/IntakeSecurity/Sources/IntakeSecurity/*.swift security/
cp "$root"/Services/Cloudflare/src/{direct,invitations}.mjs .
cp "$root"/Development/SyntheticDelivery/{*.py,*.swift,*.mjs,prepare.sh} .
git --no-lazy-fetch -C "$root/../WsprryPi" show 677bc9eb99c2efb4994895798a7de62bbe550c9f:scripts/support_upload.py > producer.py
cp -L /opt/homebrew/bin/{age,age-keygen} .
chmod 500 age age-keygen
shasum -a 256 -c - <<'PINS'
70cb4f0e3484be0270b6a042e04a62404f0955c139a61c72721c9139bc9c5926  producer.py
3438631999900e4b9384c14b4aa18543bde4aecd4ed22b6d4410808744e38667  direct.mjs
8f299c2aca304814505594195ef1018b0f8ecf0da7412804fe5b07e2cc655255  invitations.mjs
PINS
env -i PATH="/opt/homebrew/bin:/usr/bin:/bin" TMPDIR="$dir/" HOME="$dir" /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' /bin/bash -eu <<'OFFLINE'
swiftc -swift-version 6 -module-cache-path cache -parse-as-library LoopbackCallback.swift Wire.swift Callback.swift -o callback
swiftc -swift-version 6 -module-cache-path cache -emit-module -emit-library -Xlinker -install_name -Xlinker @loader_path/libIntakePersistence.dylib -module-name IntakePersistence persistence/*.swift -o libIntakePersistence.dylib
swiftc -swift-version 6 -module-cache-path cache -parse-as-library -I . -L . -lIntakePersistence security/*.swift Inspect.swift -o inspect
shasum -a 256 *.swift *.py *.mjs prepare.sh security/*.swift persistence/*.swift age age-keygen inspect callback libIntakePersistence.dylib > SHA256SUMS
shasum -a 256 SHA256SUMS
python3 -IB delivery.py
OFFLINE
