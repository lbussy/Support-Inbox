"""Generate synthetic age artifacts only, using disposable test keys."""
import hashlib
import io
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tarfile

MIB = 1 << 20
MAX = 25 * MIB
KEY = "wsprrypi-bundle-2026-01"
ISSUE = "https://github.com/WsprryPi/WsprryPi/issues/123"
STAMP = "2026-12-13T00:00:00Z"
sha = lambda b: hashlib.sha256(b).hexdigest()


def archive(n, issue, case):
    payload = os.urandom(n)
    context = dict(kind="existing_github_issue", issue_url=issue, problem_description=None, contact=None)
    if not issue:
        context.update(kind="no_github", problem_description="synthetic", contact="test@example.invalid")
    manifest = dict(schema_version=1, contract_version=1, project_id="wsprrypi",
                    project_version="0.0.0-test", case_id=case, created_at_utc=STAMP,
                    collection_options=dict(configuration_files_included=False,
                                            full_logs_included=False, i2c_probe_requested=False),
                    privacy_categories=[], collection_warnings=[], support_context=context,
                    files=[dict(path="sample.bin", size=n, sha256=sha(payload))])
    out = io.BytesIO()
    with tarfile.open(fileobj=out, mode="w:gz", compresslevel=1) as tar:
        for name, data in [("sample.bin", payload), ("manifest.json", json.dumps(manifest).encode())]:
            info = tarfile.TarInfo("bundle/" + name)
            info.size = len(data)
            tar.addfile(info, io.BytesIO(data))
    return out.getvalue()


def generate(folder, target, issue=ISSUE):
    recipient = subprocess.check_output(["age-keygen", "-y", identity]).strip()
    encrypt = lambda b: subprocess.check_output(["age", "-r", recipient], input=b)
    case = "-".join(secrets.token_hex(2).upper() for _ in range(3))
    # One 16-byte authentication tag per 64 KiB age payload chunk.
    overhead = len(encrypt(b"x")) - 17
    size = target - overhead
    for _ in range(5):
        size = target - overhead - 16 * ((size + 65535) // 65536)
    raw = archive(size - 2048 - size // 2000, issue, case)
    # Standard gzip zero padding is inside the encryption boundary.
    raw += bytes(size - len(raw))
    cipher = encrypt(raw)
    if len(cipher) != target:
        raise ValueError("Unexpected age framing")
    artifact = secrets.token_hex(16)
    receipt = dict(schema_version=1, project_id="wsprrypi", case_id=case, artifact_id=artifact,
                   created_at_utc=STAMP, archive_filename="wsprrypi-support-synthetic.tar.gz",
                   archive_size=size, archive_sha256=sha(raw),
                   encrypted_filename=f"wsprrypi-support-{case}-{artifact}.tar.gz.age",
                   encrypted_size=target, encrypted_sha256=sha(cipher), bundle_encryption_key_id=KEY,
                   issue_url=issue, upload_state="encrypted_artifact_downloaded")
    folder.mkdir()
    (folder / "bundle").write_bytes(cipher)
    (folder / "receipt").write_text(json.dumps(receipt) + "\n")
    (folder / "browser").write_text(json.dumps(receipt, indent=2) + "\n")
    subprocess.run([sys.executable, "../reference/inspect_received_support_bundle.py",
                    "--age", Path(shutil.which("age")).resolve(), "--identity", identity,
                    "--ciphertext", folder / "bundle", "--receipt", folder / "receipt",
                    "--work-directory", root], stdout=subprocess.DEVNULL, check=True)


if __name__ == "__main__":
    os.umask(0o077)
    root = Path(sys.argv[1]).resolve()
    root.mkdir()
    identity = root / (KEY + ".age-identity.txt")
    subprocess.run(["age-keygen", "-o", identity], check=True, stderr=subprocess.DEVNULL)
    try:
        manifest = {}
        for n in (65536, MIB, 5*MIB, 10*MIB, MAX-1, MAX, MAX+1, 27*MIB, "private"):
            folder = root / str(n)
            if n == "private":
                generate(folder, 65536, None)
            else:
                generate(folder, n)
            b = (folder / "bundle").read_bytes()
            receipt = (folder / "receipt").read_bytes()
            manifest[str(n)] = dict(size=len(b), sha256=sha(b),
                dropbox=sha(b"".join(hashlib.sha256(b[i:i+4*MIB]).digest() for i in range(0,len(b),4*MIB))),
                receipt_sha256=sha(receipt), browser_sha256=sha((folder / "browser").read_bytes()),
                artifact=json.loads(receipt)["artifact_id"])
        (root / "manifest.json").write_text(json.dumps(manifest, indent=2))
        b = (root / "65536/bundle").read_bytes()
        (root / "truncated").write_bytes(b[:-1])
        (root / "suffix").write_bytes(b+b"x")
        (root / "corrupt").write_bytes(b[:-1]+bytes([b[-1]^1]))
        (root / "invalid-age").write_bytes(b"x"+b[1:])
        (root / "malformed").write_bytes(b'{"schema_version":')
        (root / "oversize-receipt").write_bytes(b"x"*16385)
        r = json.loads((root / "65536/receipt").read_bytes())
        for key, value in dict(case_id="AAAA-BBBB-CCCC", artifact_id="a"*32,
                               encrypted_size=len(b)-1, encrypted_sha256="0"*64).items():
            bad = dict(r, **{key:value})
            bad["encrypted_filename"] = f"wsprrypi-support-{bad['case_id']}-{bad['artifact_id']}.tar.gz.age"
            (root / ("wrong-"+key)).write_text(json.dumps(bad))
    finally:
        identity.unlink(missing_ok=True)
