"""One short-lived account grant per child. No requests on import."""
import base64
import contextlib
import hashlib
import http.client
import json
import re
import secrets
import select
import socket
import subprocess
import time
import urllib.parse as url
from pathlib import Path

ROOT = "/_Qualification/Incoming"
API = "api.dropboxapi.com"
CONTENT = "content.dropboxapi.com"
CALLBACK = "http://localhost:53682/dropbox/oauth/callback"
MAX = (1048576, 16384)
SUFFIX = (".tar.gz.age", ".receipt.json")
HTTPS = http.client.HTTPSConnection
GITHUB = "/repos/WsprryPi/WsprryPi/issues/477"


def require(ok):
    if not ok:
        raise ValueError("delivery boundary")


def unique(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs))
    return obj


def decode(data):
    return json.loads(data, object_pairs_hook=unique)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def content_hash(data):
    require(0 < len(data) <= MAX[0])
    return sha(hashlib.sha256(data).digest())


def names(stem, index):
    prefix = "477" if index == 0 else "anonymous"
    require(index in (0, 1, 2) and re.fullmatch(
        prefix + r"-[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}", stem))
    return [ROOT + "/" + stem + ext for ext in SUFFIX]


def https(host, path, body, headers, limit):
    # Fixed call sites below reserve by operation. No proxies or redirects.
    require(host in (API, CONTENT, "api.github.com"))
    require(len(path) + len(str(headers)) < 16384)
    connection = HTTPS(host, timeout=5 if host == "api.github.com" else 25)
    try:
        connection.request("GET" if body is None else "POST", path, body, headers)
        response = connection.getresponse()
        if response.status != 200:
            raise AuthorizationError("HTTP "+str(response.status))
        require(len(str(response.headers)) < 16384)
        data = response.read(limit + 1)
        require(len(data) <= limit and response.getheader("Content-Encoding", "identity") == "identity")
        return data, response.getheader("Dropbox-API-Result")
    finally:
        connection.close()


# Reserve worst-case application traffic for every operation, including
# both directions of all six files. No grant, lookup, or POST is retried.
COUNTS = {"oauth":2,"folder":2,"issue":1,"link":6,"upload":6,"metadata":6,"download":6}
def reserve():
    calls = sum(COUNTS.values())
    ceiling = 2*3*sum(MAX) + 524288 + 16*65536 + 6*16384 + calls*49152
    require(calls <= 31 and ceiling <= 12*1024*1024)
    return calls, ceiling


def exact_destination(path):
    require(isinstance(path,str) and path.startswith(ROOT+"/"))
    name=path[len(ROOT)+1:]
    suffix=next((s for s in SUFFIX if name.endswith(s)),None)
    require(suffix and path in names(name[:-len(suffix)],0 if name.startswith("477-") else 1))


def exchange(cfg,host,path,body,headers,limit):
    require(time.time()+30<cfg["end"] and time.monotonic()+30<cfg["until"])
    if host=="api.github.com":
        require(path==GITHUB and body is None and "Authorization" not in headers and limit==524288)
        key="issue"
    elif host==CONTENT and path.startswith("/apitul/"):
        require("Authorization" not in headers and 0<len(body)<=MAX[0] and limit==16384)
        key="upload"
    elif host==CONTENT and path=="/2/files/download":
        require(body==b"" and 0<limit<=MAX[0])
        require(re.fullmatch(r"rev:[a-f0-9]{9,64}",decode(headers["Dropbox-API-Arg"])["path"]))
        key="download"
    else:
        require(host==API and len(body)<16384 and limit==65536)
        if path=="/oauth2/token":
            require("Authorization" not in headers)
            key="oauth"
        elif path=="/2/files/get_metadata":
            obj=decode(body)
            require(set(obj)=={"path"})
            key="folder" if obj["path"]==ROOT else "metadata"
            if key=="metadata":
                exact_destination(obj["path"])
        else:
            require(path=="/2/files/get_temporary_upload_link")
            obj=decode(body)
            dest=obj["commit_info"]["path"]
            exact_destination(dest)
            require(obj==dict(duration=1800,commit_info=dict(path=dest,mode="add",
                    strict_conflict=True,autorename=False)))
            key="link"
    if key not in ("metadata","download"):
        require(time.time()+30<cfg["end"]-3600 and time.monotonic()+30<cfg["until"]-3600)
        require(not Path("HALT").exists())
    require(len(path)+len(str(headers))<16384)
    remaining=cfg["remaining"]
    require(remaining.get(key,0)>0)
    remaining[key]-=1
    args=(host,path,body,headers,limit)
    if not cfg["live"]:
        from simulated import exchange as mock
        return mock(*args)
    return https(*args)


