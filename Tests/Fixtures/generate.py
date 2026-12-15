"""Synthetic inputs only. No account or diagnostic data."""
import hashlib
import io
import json
import os
from pathlib import Path
import random
import subprocess
import tarfile
import zipfile

K = 1024
M = K * K
SIZES = (0, 1, 64*K, 128*K, 256*K, 512*K, M, 4*M-1, 4*M, 4*M+1,
         5*M, 10*M, 25*M-1, 25*M, 25*M+1, 50*M-1, 50*M, 50*M+1)


def blocks(size, compressible):
    rng = random.Random(42)
    while size:
        n = min(size, 256*K)
        yield bytes(n) if compressible else rng.randbytes(n)
        size -= n


def sha(data):
    return hashlib.sha256(data).hexdigest()


def provider_hash(data):
    return sha(b"".join(hashlib.sha256(data[i:i+4*M]).digest()
                        for i in range(0, len(data), 4*M)))


def qr_pair(mode):
    folder = Path("runs") / mode
    archive = folder.with_suffix(".zip")
    subprocess.run(["/usr/bin/ditto", "-c", "-k", "--keepParent", folder, archive], check=True)
    raw = archive.read_bytes()
    key = folder.with_suffix(".agekey")
    try:
        subprocess.run(["age-keygen", "-o", key], check=True, stderr=subprocess.DEVNULL)
        recipient = subprocess.check_output(["age-keygen", "-y", key]).strip()
        cipher = subprocess.check_output(["age", "-r", recipient], input=raw)
        if subprocess.check_output(["age", "-d", "-i", key], input=cipher) != raw:
            raise ValueError("Synthetic ZIP round trip failed")
    finally:
        key.unlink(missing_ok=True)
    artifact = os.urandom(16).hex()
    fields = dict(schema="qrssmac.support.receipt", schema_version=1, project_id="qrssmac",
                  case_id="ABCD-EFGH-JKMN", artifact_id=artifact, created_at_utc="2026-01-01T00:00:00Z",
                  app_version="1.0-test", bundle_encryption_key_id="qrssmac-bundle-2026-01",
                  archive_format="zip", archive_size=len(raw), archive_sha256=sha(raw),
                  encrypted_filename=f"qrssmac-support-ABCD-EFGH-JKMN-{artifact}.zip.age",
                  encrypted_size=len(cipher), encrypted_sha256=sha(cipher))
    return raw, cipher, (json.dumps(fields, sort_keys=True) + "\n").encode()


def unsafe_pair():
    """Tiny traversal cases for future archive tests. Never extract."""
    z, t = io.BytesIO(), io.BytesIO()
    with zipfile.ZipFile(z, "w") as archive:
        archive.writestr("../escape", b"")
    with tarfile.open(fileobj=t, mode="w:gz") as archive:
        archive.addfile(tarfile.TarInfo("bundle/../escape"))
    return z.getvalue(), t.getvalue()
