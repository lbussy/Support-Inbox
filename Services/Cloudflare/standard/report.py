"""Standard Report example. Import export_report and upload from your app."""
import argparse
import getpass
import hashlib
import http.client
import io
import json
import os
from pathlib import Path
import re
import subprocess
import uuid
import zipfile


def sha(data):
    return hashlib.sha256(data).hexdigest()


def export_report(payload, parent, project, key_id, recipient):
    """Create a new private export. Pass only diagnostics approved by the user."""
    if not re.fullmatch(r'[a-z][a-z0-9-]{0,47}', project) or not re.fullmatch(r'[a-z0-9][a-z0-9-]{0,63}', key_id):
        raise ValueError('Invalid project or key ID')
    if len(payload) > 8388608:
        raise ValueError('Payload exceeds 8 MiB')
    if not re.fullmatch(r'age1[a-z0-9]{58}', recipient):
        raise ValueError('Expected an age X25519 recipient')
    uid = str(uuid.uuid4())
    manifest = dict(formatVersion=1, projectID=project, files=[
        dict(path='status.txt', bytes=len(payload), sha256=sha(payload))])
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, 'w', zipfile.ZIP_STORED) as archive:
        archive.writestr('status.txt', payload)
        archive.writestr('manifest.json', json.dumps(manifest))
    plain = stream.getvalue()
    if len(plain) > 8388608:
        raise ValueError('ZIP exceeds 8 MiB')
    cipher = subprocess.run(['age', '-r', recipient], input=plain, check=True,
                            capture_output=True, timeout=30).stdout
    if not len(plain) < len(cipher) <= len(plain) + 65536:
        raise ValueError('Unexpected encrypted length')
    name = uid + '.zip.age'
    receipt = dict(version=1, projectID=project, keyID=key_id, submissionID=uid,
                   filename=name, zipBytes=len(plain), zipSHA256=sha(plain),
                   ciphertextBytes=len(cipher), ciphertextSHA256=sha(cipher))
    folder = Path(parent) / uid
    folder.mkdir(mode=0o700)
    (folder / name).write_bytes(cipher)
    (folder / (uid + '.receipt.json')).write_text(json.dumps(receipt), encoding='utf-8')
    return folder


class UploadRejected(RuntimeError):
    """Only the HTTP status and fixed route are safe for user-facing errors."""


def post(endpoint, route, headers, data=b''):
    if not re.fullmatch(r'https://[A-Za-z0-9.-]+', endpoint):
        raise ValueError('Expected an HTTPS origin without a trailing slash')
    conn = http.client.HTTPSConnection(endpoint[8:], timeout=40)
    try:
        conn.request('POST', '/' + route, data, headers)
        res = conn.getresponse()
        if res.status != 200:
            raise UploadRejected('HTTP %d on /%s' % (res.status, route))
        body = res.read(4097)
        if len(body) > 4096:
            raise ValueError('Oversized response')
        return json.loads(body)
    finally:
        conn.close()


def upload(folder, endpoint, *, issue=None, pin=None):
    """Use a fresh export and an app-configured HTTPS origin. Never auto-replay."""
    uid = folder.name
    if str(uuid.UUID(uid)) != uid or (issue is None) == (pin is None):
        raise ValueError('Expected a fresh export and exactly one admission method')
    if (folder / (uid + '.zip.age')).stat().st_size > 8454144 or (folder / (uid + '.receipt.json')).stat().st_size > 16384:
        raise ValueError('Export exceeds limits')
    raw = (folder / (uid + '.receipt.json')).read_bytes()
    data = (folder / (uid + '.zip.age')).read_bytes()
    receipt = json.loads(raw)
    if (receipt['submissionID'] != uid or receipt['ciphertextBytes'] != len(data)
            or receipt['ciphertextSHA256'] != sha(data)):
        raise ValueError('Changed export')
    if issue is not None and not re.fullmatch(r'[1-9][0-9]{0,9}', str(issue)):
        raise ValueError('Expected a positive issue number')
    if pin is not None and not re.fullmatch(r'[0-9]{6}', pin):
        raise ValueError('Expected a six-digit PIN')
    auth = {'X-Issue': str(issue)} if issue is not None else {'X-Pin': pin}
    grant = post(endpoint, 'admit', auth, raw)['grant']
    if not isinstance(grant, str) or not re.fullmatch('[0-9a-f]{64}', grant):
        raise RuntimeError('Invalid upload grant')
    headers = {'X-Id': uid, 'X-Grant': grant}
    for offset in range(0, len(data), 262144):
        part = data[offset:offset+262144]
        ack = post(endpoint, 'unit', {**headers, 'X-Offset': str(offset)}, part)
        if ack['offset'] != offset + len(part):
            raise RuntimeError('Unexpected offset')
    hashes = b''.join(hashlib.sha256(data[i:i+4194304]).digest()
                      for i in range(0, len(data), 4194304))
    result = post(endpoint, 'finish', {**headers, 'X-Content-Hash': sha(hashes)})
    if result['stored'] != uid:
        raise RuntimeError('Missing confirmation')
    return uid


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--endpoint')
    parser.add_argument('--output', type=Path, default=Path.cwd())
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--issue', type=int)
    mode.add_argument('--pin', action='store_true')
    mode.add_argument('--mint', action='store_true')
    args = parser.parse_args()
    if bool(args.endpoint) != (args.mint or args.issue is not None or args.pin):
        parser.error('Specify an endpoint and one of --issue, --pin or --mint together')
    if args.mint:
        try:
            pin = post(args.endpoint, 'pin', {'X-Admin': getpass.getpass('Admin secret: ')})['pin']
            if not isinstance(pin, str) or not re.fullmatch('[0-9]{6}', pin):
                raise ValueError('Invalid PIN response')
            print(pin)
        except UploadRejected as error:
            raise SystemExit(f'PIN unavailable ({error}). Check the endpoint, PIN switch and admin secret.') from None
        except Exception:
            raise SystemExit('PIN unavailable. Check the endpoint and connection.') from None
    else:
        folder = export_report(b'Example weather station: sensor offline\n', args.output,
                               os.environ['PROJECT'], os.environ['KEY_ID'], os.environ['RECIPIENT'])
        print('Local export:', folder, flush=True)
        if args.endpoint:
            try:
                print('Stored:', upload(folder, args.endpoint, issue=args.issue,
                                        pin=getpass.getpass('PIN: ') if args.pin else None))
            except UploadRejected as error:
                raise SystemExit(f'Delivery unconfirmed ({error}). Keep the export and check the UUID before retrying.') from None
            except Exception:
                raise SystemExit('Delivery unconfirmed. Keep the export and check the UUID before retrying.')
