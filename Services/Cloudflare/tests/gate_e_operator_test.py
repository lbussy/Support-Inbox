import copy
import json
import sys
import unittest
from unittest.mock import MagicMock
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import gate_e_operator as op

START = 1797386400
ACCOUNT = '1' * 32
LABEL = 'offline-test'
HOST = op.NAME + '.' + LABEL + '.workers.dev'
ARGS = (ACCOUNT, LABEL, 'https://' + HOST, START - 86400, START)
VERSION = 'ffff1111-1111-1111-1111-111111111111'
KEY = 'cfat_' + 'X' * 40


class Fake:
    def __init__(self, fault=''):
        self.fault = fault
        self.time = START
        self.calls = []
        self.keys = []
        self.revoked = self.reconciled = self.issued = False
        self.worker = dict(id='a' * 32, name=op.NAME, logpush=False, observability=dict(enabled=False),
                           references={}, subdomain=dict(url=ARGS[2], **op.route(False)))

    def now(self):
        return self.time

    def preflight(self, budget, *args):
        if self.fault == 'budget':
            budget.reserve('token', 768 * 1024)
        return self.fault != 'preflight'

    def issue(self, budget, account, start, end):
        budget.dashboard("token")
        self.issued = True
        if self.fault == "lost_issue":
            raise TimeoutError(KEY)
        self.end = end
        return KEY

    def wait_until(self, t):
        self.time = t + (590 if self.fault == 'late' else 0)

    def monitor(self, budget):
        budget.dashboard("observe")
        return self.fault != 'usage'

    def reconcile(self, budget, *args):
        self.reconciled = True
        return False

    def revoke_and_confirm(self, budget):
        self.revoked = True
        return self.fault != 'revoke'

    def request(self, host, method, path, bearer, body, bound, timeout):
        self.calls.append((method, path))
        if self.fault == len(self.calls):
            raise TimeoutError(KEY)
        if host != 'api.cloudflare.com':
            if bearer is None:
                if method != "POST" or path != "/probe" or body or host != HOST:
                    raise AssertionError
                self.attempts = getattr(self, "attempts", 0) + 1
                if self.fault == "stall":
                    self.time += 13
                if self.fault in ("stall", "permanent") or (self.fault == "edge" and self.attempts < 3):
                    return 404, "", b"error code: 1042\n"
                if self.fault == "other-404":
                    return 404, "", b"other"
                if self.fault == "bad-403":
                    return 403, "no-store", b"wrong"
                if self.fault == "no-cache":
                    return 403, "", b""
                if self.fault == "moved":
                    return 302, "", b""
                return 403, "no-store", b""
            self.keys.append(bearer)
            i = len(self.keys) - 1
            if self.fault == 'interrupt':
                raise KeyboardInterrupt
            if self.fault == 'unexpected-404':
                return 404, '', b'x' * 17
            if self.fault == 'redirect':
                return 302, '', b''
            if self.fault == 'slow':
                self.time += 13
            if self.fault == 'cache':
                return 403, 'public', b''
            if self.fault == 'body':
                return 403, 'no-store', b'leak'
            if host != HOST or method != 'POST' or body or bearer == KEY:
                raise AssertionError
            return [403, 200, 200, 403][i], 'no-store', [
                b'', b'{"state":"control-only"}', b'{"state":"stopped"}', b''][i]
        if bearer != KEY or timeout != 12 or not path.startswith('/client/v4/accounts/' + ACCOUNT + '/'):
            raise AssertionError
        if path.endswith('tokens/verify'):
            result = dict(status='active', expires_on='' if self.fault == 'expiry' else self.end)
        elif path.endswith('workers/subdomain'):
            result = dict(subdomain='wrong' if self.fault == 'label' else LABEL)
        elif path.endswith('workers/scripts'):
            result = [1] if self.fault == 'existing' else []
        elif path.endswith('workers/workers'):
            self.create = json.loads(body)
            if self.fault == 'create':
                raise TimeoutError
            result = self.worker
        elif path.endswith('versions?deploy=true'):
            self.payload = json.loads(body)
            if isinstance(self.fault, str) and self.fault.startswith('ref-'):
                ref = dict(worker_name=op.NAME, worker_id=self.worker['id'],
                           namespace_name=op.NAME + "_" + op.CLASS, namespace_id="f" * 32)
                self.worker["references"] = dict(domains=[], workers=[], queues=[],
                                                  dispatch_namespace_outbounds=[], durable_objects=[ref])
                if self.fault == 'ref-foreign':
                    ref['worker_id'] = 'b' * 32
                if self.fault == 'ref-other':
                    ref['namespace_id'] = 'c' * 32
                if self.fault == 'ref-multi':
                    self.worker['references']['durable_objects'].append(ref)
                if self.fault == 'ref-log':
                    self.worker['observability']['enabled'] = True
                if self.fault == 'ref-unknown':
                    self.worker['references'][KEY] = []
            result = dict(id=VERSION)
        elif path.endswith('/deployments?per_page=20'):
            result = dict(deployments=[dict(versions=[dict(percentage=100, version_id=
                'wrong' if self.fault == 'drift' and self.time > START else VERSION)])])
        elif path.endswith('/settings'):
            bindings = copy.deepcopy(self.payload['bindings'])
            next(b for b in bindings if b['name'] == 'CONTROL')['namespace_id'] = 'f' * 32
            if self.fault == 'namespace-drift' and self.time > START:
                next(b for b in bindings if b['name'] == 'CONTROL')['namespace_id'] = 'd' * 32
            if self.fault == 'binding':
                bindings.append(bindings[0])
            result = dict(bindings=bindings)
        else:
            if method == 'PATCH':
                sub = json.loads(body)['subdomain']
                if self.fault == 'stuck' and not sub['enabled']:
                    raise TimeoutError
                self.worker['subdomain'].update(sub)
                if self.fault == ('enable' if sub['enabled'] else 'disable'):
                    raise TimeoutError
            if self.fault == 'preview':
                self.worker['subdomain']['previews_enabled'] = True
            if self.fault == 'route':
                self.worker['references'] = dict(domains=[1])
            result = self.worker
        return 200, '', op.encode(dict(success=True, result=result))


