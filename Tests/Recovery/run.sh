#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
work=$(mktemp -d /private/tmp/support-recovery.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
swiftc -swift-version 6 -parse-as-library -module-cache-path "$work/cache" \
    Packages/IntakePersistence/Sources/IntakePersistence/*.swift Tests/Recovery/Interrupt.swift \
    -o "$work/probe"
for point in activation standardStored standardBlocked pendingKey transaction cursor cursorCommitted claimed writing written moved committed; do
    mkdir "$work/$point"
    (
        cd "$work/$point"
        code=0
        "$work/probe" "$point" || code=$?
        [[ "$code" == 86 ]]
        "$work/probe" "verify-$point"
        "$work/probe" "verify-$point"
    )
done
