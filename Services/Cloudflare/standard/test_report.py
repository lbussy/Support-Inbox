"""Run in a disposable network-denied directory with age installed."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import report
import authorize


class Example(unittest.TestCase):
    def test_reject_wrong_target(self):
        for name, mode in [('replace-with-your-worker', 'off'), ('weather-test', 'on')]:
            config = dict(name=name, vars=dict(PINS=mode, ISSUES='off'))
            with patch.object(Path, 'read_text', return_value=json.dumps(config)), patch('authorize.webbrowser.open') as browser:
                with self.assertRaises(SystemExit):
                    authorize.authorize()
                browser.assert_not_called()

    def test_scoped_grant(self):
        config = dict(name='weather-test', vars=dict(PINS='off', ISSUES='off'))
        with (patch.object(Path, 'read_text', return_value=json.dumps(config)),
              patch('authorize.webbrowser.open', return_value=True),
              patch('authorize.http.client.HTTPSConnection') as conn,
              patch('authorize.getpass.getpass', return_value='code'),
              patch('builtins.input', side_effect=['key', 'wrong', 'key', 'weather-test', 'key']),
              patch('authorize.subprocess.run') as install):
            result = conn.return_value.getresponse.return_value
            result.status = 200
            grant = dict(scope='files.metadata.read files.content.write',
                         refresh_token='mock', account_id='dbid:test')
            result.read.return_value = json.dumps(grant).encode()
            with self.assertRaises(SystemExit):
                authorize.authorize()
            install.assert_not_called()
            authorize.authorize()
            self.assertEqual(install.call_args.args[0][-2:], ['--name', 'weather-test'])
            self.assertEqual(install.call_args.args[0][:4], ['wrangler', 'secret', 'put', 'DROPBOX'])
            self.assertEqual(json.loads(install.call_args.kwargs['input'])['refresh'], 'mock')
            grant['scope'] += ' files.content.read'
            result.read.return_value = json.dumps(grant).encode()
            with self.assertRaises(SystemExit):
                authorize.authorize()
            install.assert_called_once()

    def test_error_redaction(self):
        with patch('report.http.client.HTTPSConnection') as connection:
            response = connection.return_value.getresponse.return_value
            response.status = 503
            with self.assertRaisesRegex(report.UploadRejected, '^HTTP 503 on /admit$'):
                report.post('https://example.invalid', 'admit', {'X-Pin': '123456'})
            response.read.assert_not_called()

    def test_round_trip(self):
        secret = subprocess.check_output(['age-keygen', '-pq=false'], stderr=subprocess.PIPE)
        recipient = subprocess.check_output(['age-keygen', '-y'], input=secret).decode().strip()
        with tempfile.TemporaryDirectory() as root:
            folder = report.export_report(b'x' * 300000, Path(root), 'weather', 'demo-key', recipient)
            files = {p.name: p.read_bytes() for p in folder.iterdir()}
            with patch('report.post', side_effect=OSError('offline')):
                with self.assertRaises(OSError):
                    report.upload(folder, 'https://example.invalid', issue=1)
            self.assertEqual(files, {p.name: p.read_bytes() for p in folder.iterdir()})
            with patch('report.post', return_value={'grant': 'bad'}) as send:
                with self.assertRaises(RuntimeError):
                    report.upload(folder, 'https://example.invalid', pin='012345')
                send.assert_called_once()
            units = bytearray()

            def post(endpoint, route, headers, body=b''):
                if route == 'admit':
                    self.assertEqual(headers, {'X-Pin': '012345'})
                    self.assertEqual(json.loads(body)['submissionID'], folder.name)
                    return {'grant': 'a' * 64}
                if route == 'unit':
                    self.assertEqual(int(headers['X-Offset']), len(units))
                    units.extend(body)
                    return {'offset': len(units)}
                self.assertEqual(route, 'finish')
                self.assertEqual(units, files[folder.name + '.zip.age'])
                self.assertEqual(headers['X-Content-Hash'], report.sha(bytes.fromhex(report.sha(units))))
                return {'stored': folder.name}

            with patch('report.post', post):
                self.assertEqual(report.upload(folder, 'https://example.invalid', pin='012345'), folder.name)


if __name__ == '__main__':
    unittest.main()