def github(cfg):
    body, _ = exchange(cfg,"api.github.com", GITHUB, None, {
        "User-Agent": "Support-Inbox", "Accept": "application/vnd.github+json",
        "Cache-Control": "no-cache, no-store"}, 524288)
    data = decode(body)
    require("pull_request" not in data)
    return {k: data[k] for k in ("id", "number", "state", "url", "repository_url")}


class AuthorizationError(ValueError):
    """Only fixed local labels and HTTP status numbers may be reported."""


def callback(request, state):
    parsed = subprocess.run([Path(__file__).with_name("callback")],
                            input=state.encode()+b"\n"+request, stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, timeout=4, check=True).stdout
    if parsed == b"denied\n":
        raise AuthorizationError("consent denied")
    if not parsed.startswith(b"accepted "):
        raise AuthorizationError("invalid callback or state")
    return parsed[9:-1].decode("ascii")


def reply(conn, status, message, location=None):
    body = ("<!doctype html><html lang=en><meta charset=utf-8><title>Support Inbox</title>"
            "<main><h1>Support Inbox</h1><p>"+message+"</p></main></html>").encode()
    headers = ("HTTP/1.1 "+status+"\r\nContent-Type: text/html; charset=utf-8\r\n"
               "Cache-Control: no-store\r\nReferrer-Policy: no-referrer\r\n"
               "Content-Security-Policy: default-src 'none'; frame-ancestors 'none'\r\n"
               "Connection: close\r\nContent-Length: "+str(len(body))+"\r\n")
    if location:
        headers += "Location: "+location+"\r\n"
    conn.settimeout(2)
    conn.sendall((headers+"\r\n").encode()+body)


def request_bytes(conn, deadline):
    end = min(deadline, time.monotonic()+2)
    data = b""
    while b"\r\n\r\n" not in data and len(data)<16384:
        remaining = end-time.monotonic()
        if remaining<=0:
            break
        conn.settimeout(remaining)
        try:
            part = conn.recv(16384-len(data))
        except (TimeoutError, ConnectionResetError):
            break
        if not part:
            break
        data += part
    return data


def launch(role):
    # Only a non-secret local address reaches process arguments.
    address = "http://localhost:53682/authorize/"+role
    try:
        browser = subprocess.Popen(["/Applications/Firefox.app/Contents/MacOS/firefox",
                                    "-private-window", address], start_new_session=True,
                                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                   stderr=subprocess.DEVNULL, cwd="/")
        try:
            if browser.wait(timeout=0.4):
                raise OSError()
        except subprocess.TimeoutExpired:
            pass
        print(role, "waiting for Dropbox approval in Firefox", flush=True)
    except OSError:
        print(role, "Firefox could not open. Use a private window at",address,flush=True)