PRIOR = 'ffff2222-1111-1111-1111-111111111111'
PINS = op.Recovery(ACCOUNT, ARGS[2], ARGS[3], START - 7200, 'a' * 32, 'f' * 32, PRIOR)


class Existing(Fake):
    def __init__(self, fault=''):
        super().__init__(fault)
        self.worker['references'] = dict(domains=[], workers=[], queues=[], dispatch_namespace_outbounds=[],
            durable_objects=[dict(worker_id=PINS.worker, worker_name=op.NAME, namespace_id=PINS.namespace,
                                  namespace_name=op.NAME + '_' + op.CLASS)])
        self.payload = op.version_body(*op.frozen(), LABEL, PINS.first, PINS.prior_start, 'old1', 'old2')
        self.history = [PRIOR]
        if fault == 'wrong-origin':
            self.worker['subdomain']['url'] += '/other'
        if fault == 'wrong-pin':
            self.worker['id'] = '9' * 32
        if fault == 'missing-reference':
            self.worker['references'] = {}
        if fault == 'old-settings':
            self.payload['bindings'][0]['text'] = 'drift'
        if fault == 'history':
            self.history.append(PRIOR)

    def approve_recovery(self, budget, recovery, start):
        return self.fault != 'unapproved' and recovery == PINS

    def request(self, host, method, path, *rest):
        reply = super().request(host, method, path, *rest)
        if path.endswith('versions?deploy=true'):
            self.history.insert(0, VERSION)
            if self.fault == 'lost-write':
                raise TimeoutError
            if self.fault == 'reordered':
                self.history.reverse()
        if path.endswith('/deployments?per_page=20'):
            items = [dict(versions=[dict(version_id=v, percentage=100)]) for v in self.history]
            return 200, '', op.encode(dict(success=True, result=dict(deployments=items)))
        return reply


