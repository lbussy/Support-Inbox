"""Link the maintainer's own Dropbox App Folder without printing credentials."""
import getpass
import http.client
import json
import secrets
import subprocess
import urllib.parse
import webbrowser
import hashlib
import base64
from pathlib import Path
import re


def authorize():
    config = Path(__file__).resolve().with_name('wrangler.jsonc')
    settings = json.loads(config.read_text(encoding='utf-8'))
    worker = settings.get('name', '')
    if (not re.fullmatch(r'[a-z0-9][a-z0-9-]{0,62}', worker) or worker == 'replace-with-your-worker'
            or any(settings.get('vars', {}).get(k) != 'off' for k in ('ISSUES', 'PINS'))):
        raise SystemExit('Set a Worker name and disable both upload paths in wrangler.jsonc first.')
    print('Target Worker:', worker)
    key = input('Dropbox app key: ').strip()
    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip('=')
    scopes = 'files.metadata.read files.content.write'
    query = urllib.parse.urlencode(dict(client_id=key, response_type='code', token_access_type='offline',
                                        scope=scopes, code_challenge_method='S256', code_challenge=challenge))
    if not webbrowser.open('https://www.dropbox.com/oauth2/authorize?' + query):
        raise SystemExit('Could not open browser')
    code = getpass.getpass('Approve on your own Dropbox account. Paste the authorization code: ').strip()
    conn = http.client.HTTPSConnection('api.dropboxapi.com', timeout=30)
    body = urllib.parse.urlencode(dict(grant_type='authorization_code', code=code,
                                       client_id=key, code_verifier=verifier))
    conn.request('POST', '/oauth2/token', body, {'Content-Type': 'application/x-www-form-urlencoded'})
    result = conn.getresponse()
    if result.status != 200:
        raise SystemExit('Authorization failed. Verify app key, scopes and code.')
    grant = json.loads(result.read(16384))
    if set(grant['scope'].split()) != set(scopes.split()) or not grant.get('refresh_token'):
        raise SystemExit('Unexpected scopes or missing refresh token')
    print('Dropbox account ID:', grant['account_id'])
    if input(f'Install this grant in {worker}? Type the Worker name to confirm: ') != worker:
        raise SystemExit('Cancelled')
    if json.loads(config.read_text(encoding='utf-8')) != settings:
        raise SystemExit('Configuration changed. Verify the target before authorizing again.')
    value = dict(key=key, account=grant['account_id'], refresh=grant['refresh_token'])
    subprocess.run(['wrangler', 'secret', 'put', 'DROPBOX', '--config', str(config), '--name', worker], input=json.dumps(value).encode(), check=True)


if __name__ == '__main__':
    authorize()
