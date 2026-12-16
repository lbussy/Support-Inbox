"""Gate E3 operator. No CLI, credential store, implicit network, or ambient authentication."""
import base64
import hashlib
import json
import re
import secrets
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

NAME = "wsprrypi-support-qualification"
CLASS = "QualificationControl"
ROOT = Path(__file__).resolve().parent
MANIFEST = "6029a015d3dc1f7b63e21ab55f359947d76f05735237b3a09e63a706709376d6"
LIMITS = {"baseline": (12, 512), "token": (35, 688), "deploy": (15, 1024),
          "probe": (9, 144), "observe": (14, 512), "close": (25, 1216)}


class Hold(Exception):
    """Do not propagate provider text or live values."""


def require(condition):
    if not condition:
        raise Hold()


def encode(value):
    return json.dumps(value, separators=(",", ":"), allow_nan=False).encode()


def frozen():
    module = (ROOT / "src/gate-e.mjs").read_bytes()
    template = (ROOT / "gate-e.template.json").read_bytes()
    inputs = [["src/gate-e.mjs", hashlib.sha256(module).hexdigest()],
              ["wrangler.json", hashlib.sha256(template).hexdigest()]]
    require(hashlib.sha256(encode(inputs)).hexdigest() == MANIFEST)
    return module, json.loads(template)


class Budget:
    """Shared with dashboard supervisor. Charge the full bound even on timeout."""
    def __init__(self):
        self.used = {row: (0, 0) for row in LIMITS}

    def dashboard(self, row):
        require(row in {"baseline", "token", "observe", "close"})
        calls, size = self.used[row]
        require(calls < LIMITS[row][0])
        self.used[row] = (calls + 1, size)

    def reserve(self, row, bound):
        calls, size = self.used[row]
        maximum, kib = LIMITS[row]
        require(type(bound) is int and 0 < bound <= kib * 1024 - size and calls < maximum)
        self.used[row] = (calls + 1, size + bound)


def route(enabled):
    return {"enabled": enabled, "previews_enabled": False}


class MetadataHold(Hold):
    """Only locally defined check names may cross the reporting boundary."""


def check(condition, code):
    if not condition:
        raise MetadataHold(code)


def unique_fields(pairs):
    result = {}
    for key, value in pairs:
        check(key not in result, "api.duplicate_key")
        result[key] = value
    return result


def verify_ingress(worker, identity, origin, enabled):
    check(type(worker) is dict, "worker.shape")
    check(worker.get("id") == identity, "worker.id")
    check(worker.get("name") == NAME, "worker.name")
    sub = worker.get("subdomain")
    check(type(sub) is dict, "subdomain.shape")
    check(sub.get("enabled") is enabled, "subdomain.enabled")
    check(sub.get("previews_enabled") is False, "subdomain.preview")
    check(sub.get("url") == origin, "subdomain.origin")
    refs = worker.get("references")
    check(type(refs) is dict, "references.shape")
    check(refs.get("domains", []) == [], "references.domains")
    check(refs.get("routes", []) == [], "references.routes")
    known = {"domains", "routes", "durable_objects", "workers", "queues", "dispatch_namespace_outbounds"}
    check(not (refs.keys() - known), "references.unknown")


def verify_worker(worker, identity, origin, enabled):
    verify_ingress(worker, identity, origin, enabled)
    check(worker.get("logpush") is False, "logging.logpush")
    obs = worker.get("observability")
    check(type(obs) is dict and obs.get("enabled") is False, "logging.observability")
    for kind in ("logs", "traces"):
        section = obs.get(kind, {})
        check(type(section) is dict and section.get("enabled", False) is False, "logging." + kind)
    check(worker.get("tail_consumers", []) == [], "logging.tail")
    refs = worker["references"]
    for kind in ("dispatch_namespace_outbounds", "queues", "workers"):
        check(refs.get(kind, []) == [], "references." + kind)
    objects = refs.get("durable_objects", [])
    check(type(objects) is list and len(objects) <= 1, "references.object_count")
    if objects:
        ref = objects[0]
        check(type(ref) is dict and set(ref) == {"worker_id", "worker_name", "namespace_id", "namespace_name"},
              "references.object_shape")
        check(ref.get("worker_id") == identity and ref.get("worker_name") == NAME,
              "references.foreign_worker")
        check(ref.get("namespace_name") == NAME + "_" + CLASS, "references.namespace_name")
        check(isinstance(ref.get("namespace_id"), str) and re.fullmatch("[a-f0-9]{32}", ref["namespace_id"]),
              "references.namespace_id")
        return ref["namespace_id"]
    return None