class RecoveryTests(unittest.TestCase):
    def test_one_version_no_creation_or_migration(self):
        fake = Existing()
        result = op.execute(fake, *ARGS, recovery=PINS)
        self.assertEqual(result['result'], 'controls passed')
        self.assertEqual(result['route'], 'disabled')
        self.assertTrue(fake.revoked)
        self.assertFalse(hasattr(fake, 'create'))
        self.assertNotIn('migrations', fake.payload)
        self.assertEqual(fake.history, [VERSION, PRIOR])
        self.assertEqual(result['reserved']['deploy'][0], 12)
        self.assertEqual(len(fake.keys), 4)
        self.assertTrue(set(fake.keys).isdisjoint({'old1', 'old2'}))

    def test_before_any_write(self):
        for fault in ('unapproved', 'wrong-origin', 'wrong-pin', 'missing-reference', 'old-settings',
                      'history', 'binding', 'route', 'preview'):
            with self.subTest(fault=fault):
                fake = Existing(fault)
                result = op.execute(fake, *ARGS, recovery=PINS)
                self.assertIn('failure', result)
                self.assertEqual(fake.issued, fake.revoked)
                self.assertFalse(any(m != 'GET' for m, _ in fake.calls))
        for index, value in [(0, '2' * 32), (2, 'https://wrong'), (3, START - 7200), (4, START - 4860)]:
            args = list(ARGS)
            args[index] = value
            fake = Existing()
            fake.time = args[-1]
            result = op.execute(fake, *args, recovery=PINS)
            self.assertEqual(result['failure'], 'preflight')
            self.assertFalse(fake.issued)

    def test_uncertain_version_never_retried(self):
        for fault in ('lost-write', 'reordered', 'namespace-drift'):
            fake = Existing(fault)
            result = op.execute(fake, *ARGS, recovery=PINS)
            self.assertIn('failure', result)
            self.assertTrue(fake.revoked)
            self.assertEqual(sum(m == 'POST' for m, _ in fake.calls), 1)
            self.assertFalse(any(m == 'PATCH' for m, _ in fake.calls))
            self.assertFalse(fake.keys)

    def test_isolated_start(self):
        from dataclasses import replace
        pins = replace(PINS, prior_start=START - 1380, isolated_start=True)
        for offset, unused, passed in [(540, True, False), (1380, False, False), (1380, True, True)]:
            fake = Existing()
            fake.payload = op.version_body(*op.frozen(), LABEL, pins.first, pins.prior_start, 'old1', 'old2')
            fake.time = pins.prior_start + offset
            fake.approve_recovery = lambda *args: True
            fake.isolation = lambda: dict(revoked=True, urls_off=True, unused=unused)
            report = op.execute(fake, *ARGS[:-1], fake.time, recovery=pins)
            self.assertEqual(fake.issued, passed)
            self.assertEqual(report["result"] == "controls passed", passed)

    def test_immediate_recovery(self):
        from dataclasses import replace
        older = 'ffff3333-1111-1111-1111-111111111111'
        pins = replace(PINS, older_versions=(older,), immediate=True)
        for fault in ('success', 'history', 'monitor', 'expired'):
            with self.subTest(fault=fault):
                fake = Existing()
                fake.history.append(older if fault != 'history' else VERSION)
                fake.approve_recovery = lambda *args: True
                fake.wait_until = MagicMock(side_effect=AssertionError)
                fake.time += 90
                def monitor(budget):
                    if len(fake.keys) == 1 and fault == 'expired':
                        fake.time += 601
                    return len(fake.keys) != 1 or fault != 'monitor'
                fake.monitor = monitor
                result = op.execute(fake, *ARGS, recovery=pins)
                fake.wait_until.assert_not_called()
                self.assertEqual(result['route'], 'disabled')
                self.assertTrue(fake.revoked)
                self.assertEqual(len(fake.keys), {'success': 4, 'history': 0}.get(fault, 1))
                if fault == 'success':
                    self.assertEqual(result['result'], 'controls passed')
                    self.assertEqual(result['window'], (START + 90, START + 690))
                    self.assertEqual(fake.history, [VERSION, PRIOR, older])
                elif fault == 'history':
                    self.assertTrue(all(m == 'GET' for m, _ in fake.calls))

    def test_unexpected_route_response_disables_without_retry(self):
        from dataclasses import replace
        fake = Existing('unexpected-404')
        fake.approve_recovery = lambda *args: True
        result = op.execute(fake, *ARGS, recovery=replace(PINS, immediate=True))
        self.assertEqual(result['failure'], 'checks')
        self.assertEqual([entry[:2] for entry in result['checks']], [('probe', 404)])
        self.assertEqual(len(fake.keys), 1)
        self.assertEqual([method for method, _ in fake.calls[-2:]], ['PATCH', 'GET'])
        self.assertEqual(result['route'], 'disabled')
        self.assertEqual(result['credential'], 'revoked')
        self.assertFalse(fake.worker['subdomain']['enabled'])

    def test_actual_prior_window_controls_recovery(self):
        from dataclasses import replace
        for seconds, allowed in [(599, False), (600, True)]:
            fake = Existing()
            pins = replace(PINS, prior_start=START-900, immediate=True, isolated_start=True,
                           prior_window=(START-300, START+300))
            fake.time = START-300+seconds
            fake.approve_recovery = lambda *args: True
            fake.isolation = lambda: dict(revoked=True, urls_off=True, unused=True)
            op.apply_window(fake.payload, *pins.prior_window)
            report = op.execute(fake, *ARGS, recovery=pins)
            self.assertEqual(report['result'] == 'controls passed', allowed)
            if not allowed:
                self.assertEqual(report['check'], 'recovery.access_overlap')
                self.assertTrue(all(m == 'GET' for m, _ in fake.calls))

    def test_readiness_and_ten_prior_versions(self):
        from dataclasses import replace
        older = ('ffff3333-1111-1111-1111-111111111111', 'ffff4444-1111-1111-1111-111111111111',
                 'ffff5555-1111-1111-1111-111111111111', 'ffff6666-1111-1111-1111-111111111111',
                 'ffff7777-1111-1111-1111-111111111111', 'ffff8888-1111-1111-1111-111111111111',
                 'ffff9999-1111-1111-1111-111111111111', 'ffffaaaa-1111-1111-1111-111111111111',
                 'ffffbbbb-1111-1111-1111-111111111111')
        window = (PINS.prior_start + 220, PINS.prior_start + 820)
        pins = replace(PINS, immediate=True, prior_window=window, older_versions=older)
        for fault, attempts in [('success', 1), ('edge', 3), ('permanent', 5), ('stall', 1),
                                ('other-404', 1), ('bad-403', 1), ('no-cache', 1), ('moved', 1), ('prior-window', 0)]:
            with self.subTest(fault=fault):
                fake = Existing(fault)
                fake.history.extend(older)
                fake.approve_recovery = lambda *args: True
                if fault != 'prior-window':
                    op.apply_window(fake.payload, *window)
                report = op.execute(fake, *ARGS, recovery=pins)
                self.assertEqual([r['received'] for r in report['history']],
                                 [10, 11, 11] if attempts else [10])
                self.assertTrue(all(r['match'] for r in report['history']))
                self.assertEqual(len(report.get('readiness', [])), attempts)
                success = fault in ('success', 'edge')
                self.assertEqual(report['result'] == 'controls passed', success)
                self.assertEqual(len(fake.keys), 4 if success else 0)
                self.assertEqual(report['route'], 'disabled')
                self.assertTrue(fake.revoked)
                if attempts == 0:
                    self.assertTrue(all(m == "GET" for m, _ in fake.calls))

    def test_initialized_stop_routing(self):
        from dataclasses import replace
        window = (PINS.prior_start + 220, PINS.prior_start + 820)
        pins = replace(PINS, immediate=True, isolated_start=True, initialized=True, prior_window=window)
        for target, code, misses, success in [(2, 1042, 1, True), (2, 1042, 4, True),
                (2, 1042, 5, False), (2, 1000, 1, False), (1, 1042, 1, False),
                (0, 1042, 1, True), (3, 1042, 1, True)]:
            fake = Existing()
            op.apply_window(fake.payload, *window)
            fake.isolation = lambda: dict(revoked=True, urls_off=True, initialized=True)
            fake.approve_recovery = lambda *args: True
            original = fake.request
            retries = []
            def request(host, method, path, bearer, *args):
                if host == HOST and bearer and len(fake.keys) == target and len(retries) < misses:
                    retries.append(bearer)
                    return 404, '', f'error code: {code}'.encode()
                return original(host, method, path, bearer, *args)
            fake.request = request
            report = op.execute(fake, *ARGS, recovery=pins)
            self.assertEqual(report['result'] == 'controls passed', success, report)
            self.assertEqual(len(set(retries)), 1)
            self.assertLessEqual(report['reserved']['probe'][0], 9)
            self.assertEqual(report['route'], 'disabled')
            self.assertTrue(fake.revoked)
            self.assertIn(dict(type='plain_text', name='LEDGER_START_MS', text=str(window[0]*1000)),
                          fake.payload['bindings'])

    def test_continuation_keeps_original_ledger_pin_across_route_failures(self):
        from dataclasses import replace
        window = (PINS.prior_start + 220, PINS.prior_start + 820)
        ledger = (window[0] - 900, window[0] - 300)
        pins = replace(PINS, immediate=True, isolated_start=True, initialized=True,
                       prior_window=window, ledger_window=ledger)
        for drift in (False, True):
            fake = Existing()
            op.apply_window(fake.payload, *window)
            fake.payload['bindings'].append(dict(type='plain_text', name='LEDGER_START_MS',
                                                 text=str(ledger[0]*1000 + int(drift))))
            fake.isolation = lambda: dict(revoked=True, urls_off=True, initialized=True)
            fake.approve_recovery = lambda *args: True
            report = op.execute(fake, *ARGS, recovery=pins)
            if drift:
                self.assertEqual(report['check'], 'bindings.constant')
                self.assertTrue(all(method == 'GET' for method, _ in fake.calls))
            else:
                self.assertEqual(report['result'], 'controls passed')
                self.assertEqual(fake.payload['bindings'][-1]['text'], str(ledger[0]*1000))

    def test_truncated_or_changed_history_is_not_stale(self):
        from dataclasses import replace
        older = tuple(f"{n:08x}-1111-1111-1111-111111111111" for n in range(9))
        pins = replace(PINS, older_versions=older, immediate=True)
        for fault in ("truncated", "changed", "partial"):
            fake = Existing()
            fake.history.extend(older)
            fake.approve_recovery = lambda *args: True
            original = fake.request
            def request(host, method, path, *args):
                reply = original(host, method, path, *args)
                if path.endswith('/deployments?per_page=20') and len(fake.history) == 11:
                    payload = json.loads(reply[2])
                    items = payload['result']['deployments']
                    if fault == "truncated":
                        items.pop()
                    elif fault == "changed":
                        items.pop(0)
                        items.reverse()
                    else:
                        items[0]['versions'][0]['percentage'] = 99
                    return 200, '', op.encode(payload)
                return reply
            fake.request = request
            report = op.execute(fake, *ARGS, recovery=pins)
            self.assertEqual(report['failure'], 'staging')
            self.assertEqual(len(report['history']), 2)
            self.assertFalse(report['history'][-1]['previous'])
            self.assertFalse(fake.keys)
            self.assertTrue(fake.revoked)
            self.assertEqual(report['route'], 'disabled')

    def test_reconcile_twelve_pins(self):
        from dataclasses import replace
        older = tuple(f"{n:08x}-1111-1111-1111-111111111111" for n in range(11))
        pins = replace(PINS, older_versions=older, immediate=True)
        fake = Existing()
        fake.history.extend(older)
        fake.approve_recovery = lambda *args: True
        report = op.execute(fake, *ARGS, recovery=pins)
        self.assertEqual([item['received'] for item in report['history']], [12, 13, 13])
        self.assertTrue(all(item['match'] for item in report['history']))
        self.assertEqual(report['result'], 'controls passed')

    def test_stale_history_must_converge(self):
        for stale in (1, 3, 4):
            fake = Existing()
            original = fake.request
            reads = []
            def request(host, method, path, *args):
                reply = original(host, method, path, *args)
                if path.endswith('/deployments?per_page=20') and len(fake.history) == 2:
                    reads.append(path)
                    if len(reads) <= stale:
                        return 200, '', op.encode(dict(success=True, result=dict(deployments=[
                            dict(versions=[dict(version_id=PRIOR, percentage=100)])])))
                return reply
            fake.request = request
            report = op.execute(fake, *ARGS, recovery=PINS)
            self.assertEqual(sum(r['previous'] for r in report['history']), stale)
            self.assertEqual(report['result'] == 'controls passed', stale < 4)
            self.assertEqual(report['route'], 'disabled')
            self.assertLessEqual(report['reserved']['deploy'][0], 15)
            if stale == 4:
                self.assertFalse(fake.keys)

    def test_no_implicit_recovery(self):
        fake = Fake('existing')
        result = op.execute(fake, *ARGS)
        self.assertIn('failure', result)
        self.assertTrue(all(m == 'GET' for m, _ in fake.calls))


