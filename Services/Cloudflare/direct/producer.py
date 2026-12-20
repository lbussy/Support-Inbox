"""Optional offline adapter for the reviewed WsprryPi uploader, with synthetic bytes only."""
import hashlib
import io
import subprocess
import tarfile
import http.client
import json
import runpy
from pathlib import Path
from unittest.mock import patch

uploader = runpy.run_path("producer.py")
case = "ABCD-0123-4567"
artifact = "b" * 32
cipher = b"synthetic ciphertext"
receipt = json.dumps(dict(schema_version=1, project_id="wsprrypi", issue_url=None,
                          artifact_id=artifact, case_id=case,
                          encrypted_sha256=hashlib.sha256(cipher).hexdigest())).encode()
calls = []


class Local:
    def __init__(self, host, timeout):
        self.host = host

    def request(self, method, target, data, headers):
        assert method == "POST"
        if not calls:
            assert self.host == "support.wsprrypi.net"
            assert headers["Content-Type"] == "application/json"
            if issue is None:
                assert target == "/v1/invitations/redeem"
                assert json.loads(data) == dict(pin="000001", case_id=case, artifact_id=artifact)
                Path("wire").write_bytes(data)
            else:
                assert target == "/v1/issues/123/uploads" and data == b'{"client_protocol":2}'
                Path("issue-wire").write_bytes(data)
            self.result = {key: "https://content.dropboxapi.com/apitul/" + key for key in ("bundle", "receipt")}
        else:
            assert self.host == "content.dropboxapi.com"
            assert (target, data) == [("/apitul/bundle", cipher), ("/apitul/receipt", receipt)][len(calls)-1]
            self.result = {"content-hash": hashlib.sha256(hashlib.sha256(data).digest()).hexdigest()}
        calls.append(target)

    def getresponse(self):
        self.status = 200
        return self

    def read(self, maximum):
        return json.dumps(self.result).encode()

    def close(self):
        pass


with patch.object(http.client, "HTTPSConnection", Local):
    for issue in (None, "123"):
        calls.clear()
        if issue:
            receipt = json.dumps(dict(json.loads(receipt), issue_url="https://github.com/WsprryPi/WsprryPi/issues/123")).encode()
        uploader["transfer"](uploader["DIRECT_ORIGIN"], issue, cipher, receipt, None if issue else "000001")
        assert len(calls) == 3
print("Synthetic producer issue and invitation transfers and hash confirmations passed")

# Exercise the two frozen helper entry points, including browser approval
# seals and standalone saved-file checks. Fresh offline age identity only.
folder = Path.cwd() / artifact
folder.mkdir(mode=0o700)
identity = subprocess.check_output(["age-keygen"], stderr=subprocess.DEVNULL)
recipient = subprocess.check_output(["age-keygen", "-y"], input=identity).strip().decode()
(folder / "identity").write_bytes(identity)
archive = folder / "example.tar.gz"
encrypted = folder / f"wsprrypi-support-{case}-{artifact}.tar.gz.age"
sidecar = folder / f"wsprrypi-support-{case}-{artifact}.receipt.json"
with patch.object(http.client, "HTTPSConnection", Local):
    for issue in (None, "123"):
        url = "https://github.com/WsprryPi/WsprryPi/issues/123" if issue else None
        pin = None if issue else "000001"
        for path in (archive, encrypted, sidecar):
            path.unlink(missing_ok=True)
        with tarfile.open(archive, "w:gz") as tar:
            payload = json.dumps({"issue_url":url,"case_id":case}).encode()
            member = tarfile.TarInfo("bundle/synthetic.json")
            member.size = len(payload)
            tar.addfile(member, io.BytesIO(payload))
        raw = archive.read_bytes()
        cipher = subprocess.check_output(["age","-r",recipient], input=raw)
        encrypted.write_bytes(cipher)
        metadata = dict(schema_version=1,project_id="wsprrypi",case_id=case,artifact_id=artifact,
                        created_at_utc="2026-12-20T00:00:00Z",archive_filename=archive.name,
                        archive_size=len(raw),archive_sha256=hashlib.sha256(raw).hexdigest(),
                        encrypted_filename=encrypted.name,encrypted_size=len(cipher),
                        encrypted_sha256=hashlib.sha256(cipher).hexdigest(),
                        bundle_encryption_key_id="synthetic",issue_url=url,
                        upload_state="encrypted_artifact_downloaded")
        for browser in (True, False):
            calls.clear()
            receipt = (json.dumps(metadata,indent=2 if browser else None)+"\n").encode()
            sidecar.unlink(missing_ok=True)
            sidecar.write_bytes(receipt)
            for path in (archive, encrypted, sidecar):
                path.chmod(0o400)
            if browser:
                request = dict(receipt=receipt.decode(),issue=url,case=case,job=artifact,
                               directory=str(folder),key="synthetic",expires="2099-01-01T00:00:00Z")
                if not issue:
                    request["invitation_pin"] = pin
                uploader["transfer"](uploader["DIRECT_ORIGIN"], *uploader["approved_pair"](request))
            else:
                uploader["upload_pair"](uploader["DIRECT_ORIGIN"], issue, encrypted, sidecar,
                                        uploader["hashes"](cipher), receipt, pin)
            assert len(calls) == 3
            assert subprocess.check_output(["age","-d","-i",str(folder/"identity")],input=cipher) == raw
            assert sidecar.read_bytes() == receipt and encrypted.read_bytes() == cipher
print("RC helper console and standalone entry points: four encrypted local pairs matched")
