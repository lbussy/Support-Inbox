"""Run only the inspected SSH serialization expression with synthetic inputs."""
import ast
import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
from types import SimpleNamespace

lab = Path.cwd()
fixtures = Path(os.environ["FIXTURES"]).resolve(strict=True)
if not fixtures.is_relative_to(lab.parent / "runs"):
    raise ValueError("Expected private lab fixtures")
os.umask(0o077)
src = lab.parent / "reference"
openssl = Path(os.environ["OPENSSL_ROOT"])
source = (src/"client.py").read_text()
if hashlib.sha256(source.encode()).hexdigest() != "6dcf30279908351daaa05d5c669057c86746188dcf48bd93aa7e9248e03337b2":
    raise ValueError("Review the changed client before evaluating its receipt expression")
expr, = [n.args[0] for n in ast.walk(ast.parse(source)) if isinstance(n, ast.Call)
         and isinstance(n.func, ast.Attribute) and n.func.attr == "write_text"
         and isinstance(n.func.value, ast.Name) and n.func.value.id == "receipt"]
with tempfile.TemporaryDirectory(dir=os.environ["TMPDIR"]) as tmp:
    exe = Path(tmp)/"writer"
    subprocess.run(["c++","-std=c++20","-I",src,"-I",openssl/"include",
                    "receipt-check/writer.cpp",src/"support_bundle_private_artifact.cpp",
                    "-L",openssl/"lib","-lcrypto","-o",exe],check=True)
    for folder in [fixtures/"65536",fixtures/"private"]:
        original = (folder/"receipt").read_bytes()
        j = json.loads(original)
        browser = subprocess.check_output([exe,folder/"receipt",tmp])
        if browser != (folder/"browser").read_bytes():
            raise ValueError("C++ serializer mismatch")
        # Freeze only the clock. The client normally requires an issue.
        clock = SimpleNamespace(datetime=SimpleNamespace(now=lambda tz:
            datetime.datetime.fromisoformat(j["created_at_utc"])),timezone=datetime.timezone)
        data = dict(json=json,dict=dict,datetime=clock,case=j["case_id"],artifact=j["artifact_id"],
                    archive=Path(j["archive_filename"]),archive_size=j["archive_size"],digest=j["archive_sha256"],
                    name=j["encrypted_filename"],encrypted=folder/"bundle",cipher_sha=j["encrypted_sha256"],
                    key={"key_id":j["bundle_encryption_key_id"]},issue_url=j["issue_url"])
        ssh = eval(compile(ast.Expression(expr),"client.py","eval"),{"__builtins__":{"__import__":__import__}},data)
        if ssh.encode() != original:
            raise ValueError("SSH serializer mismatch")
print("Exact browser and SSH v1 bytes matched both fixtures")