class OperatorTests(unittest.TestCase):
    def test_diagnostic_denial_is_not_a_passing_control(self):
        for target in (0, 3):
            fake = Fake()
            original = fake.request
            fake.edge_evidence = []

            def request(host, *args):
                response = original(host, *args)
                if host == HOST:
                    fake.edge_evidence.append({"stage": "storage"} if len(fake.keys) - 1 == target else {})
                return response

            fake.request = request
            report = op.execute(fake, *ARGS)
            self.assertEqual(report["check"], "checks.diagnostic_denial")
            self.assertEqual(report["route"], "disabled")
            self.assertTrue(fake.revoked)

    def test_success(self):
        fake = Fake()
        report = op.execute(fake, *ARGS)
        self.assertEqual(report['result'], 'controls passed')
        self.assertEqual(fake.create['subdomain'], op.route(False))
        self.assertEqual(fake.payload['migrations'], dict(new_tag='e1', new_sqlite_classes=[op.CLASS]))
        keys = [b['text'] for b in fake.payload['bindings'] if b['type'] == 'secret_text']
        self.assertEqual(fake.keys[1:], [keys[0], keys[1], keys[0]])
        self.assertEqual(len(set(fake.keys)), 3)
        self.assertEqual([p for _, p in fake.calls if p.startswith(('/probe','/stop'))],
                         ['/probe','/probe','/stop','/probe'])
        self.assertTrue(fake.revoked)
        self.assertFalse(fake.worker['subdomain']['enabled'])
        for secret in fake.keys + [KEY, ACCOUNT, HOST]:
            self.assertNotIn(secret, str(report))
        self.assertLess(sum(n for n, _ in report['reserved'].values()), 110)

    def test_duplicate_provider_key(self):
        with self.assertRaisesRegex(op.MetadataHold, "api.duplicate_key"):
            json.loads('{"result":{"enabled":true,"enabled":false}}', object_pairs_hook=op.unique_fields)

    def test_correlated_self_reference(self):
        fake = Fake('ref-self')
        report = op.execute(fake, *ARGS)
        self.assertEqual(report['result'], 'controls passed')
        self.assertEqual(report['route'], 'disabled')

    def test_metadata_disposition(self):
        for fault, code in [
            ('ref-foreign', 'references.foreign_worker'),
            ('ref-other', 'bindings.reference_mismatch'),
            ('ref-multi', 'references.object_count'),
            ('ref-log', 'logging.observability'),
            ('ref-unknown', 'references.unknown'),
            ('preview', 'subdomain.preview'),
            ('route', 'references.domains'),
            ('namespace-drift', 'bindings.namespace_drift'),
            ('binding', 'bindings.count'),
            ('drift', 'deployment.version'),
        ]:
            with self.subTest(fault=fault):
                fake = Fake(fault)
                report = op.execute(fake, *ARGS)
                self.assertEqual(report['check'], code)
                self.assertEqual(fake.reconciled, fault in ('ref-unknown', 'preview', 'route'))
                self.assertTrue(fake.revoked)
                self.assertFalse(fake.keys)
                self.assertFalse(any(method == "PATCH" for method, _ in fake.calls))
                self.assertNotIn(KEY, str(report))

    def test_ingress_requires_explicit_boolean_and_exact_origin(self):
        for field, value in [('url', ARGS[2] + '/'), ('enabled', 0), ('previews_enabled', None)]:
            fake = Fake()
            fake.worker['subdomain'][field] = value
            with self.assertRaises(op.MetadataHold):
                op.verify_ingress(fake.worker, fake.worker['id'], ARGS[2], False)

    def test_holds(self):
        for fault in ('preflight', 'budget', 'lost_issue', 'expiry', 'existing', 'label', 'late', 'usage',
                      'create', 'binding', 'preview', 'route', 'drift', 'enable', 'disable',
                      'redirect', 'cache', 'body', 'slow', 'interrupt', 'stuck', 'revoke'):
            with self.subTest(fault=fault):
                fake = Fake(fault)
                report = op.execute(fake, *ARGS)
                self.assertNotEqual(report['result'], 'controls passed')
                self.assertEqual(fake.issued, fake.revoked)
                if fault in ('create','stuck','preview','route'):
                    self.assertTrue(fake.reconciled)
                if fault != 'stuck':
                    self.assertFalse(fake.worker['subdomain']['enabled'])
                if fault not in ('disable','stuck','revoke'):
                    self.assertLessEqual(len(fake.keys), 1)
                if fault == 'drift':
                    self.assertFalse(fake.keys)

    def test_every_request_loss(self):
        baseline = Fake()
        op.execute(baseline, *ARGS)
        for i in range(1, len(baseline.calls) + 1):
            with self.subTest(index=i):
                fake = Fake(i)
                report = op.execute(fake, *ARGS)
                self.assertTrue(fake.revoked)
                self.assertNotEqual(report['result'], 'controls passed')
                self.assertNotIn(KEY, str(report))
                self.assertTrue(fake.reconciled or not fake.worker['subdomain']['enabled'])

    def test_target_time_manifest(self):
        for start in [1797381900, 1797381960]:
            fake = Fake()
            fake.time = start
            op.execute(fake, *ARGS[:3], 1797292800, start)
            self.assertEqual(fake.issued, start == 1797381960)
        for i, bad in enumerate(('x', 'localhost:1', 'https://wrong', START + 1, START + 1)):
            fake = Fake()
            args = list(ARGS)
            args[i] = bad
            op.execute(fake, *args)
            self.assertFalse(fake.issued)
        with patch.object(op, 'MANIFEST', 'tampered'):
            fake = Fake()
            op.execute(fake, *ARGS)
            self.assertFalse(fake.issued)