@contextlib.contextmanager
def consent(location, state, role):
    deadline = time.monotonic()+300
    with contextlib.ExitStack() as stack:
        listeners = []
        for family, addr in [(socket.AF_INET6, "::1"), (socket.AF_INET, "127.0.0.1")]:
            s = stack.enter_context(socket.socket(family))
            if family == socket.AF_INET6:
                s.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 1)
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            s.bind((addr, 53682))
            s.listen(4)
            listeners.append(s)
        if Path("HALT").exists():
            raise AuthorizationError("owner stop")
        launch(role)
        launched = False
        for _ in range(32):
            while True:
                if Path("HALT").exists():
                    raise AuthorizationError("owner stop")
                remaining = max(0, deadline-time.monotonic())
                ready, _, _ = select.select(listeners, [], [], min(1,remaining))
                if ready or remaining<=1:
                    break
            if not ready or time.monotonic()>=deadline:
                raise AuthorizationError("browser timeout")
            with ready[0].accept()[0] as c:
                request = request_bytes(c, deadline)
                if not request:
                    continue
                first = request.split(b"\r\n",1)[0]
                if not first.startswith(b"GET /dropbox/oauth/callback"):
                    lines = request.split(b"\r\n")
                    hosts = [line.lower() for line in lines if line.lower().startswith(b"host:")]
                    safe_headers = all(re.fullmatch(rb"[A-Za-z0-9_-]+:[ -~]*",line)
                                       and line.partition(b":")[0].lower() not in
                                       (b"content-length",b"transfer-encoding",b"expect",b"upgrade")
                                       for line in lines[1:-2])
                    if (first == ("GET /authorize/"+role+" HTTP/1.1").encode()
                            and safe_headers and hosts == [b"host: localhost:53682"] and not launched
                            and time.monotonic()<deadline and request.endswith(b"\r\n\r\n") and not Path("HALT").exists()):
                        reply(c,"302 Found","Opening Dropbox.",location)
                        launched = True
                    else:
                        with contextlib.suppress(OSError):
                            reply(c,"400 Bad Request","Use the Dropbox approval window opened by Support Inbox.")
                    continue
                try:
                    if not launched or Path("HALT").exists():
                        raise AuthorizationError("unexpected callback")
                    code = callback(request,state)
                    if time.monotonic()>=deadline:
                        raise AuthorizationError("callback timeout")
                    stack.close()
                    yield code
                except BaseException:
                    with contextlib.suppress(OSError):
                        reply(c,"400 Bad Request",role.capitalize()+" authorization failed. Close this tab and return to Support Inbox. Do not retry.")
                    raise
                try:
                    reply(c,"200 OK",role.capitalize()+" authorization verified. You can close this tab. "
                          +("Reader approval opens after the folder check." if role=="writer" else "Return to Support Inbox for delivery results."))
                except OSError:
                    print(role,"verified but browser confirmation could not be displayed",flush=True)
                return
        raise AuthorizationError("browser connection limit")


def authorize(role, cfg):
    scope = "files.metadata.read files.content." + ("write" if role == "writer" else "read")
    verifier, state = secrets.token_urlsafe(64), secrets.token_urlsafe(32)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    base = dict(client_id=cfg["app"], redirect_uri=CALLBACK)
    location = "https://www.dropbox.com/oauth2/authorize?" + url.urlencode(dict(
        **base, response_type="code", state=state, scope=scope, token_access_type="online",
        code_challenge=challenge, code_challenge_method="S256"))
    cfg["stage"]="browser and callback"
    if cfg["live"]:
        flow = consent(location, state, role)
    else:
        request = "GET /dropbox/oauth/callback?code="+role+"&state="+state+" HTTP/1.1\r\nHost: localhost:53682\r\n\r\n"
        flow = contextlib.nullcontext(callback(request.encode(), state))
    with flow as code:
        cfg["stage"]="token exchange (issuance uncertain)"
        return redeem(cfg,base,code,verifier,scope)


def redeem(cfg,base,code,verifier,scope):
    body = url.urlencode(dict(**base, code=code, grant_type="authorization_code", code_verifier=verifier)).encode()
    require(len(body) < 16384 and not Path("HALT").exists())
    data = decode(exchange(cfg,API, "/oauth2/token", body,
                        {"Content-Type": "application/x-www-form-urlencoded"}, 65536)[0])
    cfg["stage"]="token format or lifetime"
    require(data["token_type"].lower()=="bearer" and "refresh_token" not in data)
    cfg["stage"]="account identity"
    require(data["account_id"] == cfg["account"])
    cfg["stage"]="grant scope"
    require(sorted(data["scope"].split()) == sorted(scope.split()))
    cfg["stage"]="token lifetime or format"
    require(type(data["expires_in"]) is int and 3600 <= data["expires_in"] <= 14400)
    require(re.fullmatch(r"[!-~]{16,8192}", data["access_token"]))
    return data["access_token"], data["expires_in"]


