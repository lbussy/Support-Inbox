"""Synthetic inputs and independent expected results for the Swift verification probe."""
import json
import os
from pathlib import Path
import shutil
import subprocess

from checks import PI, parse_receipt, proposed, InspectionError, qr_pair
from generate import sha, provider_hash
from lab import fixtures

root = Path("runs/crypto").resolve()
root.mkdir()
tool = Path(shutil.which("age")).resolve()
(root / "tool").write_text(str(tool))
(root / "pin").write_text(sha(tool.read_bytes()))


def corpus(parse, raw, project):
    folder = root / project
    folder.mkdir()
    fields = parse(raw)
    cases = [raw, raw.ljust(16384), raw.ljust(16385), b"\xef\xbb\xbf" + raw, raw + b"\0",
             b'{"schema_ver\\u0073ion":1,' + raw[1:], raw.rstrip()[:-1]+b",}",
             raw.replace(b"schema_version", b"schema_ver\\u0073ion"),
             raw.replace(b'"project_id"', b'"project_id"\xff')]
    for key in fields:
        cases.append(json.dumps({k: v for k, v in fields.items() if k != key}).encode())
    for key, values in dict(schema_version=[True, 1.0, 2, "1", None], extra=[0], case_id=["IIII-LLLL-UUUU"],
                            created_at_utc=["1900-02-29T00:00:00Z", "2000-02-29T00:00:00Z", "2026-01-01"],
                            archive_size=[False, 0, -1, 67108864, 67108865, 10**100],
                            encrypted_size=[0, 52428800, 52428801, 134217728, 134217729],
                            encrypted_sha256=["A"*64], encrypted_filename=["../name"],
                            issue_url=["https://github.com/WsprryPi/WsprryPi/issues/01"],
                            archive_filename=["../test.tar.gz"], app_version=["", "x"*129]).items():
        for value in values:
            cases.append(json.dumps(dict(fields, **{key: value})).encode())
    for i, data in enumerate(cases):
        try:
            parse(data)
            expected = "pass"
        except (InspectionError, ValueError):
            expected = "reject"
        (folder / f"{expected}-{i}").write_bytes(data)


for folder in PI.iterdir():
    if folder.is_dir():
        for name in ("receipt", "browser"):
            data = (folder / name).read_bytes()
            parse_receipt(data)
            (root / f"pi-{folder.name}-{name}").write_bytes(data)
corpus(parse_receipt, (PI / "65536/receipt").read_bytes(), "wsprrypi")
for mode in ("app_only", "partial", "full"):
    _, _, qr = qr_pair(mode)
    proposed(qr)
    (root / f"qr-{mode}").write_bytes(qr)
corpus(proposed, qr, "qrssmac")

# Run full producer/inspector generation again with an isolated disposable classic key.
fixtures.root = root
fixtures.identity = root / (fixtures.KEY + ".age-identity.txt")
subprocess.run(["age-keygen", "-pq=false", "-o", fixtures.identity], check=True, stderr=subprocess.DEVNULL)
os.chdir("lab")
fixtures.generate(root / "pi", 262144)
fixtures.generate(root / "historical", 27 * 1024 * 1024)
os.chdir("..")
(root / "pi/key").write_bytes(fixtures.identity.read_bytes().splitlines()[-1])
fixtures.identity.unlink()

key = root / "ephemeral"
subprocess.run(["age-keygen", "-o", key], check=True, stderr=subprocess.DEVNULL)
recipient = subprocess.check_output(["age-keygen", "-y", key]).strip()
folder = root / "qr"
folder.mkdir()
(folder / "key").write_bytes(key.read_bytes().splitlines()[-1])
key.unlink()
plain = Path("runs/full.zip").read_bytes()
cipher = subprocess.check_output(["age", "-r", recipient], input=plain)
fields = dict(proposed(qr), archive_sha256=sha(plain), archive_size=len(plain),
              encrypted_sha256=sha(cipher), encrypted_size=len(cipher))
(folder / "bundle").write_bytes(cipher)
(folder / "receipt").write_bytes((json.dumps(fields) + "\n").encode())

for folder in (root / "pi", root / "qr"):
    raw = (folder / "receipt").read_bytes()
    cipher = (folder / "bundle").read_bytes()
    (folder / "expected").write_text("\n".join([sha(raw), provider_hash(raw), sha(cipher), provider_hash(cipher)]))