class DashboardTests(unittest.TestCase):
    def test_missing_evidence_never_issues(self):
        dashboard = MagicMock()
        dashboard.baseline.return_value = [lambda: {}]
        run = op.DashboardRun(ARGS[2], dashboard)
        run.now = lambda: START
        report = op.execute(run, *ARGS)
        self.assertEqual(report["failure"], "preflight")
        dashboard.token.assert_not_called()
        dashboard.revoke_current.assert_not_called()

    def test_charge_before_dispatch(self):
        action = MagicMock()
        run = op.DashboardRun(ARGS[2], MagicMock())
        run.start = START
        run.now = lambda: START
        for row, cap in op.LIMITS.items():
            budget = op.Budget()
            with self.assertRaises(op.Hold):
                budget.reserve(row, cap[1] * 1024 + 1)
            action.assert_not_called()
        budget = op.Budget()
        with self.assertRaises(op.Hold):
            run.actions(budget, "token", [action] * 33)
        self.assertEqual(action.call_count, 32)
        self.assertEqual(budget.used["token"], (32, 0))
        for _ in range(3):
            budget.reserve("token", 48 * 1024)
        self.assertEqual(budget.used["token"], (35, 144 * 1024))
        with self.assertRaises(op.Hold):
            budget.dashboard("token")
        self.assertEqual(sum(v[0] for v in op.LIMITS.values()), 110)
        self.assertEqual(sum(v[1] for v in op.LIMITS.values()), 4096)

    def test_interrupted_local_close_does_not_skip_shutdown(self):
        fake = Fake()
        run = op.DashboardRun(ARGS[2], MagicMock())
        for method in ("now", "wait_until", "request", "preflight", "monitor", "issue", "revoke_and_confirm"):
            setattr(run, method, getattr(fake, method))
        run.close_edge = MagicMock(side_effect=KeyboardInterrupt)
        report = op.execute(run, *ARGS)
        self.assertEqual(report["result"], "review required")
        self.assertEqual(report["route"], "disabled")
        self.assertEqual(report["credential"], "revoked")
        self.assertTrue(fake.revoked)

    def test_supervised_session(self):
        fake = Fake()
        dashboard = MagicMock()
        fields = "identity prior_expiry budget_meter headroom recovery isolated usage_monitor owner_ticket functional_evidence"
        dashboard.baseline.return_value = [lambda: dict.fromkeys(fields.split(), True)]
        dashboard.token.return_value = [lambda: KEY]
        dashboard.revoke_current.return_value = dashboard.usage.return_value = [lambda: True]
        fake.end = op.utc(START + 3300)
        run = op.DashboardRun(ARGS[2], dashboard)
        run.now, run.wait_until, run.request = fake.now, fake.wait_until, fake.request
        report = op.execute(run, *ARGS)
        self.assertEqual(report["result"], "controls passed")
        self.assertEqual(report["reserved"]["observe"][0], 6)
        self.assertEqual(report["reserved"]["close"][0], 3)
        self.assertEqual(op.execute(run, *ARGS)["failure"], "preflight")
        dashboard.token.assert_called_once()
        dashboard.revoke_current.assert_called_once()