def verify_bindings(settings, payload, reference, pinned):
    namespace = None
    check(type(settings) is dict and type(settings.get("bindings")) is list, "bindings.shape")
    actual = settings["bindings"]
    check(len(actual) == len(payload["bindings"]), "bindings.count")
    check(all(type(item) is dict for item in actual), "bindings.entry")
    for item in payload["bindings"]:
        matches = [b for b in actual if b.get("name") == item["name"]]
        check(len(matches) == 1, "bindings.names")
        binding = matches[0]
        check(binding.get("type") == item["type"], "bindings.type")
        if item["type"] == "plain_text":
            check(binding.get("text") == item["text"], "bindings.constant")
        elif item["name"] == "CONTROL":
            check(binding.get("class_name") == CLASS and binding.get("script_name") is None
                  and binding.get("environment") is None, "bindings.class")
            namespace = binding.get("namespace_id")
            check(isinstance(namespace, str) and re.fullmatch("[a-f0-9]{32}", namespace),
                  "bindings.namespace_id")
            check(reference in (None, namespace), "bindings.reference_mismatch")
            check(pinned in (None, namespace), "bindings.namespace_drift")
    check(namespace is not None, "bindings.control_missing")
    return namespace


def version_body(module, template, label, first, start, probe, stop):
    variables = {**template["vars"], "ACCOUNT_SUBDOMAIN": label,
                 "CAMPAIGN_START_MS": str(first * 1000), "START_MS": str((start + 1800) * 1000),
                 "END_MS": str((start + 2400) * 1000)}
    bindings = [dict(type="plain_text", name=k, text=v) for k, v in variables.items()]
    bindings.extend([dict(type="secret_text", name="PROBE_KEY", text=probe),
                     dict(type="secret_text", name="STOP_KEY", text=stop),
                     dict(type="durable_object_namespace", name="CONTROL", class_name=CLASS)])
    return dict(main_module=template["main"], compatibility_date=template["compatibility_date"],
                bindings=bindings, migrations=dict(new_tag="e1", new_sqlite_classes=[CLASS]),
                modules=[dict(name=template["main"], content_type="application/javascript+module",
                              content_base64=base64.b64encode(module).decode())])


def apply_window(payload, begin, end):
    times = {"START_MS": begin, "END_MS": end}
    for binding in payload["bindings"]:
        if binding["name"] in times:
            binding["text"] = str(times[binding["name"]] * 1000)


@dataclass(frozen=True)
class UsageGuard:
    """One UTC day. Never roll the baseline forward between observations."""
    baseline: int

    def allows(self, current, sent):
        # Reserve a full nine requests even if none have appeared yet.
        # Permit one run of delayed usage, never an extra run of probes.
        return (all(type(n) is int and n >= 0 for n in (self.baseline, current, sent))
                and sent <= 9 and max(self.baseline, current) + 9 <= 90000
                and current <= self.baseline + sent + 9)


def route_ready(supervisor, budget, host, elapsed, deadline, attempts):
    """Only the empty unauthenticated POST may repeat. No fixed sleep."""
    cutoff = min(elapsed() + 45, deadline - 96)
    for _ in range(5):
        check(elapsed() < cutoff, "readiness.deadline")
        check(supervisor.monitor(budget) is True, "readiness.monitor")
        before = elapsed()
        check(before + 12 <= cutoff, "readiness.deadline")
        budget.reserve("probe", 16384)
        status, cache, data = supervisor.request(host, "POST", "/probe", None, b"", 16384, 12)
        after = elapsed()
        require(type(status) is int and 100 <= status <= 599)
        attempts.append((status, len(data), cache == "no-store", after - before))
        check(after <= cutoff and after - before <= 12, "readiness.deadline")
        if status == 404 and data.strip() == b"error code: 1042":
            continue
        check(status == 403 and cache == "no-store" and data == b"", "readiness.response")
        return
    raise MetadataHold("readiness.exhausted")