def mock_file(path):
    return Path("mock") / sha(path.encode())


def role_main(pipe, role, cfg):
    try:
        require(role in ("writer","reader"))
        cfg["remaining"] = dict(oauth=1,folder=1,**({"link":6} if role=="writer" else {"metadata":6,"download":6}))
        token, ttl = authorize(role, cfg)
        expires = time.time()+ttl
        pipe.send((sha(token.encode()), expires))
        # Keep authority in this process and bound operations by construction.
        def api(route, obj, limit=65536):
            require(time.time()+30 < min(expires, cfg["end"]))
            return decode(exchange(cfg,API, "/2/files/"+route, json.dumps(obj).encode(),
                                {"Authorization":"Bearer "+token,"Content-Type":"application/json"}, limit)[0])
        cfg["stage"]="qualification folder metadata"
        folder = api("get_metadata", {"path":ROOT})
        require(folder[".tag"]=="folder" and re.fullmatch(r"id:[a-zA-Z0-9_-]{5,128}",folder["id"]) and folder["path_display"]==ROOT)
        pipe.send(sha(folder["id"].encode()))
        cfg["stage"]="delivery"
        seen = set()
        if role == "writer":
            import runpy
            valid_link = runpy.run_path(str(Path(__file__).with_name("producer.py")))["valid_link"]
            issued = set()
        for index in range(3):
            stem, sizes, hashes = pipe.recv()
            require(stem not in seen)
            seen.add(stem)
            paths = names(stem,index)
            require(len(sizes)==2 and all(0<n<=cap for n,cap in zip(sizes,MAX)))
            if role == "writer":
                links = []
                for path in paths:
                    require(time.time()+30 < min(expires,cfg["end"]-3600) and not Path("HALT").exists())
                    spec = dict(duration=1800,commit_info=dict(path=path,mode="add",strict_conflict=True,autorename=False))
                    link = api("get_temporary_upload_link",spec)["link"]
                    require(valid_link(link) and sha(link.encode()) not in issued)
                    issued.add(sha(link.encode()))
                    links.append(link)
                pipe.send(links)
            else:
                for path, size in zip(paths,sizes):
                    require(pipe.recv()==path)
                    meta = api("get_metadata", {"path":path})
                    require(meta["content_hash"]==hashes[paths.index(path)])
                    require(meta[".tag"]=="file" and meta["path_display"]==path and meta["size"]==size)
                    require(re.fullmatch("[a-f0-9]{9,64}",meta["rev"]) and meta["id"].startswith("id:"))
                    require(time.time()+30<min(expires,cfg["end"]))
                    body, result = exchange(cfg,CONTENT,"/2/files/download",b"",{
                        "Authorization":"Bearer "+token,
                        "Dropbox-API-Arg":json.dumps({"path":"rev:"+meta["rev"]})},size)
                    observed = decode(result)
                    require(observed.get(".tag","file")=="file")
                    require(all(observed[k]==meta[k] for k in ("path_display","size","id","rev","content_hash")))
                    require(len(body)==size and content_hash(body)==meta["content_hash"])
                    pipe.send((meta["rev"],meta["id"],body))
        require(not any(cfg["remaining"].values()))
    except BaseException as error:
        if cfg["live"]:
            detail = str(error) if type(error) is AuthorizationError else type(error).__name__
            stage = cfg.get("stage","setup")
            print("STOP", role, stage, detail, flush=True)
            with contextlib.suppress(OSError):
                pipe.send(dict(stopped=True,role=role,stage=stage,reason=detail))
        raise SystemExit(1) from None
    finally:
        pipe.close()
