"""Optional offline adapter for the reviewed WsprryPi uploader, with synthetic bytes only."""
import hashlib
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
