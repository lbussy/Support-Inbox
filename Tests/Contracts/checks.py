"""Offline Phase 1 expectations for generated test inputs only."""
import datetime
from dataclasses import replace
import hashlib
import io
import json
import re
import tarfile
import unittest
import zipfile
from pathlib import Path

from generate import blocks, M, SIZES, qr_pair, unsafe_pair, sha, provider_hash
from mocks import Completion, retrieve, Coordinator, Declaration, Object, Storage, check_bytes
from reference.inspect_received_support_bundle import (
    InspectionError, InspectionStatus, parse_receipt, safe_member_name, strict_json
)

PI = Path("runs/pi")
QR_KEYS = set("schema schema_version project_id case_id artifact_id created_at_utc app_version "
              "bundle_encryption_key_id archive_format archive_size archive_sha256 "
              "encrypted_filename encrypted_size encrypted_sha256".split())


def proposed(raw):
    """Test oracle for the proposed QRSSMac wire examples, not an app parser."""
    if len(raw) > 16384:
        raise ValueError("oversize")
    r = strict_json(raw)
    if type(r) is not dict or set(r) != QR_KEYS:
        raise ValueError("shape")
    for k in QR_KEYS:
        expected = int if k in ("schema_version", "archive_size", "encrypted_size") else str
        if type(r[k]) is not expected:
            raise ValueError("type")
    patterns = {"case_id": r"[0-9A-HJKMNP-TV-Z]{4}(?:-[0-9A-HJKMNP-TV-Z]{4}){2}",
                "artifact_id": "[a-f0-9]{32}", "app_version": "[ -~]{1,128}",
                "bundle_encryption_key_id": "qrssmac-bundle-[0-9]{4}-(0[1-9]|1[0-2])",
                "created_at_utc": "[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z",
                "archive_sha256": "[a-f0-9]{64}", "encrypted_sha256": "[a-f0-9]{64}"}
    if any(not re.fullmatch(pattern, r[k]) for k, pattern in patterns.items()):
        raise ValueError("syntax")
    datetime.datetime.strptime(r["created_at_utc"], "%Y-%m-%dT%H:%M:%SZ")
    if (r["schema"] != "qrssmac.support.receipt" or r["schema_version"] != 1
            or r["project_id"] != "qrssmac" or r["archive_format"] != "zip"
            or not 0 < r["archive_size"] < r["encrypted_size"] <= 50*M
            or r["encrypted_filename"] != f"qrssmac-support-{r['case_id']}-{r['artifact_id']}.zip.age"):
        raise ValueError("binding")
    return r


def declaration(raw, cipher):
    r = proposed(raw)
    return Declaration(r["project_id"], "1"*32, r["artifact_id"], r["case_id"],
                       r["bundle_encryption_key_id"], r["encrypted_filename"],
                       "2026-01-01T00:01:00Z", r["encrypted_size"], r["encrypted_sha256"],
                       len(raw), sha(raw), provider_hash(cipher), provider_hash(raw))


class Contracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pairs = {m: qr_pair(m) for m in ("full", "app_only", "partial")}

    def test_writers(self):
        for folder in ("65536", "private"):
            ssh, browser = [(PI/folder/f).read_bytes() for f in ("receipt", "browser")]
            self.assertNotEqual(sha(ssh), sha(browser))
            self.assertEqual(parse_receipt(ssh), parse_receipt(browser))
            self.assertEqual(parse_receipt(ssh)["issue_url"] is None, folder == "private")
            self.assertEqual(parse_receipt(ssh)["encrypted_sha256"], sha((PI/folder/"bundle").read_bytes()))

    def test_pi_reference_boundaries(self):
        original = parse_receipt((PI/"65536/receipt").read_bytes())
        for key, high in [("archive_size", 64*M), ("encrypted_size", 128*M)]:
            self.assertEqual(parse_receipt(json.dumps(dict(original, **{key: high})).encode())[key], high)
            with self.assertRaises(InspectionError):
                parse_receipt(json.dumps(dict(original, **{key: high+1})).encode())
        lexical = dict(original, created_at_utc="2026-02-30T00:00:00Z")
        self.assertEqual(parse_receipt(json.dumps(lexical).encode()), lexical)

    def test_strict_receipts(self):
        for parse, raw in [(parse_receipt, (PI/"65536/receipt").read_bytes()),
                           (proposed, self.pairs["full"][2])]:
            r = parse(raw)
            self.assertEqual(r, parse(raw.ljust(16384)))
            invalid = [raw.ljust(16385), raw[:-3], b'[]', b'\xff', b'{}',
                       b'{"schema_ver\\u0073ion":1,' + raw[1:]]
            for key, value in dict(project_id="other", schema_version=2, extra=True,
                                   encrypted_filename="../file", archive_size=False,
                                   encrypted_sha256="A"*64, encrypted_size=0).items():
                invalid.append(json.dumps(dict(r, **{key: value})).encode())
            for bad in invalid:
                with self.subTest(parser=parse.__name__, example=sha(bad)[:8]):
                    with self.assertRaises((InspectionError, ValueError)) as failure:
                        parse(bad)
                    if parse == parse_receipt:
                        self.assertEqual(failure.exception.status, InspectionStatus.invalid_receipt)

    def test_native_zip_modes(self):
        for mode, (raw, cipher, receipt) in self.pairs.items():
            with zipfile.ZipFile(io.BytesIO(raw)) as archive:
                self.assertIsNone(archive.testzip())
                self.assertTrue(archive.read(mode + "/support-summary.txt"))
                m = strict_json(archive.read(mode + "/support-bundle-manifest.json"))
                self.assertEqual((m["schema_version"], m["bundle_mode"]), (1, mode))
                self.assertEqual(m["runtime_export"]["attempted"], mode != "app_only")
                self.assertEqual(m["runtime_export"]["succeeded"], mode == "full")
                self.assertEqual(m["app_version"], proposed(receipt)["app_version"])
                self.assertTrue(m["app_enrichment_succeeded"])
                self.assertFalse(m["selected_configuration"]["selected"])
                self.assertEqual(m["selected_configuration"]["status"], "unavailable")
                self.assertNotIn("bundle_path", m["selected_configuration"])
                runtime = next(a for a in m["artifacts"] if a["logical_name"] == "runtime_bundle_summary")
                self.assertEqual(runtime["status"], {"full": "included", "app_only": "skipped",
                                                     "partial": "unavailable"}[mode])
                self.assertTrue(any(a["logical_name"] == "support_summary" for a in m["artifacts"]))
            r = proposed(receipt)
            for field, data in [("archive", raw), ("encrypted", cipher)]:
                self.assertEqual((r[field+"_size"], r[field+"_sha256"]), (len(data), sha(data)))
            print(mode, len(raw), sha(raw), len(cipher), sha(cipher))

    def test_manifest_cases(self):
        expected = {"full": (True, True), "app_only": (False, False), "partial": (True, False)}

        def outcome(manifest):
            if type(manifest["schema_version"]) is not int or manifest["schema_version"] != 1:
                return "unsupported"
            mode = manifest["bundle_mode"]
            if mode not in expected:
                return "unsupported"
            export = manifest["runtime_export"]
            flags = export["attempted"], export["succeeded"]
            if any(type(flag) is not bool for flag in flags) or flags != expected[mode]:
                return "quarantine"
            return mode

        for name, (raw, _, _) in self.pairs.items():
            with zipfile.ZipFile(io.BytesIO(raw)) as archive:
                manifest = strict_json(archive.read(name + "/support-bundle-manifest.json"))
            self.assertEqual(outcome(manifest), name)
            self.assertEqual(outcome(dict(manifest, bundle_mode="unknown")), "unsupported")
            self.assertEqual(outcome(dict(manifest, schema_version=2)), "unsupported")
            invalid = dict(manifest, runtime_export=dict(attempted=False, succeeded=True))
            self.assertEqual(outcome(invalid), "quarantine")

    def test_qr_rejections(self):
        r = proposed(self.pairs["partial"][2])
        for key, value in [("bundle_encryption_key_id", "wsprrypi-bundle-2026-01"),
                           ("schema_version", True), ("case_id", "IIII-AAAA-AAAA"),
                           ("archive_format", "tar"), ("encrypted_size", 50*M+1),
                           ("created_at_utc", "2026-02-30T00:00:00Z")]:
            with self.assertRaises(ValueError):
                proposed(json.dumps(dict(r, **{key: value})).encode())

    def test_accounting(self):
        _, cipher, raw = self.pairs["full"]
        d = declaration(raw, cipher)
        next_job = replace(d, submission="2"*32)
        for capacity in (None, float("nan"), float("inf"), "unknown", d.size+d.receipt_size-1):
            with self.assertRaises(ValueError):
                Coordinator(capacity).admit(d)
        c = Coordinator(d.size+d.receipt_size)
        c.admit(d)
        c.admit(d)
        self.assertEqual(len(c.jobs), 1)
        with self.assertRaises(ValueError):
            c.admit(replace(d, key="wrong"))
        for state in ("reserved", "uncertain", "abandoned"):
            if state != "reserved":
                c.transition(d, state)
            with self.subTest(state=state), self.assertRaisesRegex(ValueError, "^capacity$"):
                c.admit(next_job)
        with self.assertRaisesRegex(ValueError, "^unconfirmed$"):
            c.confirm_absence(d, reconciled=False)
        with self.assertRaisesRegex(ValueError, "^capacity$"):
            c.admit(next_job)
        c.confirm_absence(d, reconciled=True)
        with self.assertRaisesRegex(ValueError, "^expired$"):
            c.admit(d)
        for bad in [replace(next_job, size=-1), replace(next_job, size=True),
                    replace(next_job, receipt_size=16385), replace(next_job, project="other")]:
            with self.assertRaises(ValueError):
                Coordinator(100*M).admit(bad)
        c.admit(next_job)
        fresh = replace(d, submission="3"*32)
        for state in ("pending", "quarantine"):
            c.transition(next_job, state)
            with self.subTest(state=state), self.assertRaisesRegex(ValueError, "^capacity$"):
                c.admit(fresh)

    def test_trusted_pair(self):
        _, cipher, raw = self.pairs["full"]
        d = declaration(raw, cipher)
        check_bytes(d, raw, cipher)
        storage = Storage(d.namespace)
        path = d.destination + d.filename
        file = storage.put(path, cipher)
        self.assertEqual(storage.read(path, file.file_id, file.revision), cipher)
        with self.assertRaises(FileExistsError):
            storage.put(path, cipher)
        _, another, receipt = self.pairs["partial"]
        storage.files[path] = Object(file.file_id, 2, another)
        with self.assertRaises(ValueError):
            storage.read(path, file.file_id, file.revision)
        for a, b in [(receipt, another), (raw+b" ", cipher), (raw, cipher[:-1]),
                     (raw, cipher+b"x"), (raw, cipher[:-1]+bytes([cipher[-1]^1]))]:
            with self.assertRaises(ValueError):
                check_bytes(d, a, b)

    def test_completion(self):
        _, cipher, raw = self.pairs["full"]
        d = declaration(raw, cipher)
        storage = Storage(d.namespace)
        path = d.destination + d.filename
        self.assertEqual(d.destination, f"/Incoming/{d.submission}/")
        pi = replace(d, project="wsprrypi")
        self.assertEqual(pi.namespace, "2baecd8ad1b74b62d96215d292688b73b5086b75c144de8e09e64db052c6f50a")
        self.assertEqual(pi.destination, d.destination)
        self.assertNotEqual(pi.namespace, d.namespace)
        receipt_path = path + ".receipt.json"
        file = storage.put(path, cipher)
        meta = storage.put(receipt_path, raw)
        done = Completion(d, (path, file.file_id, 1), (receipt_path, meta.file_id, 1), "committed")
        self.assertEqual(retrieve(storage, done, d, proposed), "transport_verified")
        for namespace in (pi.namespace, "offline-app-v2:qrssmac:qualification", "intake"):
            other = Storage(namespace)
            other.put(path, cipher)
            other.put(receipt_path, raw)
            with self.assertRaisesRegex(ValueError, "^namespace_mismatch$"):
                retrieve(other, done, d, proposed)
        for root in ("/Support Bundle Intake/", "/Project Support/QRSSMac/", "/_Qualification/", "/Apps/"):
            for role in ("ciphertext_ref", "receipt_ref"):
                target, identity, revision = getattr(done, role)
                wrong = (root + target.lstrip("/"), identity, revision)
                with self.assertRaisesRegex(ValueError, "^destination_mismatch$"):
                    retrieve(storage, replace(done, **{role: wrong}), d, proposed)
        for state in ("pending", "uncertain", "rejected", "expired", None):
            with self.assertRaisesRegex(ValueError, "incomplete"):
                retrieve(storage, replace(done, state=state), d, proposed)
        for bad in [replace(done, declaration=replace(d, project="wsprrypi")),
                    replace(done, ciphertext_ref=(path, file.file_id, 2)),
                    replace(done, receipt_ref=(receipt_path, file.file_id, 1)),
                    replace(done, receipt_ref=done.ciphertext_ref)]:
            with self.assertRaises(ValueError):
                retrieve(storage, bad, d, proposed)
        for changes in [dict(key="wrong"), dict(artifact="a"*32), dict(case="wrong"),
                        dict(digest="0"*64), dict(content_hash="0"*64), dict(receipt_hash="0"*64)]:
            bad = replace(d, **changes)
            with self.assertRaises(ValueError):
                retrieve(storage, replace(done, declaration=bad), bad, proposed)

    def test_boundaries(self):
        self.assertEqual(len(set(SIZES)), 18)
        for size in SIZES:
            fingerprints = set()
            for compressible in (True, False):
                count = 0
                digest = hashlib.sha256()
                for block in blocks(size, compressible):
                    count += len(block)
                    digest.update(block)
                self.assertEqual(count, size)
                fingerprints.add(digest.digest())
            self.assertEqual(len(fingerprints), 2 if size else 1)

    def test_traversal_samples(self):
        z, t = unsafe_pair()
        with zipfile.ZipFile(io.BytesIO(z)) as archive:
            self.assertIn("..", archive.namelist()[0].split("/"))
        with tarfile.open(fileobj=io.BytesIO(t)) as archive:
            self.assertIsNone(safe_member_name(archive.next().name))


if __name__ == "__main__":
    unittest.main(verbosity=2)
