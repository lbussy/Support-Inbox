#!/bin/bash
# Synthetic personal-use baseline. Run from the repository root on macOS.
set -euo pipefail
umask 077
work=$(mktemp -d /private/tmp/support-performance.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/Packages"
for package in IntakeCore IntakeSecurity IntakePersistence; do
    mkdir "$work/Packages/$package"
    cp -R "Packages/$package/"{Package.swift,Sources,Tests} "$work/Packages/$package/"
done
mkdir -p "$work/Sources/Bench"
cp Tests/Release/Bench.swift "$work/Sources/Bench/"
cd "$work"
cat > Package.swift <<'SWIFT'
// swift-tools-version: 6.0
import PackageDescription
let package = Package(name:"Bench", platforms:[.macOS(.v14)], dependencies:[.package(path:"Packages/IntakeCore"),.package(path:"Packages/IntakeSecurity")],targets:[.executableTarget(name:"Bench",dependencies:["IntakeCore","IntakeSecurity",.product(name:"InboxSamples",package:"IntakeCore")])])
SWIFT
sandbox-exec -p '(version 1)(allow default)(deny network*)' swift build --disable-sandbox -c release
sandbox-exec -p '(version 1)(allow default)(deny network*)' python3 - <<'PYTHON'
import random, hashlib, json, zipfile
from pathlib import Path

size = 25 * 1024**2
Path("hash.dat").write_bytes((bytes(range(251)) * (size // 251 + 1))[:size])
sample = random.Random(18).randbytes(7 * 1024**2)
with zipfile.ZipFile("weather.zip", "w", zipfile.ZIP_DEFLATED) as archive:
    archive.writestr("data.txt", sample)
    record = dict(path="data.txt", bytes=len(sample), sha256=hashlib.sha256(sample).hexdigest())
    archive.writestr("manifest.json", json.dumps(dict(projectID="weather", formatVersion=1, files=[record])))

import sqlite3
import subprocess
import time


def logical_bytes(store):
    total = 0
    for file in store.rglob("*"):
        try:
            if file.is_file():
                total += file.stat().st_size
        except FileNotFoundError:
            pass  # Transactional staging files can disappear during a sample.
    return total


for rep in range(3):
    for mode in ["hash", "inbox", "zip"]:
        existing = set(Path().glob("store-*"))
        started = time.perf_counter()
        process = subprocess.Popen(
            ["/usr/bin/time", "-l", ".build/release/Bench", mode],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        peak = 0
        while process.poll() is None:
            if mode == "zip":
                for store in set(Path().glob("store-*")) - existing:
                    peak = max(peak, logical_bytes(store))
            time.sleep(0.001)
        out, err = process.communicate()
        if process.returncode:
            raise RuntimeError(err)
        rss = next(line.split()[0] for line in err.splitlines() if "maximum resident" in line)
        print(rep, mode, "elapsed", round(time.perf_counter() - started, 4), "rss", rss, out.strip())
        if mode == "zip":
            store, = set(Path().glob("store-*")) - existing
            peak = max(peak, logical_bytes(store))
            db = sqlite3.connect("file:" + str(store / "Database/support-inbox.sqlite") + "?mode=ro", uri=True)
            tables = ["standard_cases", "manual_originals", "artifacts", "submissions"]
            rows = {name: db.execute("SELECT count(*) FROM " + name).fetchone()[0] for name in tables}
            db.close()
            if set(rows.values()) != {1}:
                raise RuntimeError(rows)
            print("sampled bytes", peak, "rows", rows)
PYTHON
