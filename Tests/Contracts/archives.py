"""Create synthetic hostile archives only in the launcher's private sandbox."""
import gzip
import hashlib
import io
import json
from pathlib import Path
import subprocess
import tarfile
import zipfile

root = Path("runs/crypto")
bad = root / "bad"
bad.mkdir()
good = root / "good"
good.mkdir()
for mode in ("full", "app_only", "partial"):
    (good / (mode + ".zip")).write_bytes(Path("runs", mode + ".zip").read_bytes())

summary = "support-summary.txt"
manifest = "support-bundle-manifest.json"
raw = (Path("runs/full") / manifest).read_bytes()
base = {f.name: f.read_bytes() for f in Path("runs/full").iterdir() if f.is_file()}


def make_zip(files, link=False):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_DEFLATED) as writer:
        for path, data in files.items():
            if link and path == summary:
                info = zipfile.ZipInfo("full/" + path)
                info.external_attr = 0o120777 << 16
                writer.writestr(info, data)
            else:
                writer.writestr("full/" + path, data)
    return out.getvalue()


def reject(name, changes):
    (bad / (name + ".zip")).write_bytes(make_zip({**base, **changes}))


for n, path in enumerate(["../escape", "/root", "a\\b", "C:/x", "x//y", "./a", "z/" * 17 + "x",
                          "SUPPORT-SUMMARY.txt", "support-summary.txt/x", "a\x01b", "a" * 256]):
    reject("path" + str(n), {path: b"x"})
reject("unicode", {"caf\u00e9": b"x", "cafe\u0301": b"x"})
reject("duplicate", {manifest: b'{"schema_ver\\u0073ion":1,' + raw[1:]})
reject("nested", {summary: b"PK\x03\x04nested"})
reject("bomb", {summary: bytes(3 * 1024 * 1024)})
reject("empty", {summary: b""})
reject("unlisted", {"extra": b"extra"})
reject("metadata", {"._" + summary: b"spoof"})
for field, value in [("bundle_mode", "unknown"), ("schema_version", True),
                     ("app_enrichment_succeeded", False), ("app_version", ""), ("artifacts", []),
                     ("generated_at", "2026-02-30T00:00:00Z"), ("runtime_export", {"attempted": True, "succeeded": False})]:
    doc = json.loads(raw)
    doc[field] = value
    reject(field, {manifest: json.dumps(doc).encode()})
(bad / "link.zip").write_bytes(make_zip(base, True))
valid = make_zip(base)
central = valid.index(b"PK\x01\x02")
for label, flag in [("volume", 0x08), ("directory", 0x10), ("device", 0x40)]:
    damaged = bytearray(valid)
    damaged[central + 38] |= flag
    (bad / (label + ".zip")).write_bytes(damaged)
for label, offset in [("local", 30), ("crc", 14), ("size", central + 24), ("offset", central + 42),
                      ("method", 8), ("flags", 6), ("count", len(valid)-12)]:
    damaged = bytearray(valid)
    damaged[offset] ^= 1
    (bad / (label + ".zip")).write_bytes(damaged)
(bad / "truncated.zip").write_bytes(valid[:-2])
(bad / "nul.zip").write_bytes(valid.replace(b"full/", b"fu\0l/"))
(bad / "absolute.zip").write_bytes(valid.replace(b"full/", b"/ull/"))
(bad / "missing.zip").write_bytes(make_zip({manifest: raw}))

for label, field, value in [("exit", "termination_status", 1), ("reason", "termination_reason", "signal")]:
    changed = json.loads(raw)
    changed["runtime_export"][field] = value
    reject(label, {manifest: json.dumps(changed).encode()})
spoof = json.loads(raw)
spoof["artifacts"].append(dict(logical_name="main_window_screenshot", owner="app", requirement="conditional",
                               status="included", bundle_path="other.png"))
reject("spoof", {manifest: json.dumps(spoof).encode(), "other.png": b"synthetic"})
reject("truncated-appledouble", {"._" + summary: bytes.fromhex("0005160700020000")})

# Optional evidence and real AppleDouble metadata written by ditto.
native = Path("runs/full")
doc = json.loads(raw)
for logical, path in [("main_window_screenshot", "QRSSMac-window.png"),
                      ("recent_crash_report_1", "crash-reports/QRSSMac-synthetic.ips"),
                      ("recent_crash_reports", "crash-reports")]:
    doc["artifacts"].append(dict(logical_name=logical, owner="app", requirement="conditional",
                                 status="included", bundle_path=path))
    if path != "crash-reports":
        (native / path).parent.mkdir(exist_ok=True)
        (native / path).write_bytes(b"synthetic")
(native / manifest).write_text(json.dumps(doc))
subprocess.run(["xattr", "-w", "com.example.synthetic", "test", native / summary], check=True)
subprocess.run(["ditto", "-c", "-k", "--keepParent", native, good / "optional.zip"], check=True)

doc["artifacts"][-1]["status"] = "failed"
doc["app_enrichment_succeeded"] = False
(native / manifest).write_text(json.dumps(doc))
subprocess.run(["ditto", "-c", "-k", "--keepParent", native, good / "warning.zip"], check=True)

# Preserve the valid archive before testing container mutations.
identity = root / "pi/key"
plain = subprocess.check_output(["age", "-d", "-i", identity, root / "pi/bundle"])
(root / "valid.tar.gz").write_bytes(plain)
tar = gzip.decompress(plain)
(bad / "short.gz").write_bytes(gzip.compress(tar[:-10240]))
(bad / "crc.gz").write_bytes(gzip.compress(tar)[:-5] + b"\xff" * 5)
(bad / "suffix.gz").write_bytes(plain + b"x")
(bad / "checksum.gz").write_bytes(gzip.compress(b"\0" + tar[1:]))
(bad / "digest.gz").write_bytes(gzip.compress(tar[:512] + bytes([tar[512] ^ 1]) + tar[513:]))
for i, (path, kind) in enumerate([("bundle/../x", b"0"), ("/bundle/x", b"0"), ("bundle/x", b"2"),
                                  ("bundle/x", b"1"), ("bundle/x", b"3"), ("bundle/x", b"6"),
                                  ("bundle/sample.bin", b"0"), ("bundle/SAMPLE.bin", b"0")]):
    entry = tarfile.TarInfo(path)
    entry.type = kind
    (bad / f"tar{i}.gz").write_bytes(gzip.compress(entry.tobuf() + tar))

# Authenticate a genuine encrypted envelope around a hostile archive. Transport must pass first.
for project, hostile in [("pi", "tar0.gz"), ("qr", "path0.zip")]:
    folder = root / project
    recipient = subprocess.check_output(["age-keygen", "-y", folder / "key"]).strip()
    archive = (bad / hostile).read_bytes()
    cipher = subprocess.check_output(["age", "-r", recipient], input=archive)
    receipt = json.loads((folder / "receipt").read_bytes())
    receipt.update(archive_size=len(archive), archive_sha256=hashlib.sha256(archive).hexdigest(),
                   encrypted_size=len(cipher), encrypted_sha256=hashlib.sha256(cipher).hexdigest())
    (folder / "hostile").write_bytes(cipher)
    (folder / "hostile-receipt").write_text(json.dumps(receipt))
