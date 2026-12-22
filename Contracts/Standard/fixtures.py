"""Produce two disposable offline examples. Never supply real identities or data."""

import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile


def sha(data):
    return hashlib.sha256(data).hexdigest()


def tool(*args, data=None):
    return subprocess.run(args, input=data, check=True, capture_output=True, timeout=15).stdout


def report(root, project):
    root.mkdir(mode=0o700)
    sample = b"offline fixture"
    manifest = dict(
        formatVersion=1, projectID=project,
        files=[dict(path="data.txt", bytes=len(sample), sha256=sha(sample))],
    )
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", zipfile.ZIP_DEFLATED) as writer:
        writer.writestr("data.txt", sample)
        writer.writestr("manifest.json", json.dumps(manifest))
    plain = stream.getvalue()
    secret = tool("age-keygen", "-pq=false")
    key = next(line for line in secret.splitlines() if line.startswith(b"AGE-SECRET-KEY-1"))
    recipient = tool("age-keygen", "-y", data=key + b"\n").strip()
    cipher = tool("age", "-r", recipient, data=plain)
    submission = "27dc4ace-ef1b-40b5-9ecc-78bf21060847"
    name = submission + ".zip.age"
    receipt = dict(
        version=1, projectID=project, submissionID=submission, filename=name, keyID="test-key",
        ciphertextBytes=len(cipher), ciphertextSHA256=sha(cipher), zipBytes=len(plain), zipSHA256=sha(plain),
    )
    (root / name).write_bytes(cipher)
    (root / (submission + ".receipt.json")).write_text(json.dumps(receipt), encoding="utf-8")
    identity = root.parent / (project + ".identity")
    identity.write_bytes(key)
    identity.chmod(0o400)
    (root.parent / (project + ".recipient")).write_bytes(recipient)
    (root.parent / (project + ".zip")).write_bytes(plain)


if __name__ == "__main__":
    os.umask(0o077)
    base = Path(tempfile.mkdtemp(prefix="inbox-pair-", dir="/private/tmp"))
    for name in ("weather", "radio"):
        report(base / name, name)
    print(base)