class TransportTests(unittest.TestCase):
    def exchange(self, raw, bearer="0" * 64):
        operator = op.SupervisedHTTPS(ARGS[2])
        tls = MagicMock()
        tls.recv.side_effect = [raw, b""]
        with patch("http.client.HTTPSConnection.connect", lambda client: setattr(client, "sock", tls)):
            result = operator.request(HOST, "POST", "/probe", bearer, b"", 16384, 12)
        tls.sendall.assert_called_once()
        self.assertEqual(operator.http_bytes, len(raw) + len(tls.sendall.call_args.args[0]))
        wire = tls.sendall.call_args.args[0]
        self.assertIn(b"Content-Length: 0", wire)
        self.assertNotIn(b"Transfer-Encoding:", wire)
        self.assertTrue(wire.endswith(b"\r\n\r\n"))
        if bearer is None:
            self.assertNotIn(b"Authorization", tls.sendall.call_args.args[0])
        self.evidence = operator.edge_evidence
        return result

    def test_management_and_worker_use_separate_standard_clients(self):
        operator = op.SupervisedHTTPS(ARGS[2])
        api, edge = MagicMock(), MagicMock()
        message = b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}"
        api.recv.return_value = edge.recv.return_value = message
        connections = iter([api, edge])
        payload = b'{"subdomain":{"enabled":true}}'
        with patch("http.client.HTTPSConnection.connect", lambda c: setattr(c, "sock", next(connections))):
            operator.request("api.cloudflare.com", "PATCH", "/client/v4/accounts/" + ACCOUNT +
                             "/workers/workers/" + "a"*32, KEY, payload, 49152, 12)
            api.close.assert_called_once()
            operator.request(HOST, "POST", "/probe", None, b"", 16384, 12)
        api_wire = b"".join(call.args[0] for call in api.sendall.call_args_list)
        edge_wire = edge.sendall.call_args.args[0]
        self.assertIn(b"Host: api.cloudflare.com", api_wire)
        self.assertTrue(api_wire.endswith(payload))
        self.assertIn(b"Content-Type: application/json", api_wire)
        self.assertNotIn(KEY.encode(), edge_wire)
        self.assertIn(b"Content-Length: 0", edge_wire)
        self.assertEqual(operator.http_bytes, len(api_wire) + len(edge_wire) + 2*len(message))
        operator.close_edge()
        edge.close.assert_called_once()

    def test_edge_session(self):
        operator = op.SupervisedHTTPS(ARGS[2])
        gap, ready = MagicMock(), MagicMock()
        gap.recv.side_effect = [b"HTTP/1.1 404 Not Found\r\nContent-Length: 17\r\n\r\nerror code: 1042\n"]
        denial = b"HTTP/1.1 403 Forbidden\r\nCache-Control: no-store\r\nContent-Length: 0\r\n\r\n"
        ready.recv.side_effect = [denial, denial, b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n",
                                  b"2\r\nok\r\n0\r\n\r\n", TimeoutError()]
        sockets = iter([gap, ready])
        with patch("http.client.HTTPSConnection.connect", lambda client: setattr(client, "sock", next(sockets))):
            def probe(key=None):
                return operator.request(HOST, "POST", "/probe", key, b"", 16384, 12)
            self.assertEqual(probe()[0], 404)
            gap.close.assert_called_once()
            self.assertEqual(probe()[0], 403)
            self.assertEqual(probe("1"*64)[0], 403)
            self.assertEqual(probe("2"*64)[2], b"ok")
            with self.assertRaises(TimeoutError):
                probe("3"*64)
            self.assertEqual(operator.edge_connections, 2)
            self.assertEqual(ready.sendall.call_count, 4)
            ready.close.assert_called_once()
            self.assertIsNone(operator.edge_socket)

    def test_404_evidence_excludes_headers_and_body(self):
        self.exchange(b"HTTP/1.1 404 Not Found\r\nServer: cloudflare\r\nCF-Ray: private\r\n"
                      b"Content-Length: 17\r\n\r\nerror code: 1000\n", None)
        self.assertEqual(self.evidence, [dict(status=404, bytes=17, ray_present=True,
                                             cloudflare_server=True, error_number=1000)])

    def test_readiness_no_authorization(self):
        self.exchange(b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n", None)

    def test_framing(self):
        prefix = b"HTTP/1.1 403 Forbidden\r\nCache-Control: no-store\r\n"
        for message in [b"Content-Length: 0\r\n\r\n", b"Transfer-Encoding: chunked\r\n\r\n0\r\n\r\n"]:
            self.assertEqual(self.exchange(prefix + message), (403, "no-store", b""))
        for bad in [b"Content-Length: 99999\r\n\r\n", b"Content-Length: 0\r\nContent-Length: 1\r\n\r\n",
                    b"Content-Length: 0\r\nTransfer-Encoding: chunked\r\n\r\n", b"A" * 16384]:
            with self.assertRaises(op.Hold):
                self.exchange(prefix + bad)

    def test_management_key_never_goes_to_worker(self):
        with self.assertRaises(op.Hold):
            self.exchange(b"", KEY)


class UsageTests(unittest.TestCase):
    def test_lag_and_fixed_baseline(self):
        self.assertTrue(op.UsageGuard(0).allows(6, 0))
        guard = op.UsageGuard(6)
        for count in (0, 6, 12, 16):
            self.assertTrue(guard.allows(count, 1))
        self.assertFalse(guard.allows(17, 1))
        self.assertTrue(guard.allows(24, 9))
        self.assertFalse(guard.allows(25, 9))

    def test_reserve_and_invalid_samples(self):
        self.assertTrue(op.UsageGuard(89991).allows(89991, 0))
        for args in [(89992, 0, 0), (89991, 89992, 1), (0, None, 0),
                     (True, 0, 0), (0, -1, 0), (0, 1, 10)]:
            self.assertFalse(op.UsageGuard(args[0]).allows(*args[1:]))


if __name__ == '__main__':
    unittest.main()
