"""In-memory contract doubles. No credentials, HTTP clients, or production endpoints."""
from dataclasses import dataclass
from generate import sha, provider_hash


@dataclass(frozen=True)
class Object:
    file_id: str
    revision: int
    data: bytes


class Storage:
    def __init__(self, namespace):
        self.namespace = namespace
        self.files = {}

    def put(self, path, data):
        if path in self.files:
            raise FileExistsError(path)
        self.files[path] = Object(str(len(self.files) + 1), 1, bytes(data))
        return self.files[path]

    def read(self, path, file_id, revision):
        obj = self.files[path]
        if (obj.file_id, obj.revision) != (file_id, revision):
            raise ValueError("stale_revision")
        return obj.data


@dataclass(frozen=True)
class Declaration:
    project: str
    submission: str
    artifact: str
    case: str
    key: str
    filename: str
    authorized_at: str
    size: int
    digest: str
    receipt_size: int
    receipt_digest: str
    content_hash: str
    receipt_hash: str

    @property
    def namespace(self):
        fields = ("app-folder-v2", self.project, "intake", "sample-" + self.project,
                  "offline", "sample-folder-" + self.project)
        return sha("\0".join(fields).encode("ascii"))

    @property
    def destination(self):
        return f"/Incoming/{self.submission}/"


class Coordinator:
    """Single-threaded accounting oracle. No provider session implementation."""
    def __init__(self, capacity):
        self.capacity = capacity
        self.jobs = {}
        self.retired = set()

    def admit(self, record):
        identity = record.project, record.submission
        if identity in self.retired:
            raise ValueError("expired")
        limits = {"wsprrypi": 25*1024**2, "qrssmac": 50*1024**2}
        if (type(record.size) is not int or not 0 < record.size <= limits.get(record.project, 0)
                or type(record.receipt_size) is not int or not 0 < record.receipt_size <= 16384):
            raise ValueError("size")
        if identity in self.jobs:
            if self.jobs[identity][0] != record:
                raise ValueError("conflict")
            return
        charged = sum(r.size + r.receipt_size for r, _ in self.jobs.values())
        if type(self.capacity) is not int or charged + record.size + record.receipt_size > self.capacity:
            raise ValueError("capacity")
        self.jobs[identity] = record, "reserved"

    def transition(self, record, target):
        identity = record.project, record.submission
        bound, current = self.jobs[identity]
        allowed = {"reserved": {"uncertain", "pending"}, "uncertain": {"pending", "abandoned"},
                   "pending": {"quarantine"}, "quarantine": set(), "abandoned": set()}
        if bound != record or target not in allowed[current]:
            raise ValueError("conflict")
        self.jobs[identity] = record, target

    def confirm_absence(self, record, *, reconciled):
        identity = record.project, record.submission
        if reconciled is not True or self.jobs[identity] != (record, "abandoned"):
            raise ValueError("unconfirmed")
        self.retired.add(identity)
        del self.jobs[identity]


def check_bytes(record, receipt, ciphertext):
    if (len(receipt), sha(receipt), provider_hash(receipt)) != (
            record.receipt_size, record.receipt_digest, record.receipt_hash):
        raise ValueError("receipt_mismatch")
    if (len(ciphertext), sha(ciphertext), provider_hash(ciphertext)) != (
            record.size, record.digest, record.content_hash):
        raise ValueError("ciphertext_mismatch")

@dataclass(frozen=True)
class Completion:
    declaration: Declaration
    ciphertext_ref: tuple
    receipt_ref: tuple
    state: str


def retrieve(service, completion, expected, parser):
    """Compare two revisions against the independent expected admission."""
    if completion.state != "committed":
        raise ValueError("incomplete")
    if service.namespace != expected.namespace:
        raise ValueError("namespace_mismatch")
    if completion.declaration != expected:
        raise ValueError("declaration_mismatch")
    for ref, name in [(completion.ciphertext_ref, expected.filename),
                      (completion.receipt_ref, expected.filename + ".receipt.json")]:
        if ref[0] != expected.destination + name:
            raise ValueError("destination_mismatch")
    raw = service.read(*completion.receipt_ref)
    if len(raw) != expected.receipt_size or sha(raw) != expected.receipt_digest:
        raise ValueError("receipt_mismatch")
    obj = parser(raw)
    if (obj["project_id"], obj["artifact_id"], obj["case_id"],
        obj["bundle_encryption_key_id"], obj["encrypted_filename"],
        obj["encrypted_size"], obj["encrypted_sha256"]) != (
            expected.project, expected.artifact, expected.case, expected.key,
            expected.filename, expected.size, expected.digest):
        raise ValueError("binding")
    check_bytes(expected, raw, service.read(*completion.ciphertext_ref))
    return "transport_verified"