def utc(seconds):
    return datetime.fromtimestamp(seconds, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


@dataclass(frozen=True, repr=False)
class Recovery:
    """Private first-run pins. Never infer permission from a nonempty account."""
    account: str
    origin: str
    first: int
    prior_start: int
    worker: str
    namespace: str
    version: str
    isolated_start: bool = False
    older_versions: tuple = ()
    immediate: bool = False
    prior_window: tuple = ()
    initialized: bool = False
    ledger_window: tuple = ()

    def validate(self, account, origin, first, start):
        check(type(self.older_versions) is tuple and len(self.older_versions) <= 11,
              "recovery.history")
        check(type(self.prior_start) is int and self.prior_start % 60 == 0
              and first <= self.prior_start < start, "recovery.window")
        prior_end = self.prior_start + 2400
        if self.ledger_window:
            check(self.initialized and self.prior_window and type(self.ledger_window) is tuple and
                  len(self.ledger_window) == 2 and all(type(t) is int for t in self.ledger_window)
                  and self.ledger_window[0] >= first and self.ledger_window[1] == self.ledger_window[0] + 600
                  and self.ledger_window[1] <= self.prior_window[0], "recovery.ledger_window")
        if self.initialized:
            check(self.immediate and self.prior_window and self.isolated_start, "recovery.initialized")
        if self.prior_window:
            check(self.immediate and type(self.prior_window) is tuple and len(self.prior_window) == 2
                  and all(type(x) is int for x in self.prior_window), "recovery.prior_window")
            prior_begin, prior_end = self.prior_window
            check(self.prior_start <= prior_begin < self.prior_start + 1800
                  and prior_end == prior_begin + 600, "recovery.prior_interval")
        if self.immediate:
            check(prior_end <= start or (self.isolated_start and self.prior_window and prior_end <= start + 1200),
                  "recovery.previous_window")
        check((account, origin, first) == (self.account, self.origin, self.first), "recovery.ticket")
        check(prior_end <= start + 1800, "recovery.window")
        check(prior_end <= start or self.isolated_start is True,
              "recovery.isolation_required")
        for value in (self.worker, self.namespace):
            check(isinstance(value, str) and re.fullmatch("[a-f0-9]{32}", value), "recovery.identity")
        for version in (self.version, *self.older_versions):
            check(isinstance(version, str) and re.fullmatch(
                "[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", version), "recovery.version")
        check(len(set((self.version, *self.older_versions))) == 1 + len(self.older_versions), "recovery.duplicate")


def execute(supervisor, account, label, origin, first, start, *, recovery=None):
    """One owner-approved run. Supervisor owns the clock, dashboard, and bounded transport."""
    report = {"result": "held", "route": "untouched", "credential": "untouched", "checks": []}
    budget = Budget()
    key = worker = namespace = None
    issuing = activating = False
    phase = "preflight"
    try:
        module, template = frozen()
        require(re.fullmatch("[0-9a-f]{32}", account))
        require(re.fullmatch("[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", label))
        require(origin == "https://" + NAME + "." + label + ".workers.dev")
        require(type(start) is int and type(first) is int and first <= start and start % 60 == 0)
        require(utc(start) >= '2026-12-16T00:46:00Z' and start + 3600 <= first + 28 * 86400)
        require(utc(start + 3600) < "2027-01-11" and start % 86400 <= 82800)
        root = "/client/v4/accounts/" + account + "/"
        previous = start

        def elapsed():
            nonlocal previous
            now = supervisor.now()
            require(previous <= now < start + 3600)
            previous = now
            return now - start

        def api(row, method, path, payload=None):
            if row != "close":
                require(elapsed() + 12 < {"token": 1200, "deploy": 2400}[row])
            bound = 48 * 1024
            body = b"" if payload is None else encode(payload)
            require(len(body) < 24576)
            budget.reserve(row, bound)
            status, _, data = supervisor.request("api.cloudflare.com", method, root + path,
                                                 key, body, bound, 12)
            require(status in (200, 201) and len(data) < 32768)
            try:
                reply = json.loads(data, object_pairs_hook=unique_fields)
            except (ValueError, RecursionError):
                raise MetadataHold("api.json") from None
            check(type(reply) is dict and reply.get("success") is True and not reply.get("errors")
                  and "result" in reply, "api.envelope")
            return reply["result"]

        require(elapsed() < 1200)
        if recovery is not None:
            require(type(recovery) is Recovery)
            recovery.validate(account, origin, first, start)
        require(supervisor.preflight(budget, account, origin, first, start) is True)
        if recovery is not None:
            check(supervisor.approve_recovery(budget, recovery, start) is True, "recovery.approval")
            if recovery.isolated_start:
                evidence = supervisor.isolation()
                check(all(evidence.get(k) is True for k in ("revoked", "urls_off", "initialized" if recovery.initialized else "unused")),
                      "recovery.isolation")
        require(elapsed() + 12 < 1200 and budget.used["close"] == (0, 0))
        require(budget.used["token"] == (0, 0))
        phase = "credential"
        issuing = True
        key = supervisor.issue(budget, account, utc(start), utc(start + 3300))
        require(re.fullmatch("cfat_[A-Za-z0-9_-]{30,200}", key))
        token = api("token", "GET", "tokens/verify")
        require(token["status"] == "active" and token["expires_on"] == utc(start + 3300))
        require(api("token", "GET", "workers/subdomain")["subdomain"] == label)
        collection = "workers/workers"

        def inspect(expected, versions):
            nonlocal namespace
            reference = verify_worker(api("deploy", "GET", worker), identity, origin, False)
            if recovery is not None:
                check(reference == recovery.namespace, "recovery.reference")
            base = "workers/scripts/" + NAME
            listing = base + "/deployments?per_page=20"
            for attempt in range(4):
                result = api("deploy", "GET", listing)
                deployments = result.get("deployments") if type(result) is dict else None
                check(type(deployments) is list, "deployment.shape")
                # Record only comparison results, never provider identifiers.
                def matches(targets):
                    return len(deployments) == len(targets) and all(
                        type(entry) is dict and entry.get("versions") ==
                        [{"version_id": target, "percentage": 100}]
                        for entry, target in zip(deployments, targets))
                previous_snapshot = bool(phase == "staging" and recovery and matches(versions[1:]))
                report.setdefault("history", []).append({
                    "phase": phase, "expected": len(versions), "received": len(deployments),
                    "match": matches(versions), "previous": previous_snapshot,
                })
                # Only an exact, previously verified snapshot may be stale.
                if not previous_snapshot:
                    break
            check(len(deployments) == len(versions), "deployment.count")
            check(matches(versions), "deployment.version")
            settings = api("deploy", "GET", base + "/settings")
            namespace = verify_bindings(settings, expected, reference, namespace)

        if recovery is None:
            require(api("token", "GET", "workers/scripts") == [])
            require(elapsed() < 1200)
            phase = "create"
            report["route"] = "inventory required"
            created = api("deploy", "POST", collection, dict(name=NAME, subdomain=route(False),
                          observability={"enabled": False}, logpush=False))
            identity = created["id"]
            require(re.fullmatch("[a-f0-9]{32}", identity))
            check(verify_worker(created, identity, origin, False) is None, "create.existing_reference")
            worker = collection + "/" + identity
            report["route"] = "disabled"
        else:
            phase = "recovery"
            identity, namespace = recovery.worker, recovery.namespace
            worker = collection + "/" + identity
            prior = version_body(module, template, label, first, recovery.prior_start, "", "")
            if recovery.prior_window:
                apply_window(prior, *recovery.prior_window)
            if recovery.ledger_window:
                prior["bindings"].append(dict(type="plain_text", name="LEDGER_START_MS",
                                               text=str(recovery.ledger_window[0] * 1000)))
            inspect(prior, [recovery.version, *recovery.older_versions])
            require(elapsed() < 1200)
        phase = "version"
        if recovery is not None and recovery.prior_window:
            check(start + elapsed() >= recovery.prior_window[1], "recovery.access_overlap")
        report["route"] = "unknown"
        probe, stop, wrong = (secrets.token_hex(32) for _ in range(3))
        require(len({probe, stop, wrong}) == 3)
        payload = version_body(module, template, label, first, start, probe, stop)
        if recovery is not None:
            del payload["migrations"]
        immediate = recovery is not None and recovery.immediate
        begin = int(elapsed()) if immediate else 1800
        deadline = begin + 600
        if immediate:
            apply_window(payload, start + begin, start + deadline)
            if recovery.initialized:
                payload["bindings"].append(dict(type="plain_text", name="LEDGER_START_MS",
                                                 text=str((recovery.ledger_window or recovery.prior_window)[0] * 1000)))
            report["window"] = (start + begin, start + deadline)
        require(elapsed() + 12 < 1800)
        version = api("deploy", "POST", worker + "/versions?deploy=true", payload)["id"]
        require(re.fullmatch("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", version))
        report["version"] = version

        versions = [version]
        if recovery is not None:
            check(version not in (recovery.version, *recovery.older_versions), "recovery.unchanged")
            versions.extend((recovery.version, *recovery.older_versions))
        phase = "staging"
        inspect(payload, versions)
        require(elapsed() < 1800)
        if not immediate:
            supervisor.wait_until(start + 1800)
        phase = "activation"
        require(begin <= elapsed() < deadline - 120)
        inspect(payload, versions)
        require(supervisor.monitor(budget) is True and begin <= elapsed() < deadline - 100)
        require(budget.used["close"] == (0, 0))
        activating = True
        report["route"] = "unknown"
        api("deploy", "PATCH", worker, {"subdomain": route(True)})
        reference = verify_worker(api("deploy", "GET", worker), identity, origin, True)
        check(reference == namespace or (recovery is None and reference is None), "activation.namespace_drift")
        if immediate:
            phase = "readiness"
            report["readiness"] = []
            route_ready(supervisor, budget, origin[8:], elapsed, deadline, report["readiness"])
        phase = "checks"
        cases = [("probe", wrong, 403, None), ("probe", probe, 200, "control-only"),
                 ("stop", stop, 200, "stopped"), ("probe", probe, 403, None)]
        for index, (op, bearer, expected, state) in enumerate(cases):
            # Reuse only unspent readiness slots. Never replay a quota-consuming probe.
            cutoff = min(deadline - (4 - index) * 12, elapsed() + 45)
            while True:
                require(supervisor.monitor(budget) is True)
                before = elapsed()
                require(before + 12 < cutoff)
                budget.reserve("probe", 16384)
                status, cache, data = supervisor.request(origin[8:], "POST", "/" + op,
                                                          bearer, b"", 16384, 12)
                duration = elapsed() - before
                require(type(status) is int and 100 <= status <= 599)
                report["checks"].append((op, status, duration))
                if not (immediate and index in (0, 2, 3) and status == 404 and
                        data.strip() == b"error code: 1042" and duration <= 12 and
                        budget.used["probe"][0] + 4 - index <= LIMITS["probe"][0]):
                    break
            if expected == 403:
                evidence = getattr(supervisor, "edge_evidence", [])
                check(not evidence or "stage" not in evidence[-1], "checks.diagnostic_denial")
            require(duration <= 12 and status == expected and cache == "no-store")
            require(data == (b"" if state is None else encode({"state": state})))
        report["result"] = "controls passed"
    except MetadataHold as error:
        report["failure"] = phase
        report["check"] = error.args[0]
    except BaseException:
        report["failure"] = phase
    finally:
        if isinstance(supervisor, SupervisedHTTPS):
            report["edge_connections"] = supervisor.edge_connections
            try:
                supervisor.close_edge()
            except BaseException:
                # Local teardown must never skip independent management shutdown.
                report["socket_close"] = "uncertain"
                report["result"] = "review required"
        if activating:
            try:
                api("close", "PATCH", worker, {"subdomain": route(False)})
            except BaseException:
                report["disable_response"] = "uncertain"
                report["result"] = "review required"
        if worker:
            try:
                current = api("close", "GET", worker)
                verify_ingress(current, identity, origin, False)
                report["route"] = "disabled"
                try:
                    ref = verify_worker(current, identity, origin, False)
                    check(ref == namespace or (recovery is None and ref is None), "closure.namespace_drift")
                except MetadataHold as error:
                    report["closure_check"] = error.args[0]
                    report["result"] = "review required"
            except MetadataHold as error:
                report["closure_check"] = error.args[0]
                report["route"] = "unknown"
            except BaseException:
                report["route"] = "unknown"
        if report["route"] in ("unknown", "inventory required"):
            try:
                if supervisor.reconcile(budget, account, NAME, worker) is True:
                    report["route"] = "dashboard contained"
            except BaseException:
                pass
        if issuing:
            report["credential"] = "verify urgently"
            try:
                if supervisor.revoke_and_confirm(budget) is True:
                    report["credential"] = "revoked"
            except BaseException:
                pass
            key = None
            try:
                require(supervisor.monitor(budget) is True and elapsed() <= 3000)
                require(report["credential"] == "revoked" and report["route"] == "disabled")
            except BaseException:
                report["result"] = "containment or evidence review required"
        report["edge_evidence"] = getattr(supervisor, "edge_evidence", [])
        report["reserved"] = budget.used
        report["observed_http_bytes"] = getattr(supervisor, 'http_bytes', None)
    return report

# Transport for a separately supervised run. No browser automation or implicit execution.
class SupervisedHTTPS:
    """Use in a dedicated main thread. Supply the ticket dashboard callbacks separately."""

    def __init__(self, approved_origin):
        require(re.fullmatch(r"https://wsprrypi-support-qualification\.[a-z0-9-]{1,63}\.workers\.dev",
                             approved_origin))
        self.host = approved_origin[8:]
        self.http_bytes = 0
        self.edge_evidence = []
        self.edge_socket = None
        self.edge_connections = 0

    def close_edge(self):
        sock, self.edge_socket = self.edge_socket, None
        if sock is not None:
            sock.close()

    def request(self, host, method, path, bearer, body, bound, timeout):
        import http.client
        import io
        import signal
        import time

        require(timeout == 12 and not signal.getitimer(signal.ITIMER_REAL)[0])
        require(bound in (16384, 49152))
        if host == self.host:
            require(method == "POST" and path in ("/probe", "/stop") and not body)
            require((bearer is None and path == "/probe") or
                    (isinstance(bearer, str) and re.fullmatch("[a-f0-9]{64}", bearer)))
        else:
            require(host == "api.cloudflare.com" and method in ("GET", "POST", "PATCH"))
            require(re.fullmatch(r"/client/v4/accounts/[a-f0-9]{32}/[a-z0-9/?=-]+",
                                 path.removesuffix("?per_page=20") if method == "GET" else path))
            require(re.fullmatch("cfat_[A-Za-z0-9_-]{30,200}", bearer))

        def timed_out(*_):
            raise Hold()

        old = signal.signal(signal.SIGALRM, timed_out)
        started = time.monotonic()
        try:
            signal.setitimer(signal.ITIMER_REAL, timeout)
            edge = host == self.host
            owner = self
            remaining = bound

            def charge(size):
                nonlocal remaining
                remaining -= size
                require(remaining > 0)
                owner.http_bytes += size

            class MeteredHTTPS(http.client.HTTPSConnection):
                # Delegate framing, TLS, and connection management to the standard
                # client. The meter belongs to the current exchange, not the socket.
                def send(self, data):
                    self.charge(len(data))
                    super().send(data)

            if edge and self.edge_socket is not None:
                client = self.edge_socket
            else:
                client = MeteredHTTPS(host, timeout=timeout)
                if edge:
                    self.edge_socket = client
            client.charge = charge
            if edge and client.sock is None:
                self.edge_connections += 1

            class LimitedReader(io.RawIOBase):
                def readable(self):
                    return True

                def readinto(self, buf):
                    block = self.tls.recv(min(len(buf), remaining))
                    require(len(block) <= len(buf))
                    charge(len(block))
                    buf[:len(block)] = block
                    return len(block)

            class Message:
                def __init__(self, tls):
                    self.tls = tls

                def makefile(self, mode):
                    reader = LimitedReader()
                    reader.tls = self.tls
                    return io.BufferedReader(reader, 4096)

            def response_for(tls, **kwargs):
                return http.client.HTTPResponse(Message(tls), **kwargs)

            client.response_class = response_for
            headers = {}
            if bearer is not None:
                headers["Authorization"] = "Bearer " + bearer
            if body:
                headers["Content-Type"] = "application/json"
            client.request(method, path, body=body or None, headers=headers)
            response = client.getresponse()
            lengths = response.headers.get_all("Content-Length", [])
            transfer = response.headers.get_all("Transfer-Encoding", [])
            require((transfer == ["chunked"] and not lengths) or
                    (not transfer and len(lengths) == 1 and re.fullmatch("[0-9]{1,5}", lengths[0])
                     and int(lengths[0]) < bound))
            require(not response.headers.defects and not response.headers.get("Content-Encoding"))
            require(len(response.headers.get_all("Cache-Control", [])) <= 1)
            data = response.read()
            require(remaining > 0)
            if edge and response.status == 404:
                self.close_edge()
            require(time.monotonic() - started <= timeout)
            if host == self.host:
                code = re.fullmatch(rb"error code: ([0-9]{4})", data.strip())
                stages = response.headers.get_all("X-Gate-Stage", [])
                stage = None
                if stages:
                    require(response.status == 403 and bearer and len(stages) == 1 and
                            stages[0] in ("edge-framing", "object-framing", "window-mismatch", "dispatch", "storage"))
                    stage = stages[0]
                self.edge_evidence.append({
                    **({"stage": stage} if stage else {}),
                    "status": response.status, "bytes": len(data),
                    "ray_present": bool(response.headers.get("CF-Ray")),
                    "cloudflare_server": response.headers.get("Server", "").lower() == "cloudflare",
                    "error_number": int(code.group(1)) if code else None,
                })
            return response.status, response.headers.get("Cache-Control"), data
        except BaseException:
            if host == self.host:
                self.close_edge()
            raise
        finally:
            signal.setitimer(signal.ITIMER_REAL, 0)
            signal.signal(signal.SIGALRM, old)
            if host != self.host and "client" in locals():
                client.close()


class DashboardRun(SupervisedHTTPS):
    """One private session. The trusted dashboard operator supplies bounded actions."""

    def __init__(self, approved_origin, dashboard):
        super().__init__(approved_origin)
        self.dashboard = dashboard
        self.started = False
        self.issued = False

    @staticmethod
    def now():
        import time
        return time.time()

    def wait_until(self, when):
        import time
        delay = when - self.now()
        require(0 <= delay <= 1800)
        time.sleep(delay)

    def preflight(self, budget, account, origin, first, start):
        require(not self.started and origin == "https://" + self.host)
        self.started = True
        self.start = start
        # Every dashboard action consumes one action slot only. A passive read of
        # already rendered state is accounted for by the originating action.
        evidence = self.actions(budget, "baseline", self.dashboard.baseline(account, origin, first, start))
        required = ("identity", "prior_expiry", "budget_meter", "headroom", "recovery",
                    "isolated", "usage_monitor", "owner_ticket", "functional_evidence")
        return all(evidence[k] is True for k in required)

    def actions(self, budget, row, steps):
        value = None
        for action in steps:
            if row != "close":
                until = 1200 if row in ("baseline", "token") else 3000
                require(0 <= self.now() - self.start < until - 12)
            if row == "token":
                calls, size = budget.used[row]
                require(calls < LIMITS[row][0] - 3 and size <= (LIMITS[row][1] - 3 * 48) * 1024)
            budget.dashboard(row)
            value = action()
        return value

    def approve_recovery(self, budget, recovery, start):
        return self.actions(budget, "baseline", self.dashboard.approve_recovery(recovery, start))

    def issue(self, budget, account, start, end):
        require(self.started and not self.issued)
        self.issued = True
        return self.actions(budget, "token", self.dashboard.token(account, start, end))

    def monitor(self, budget):
        return self.actions(budget, "observe", self.dashboard.usage())

    def reconcile(self, budget, account, name, worker):
        return self.actions(budget, "close", self.dashboard.contain(account, name, worker))

    def revoke_and_confirm(self, budget):
        require(self.issued)
        return self.actions(budget, "close", self.dashboard.revoke_current())
