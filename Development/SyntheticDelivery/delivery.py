"""Request 1 supervisor. The default entry point is network-denied rehearsal."""
import datetime
import select
from types import SimpleNamespace
import io
import json
import multiprocessing
import os
from pathlib import Path
import runpy
import secrets
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import time
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parent))
import provider as api
from provider import require, sha, decode

BASE = Path(__file__).resolve().parent
KEY = "wsprrypi-bundle-2099-01"
ISSUE = "https://github.com/WsprryPi/WsprryPi/issues/477"
KINDS = ("issue", "followup", "direct")
DENY = ["/usr/bin/sandbox-exec","-p","(version 1)(allow default)(deny network*)"]


def make_pair(kind, recipient):
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    case = "-".join(secrets.token_hex(2).upper() for _ in range(3))
    artifact = secrets.token_hex(16)
    folder = Path.cwd()/artifact
    folder.mkdir(mode=0o700)
    url = ISSUE if kind=="issue" else None
    payload = kind.encode()+secrets.token_bytes(65536)
    context = dict(kind="existing_github_issue" if url else "no_github",issue_url=url,
                   problem_description=None if url else "Synthetic "+kind,
                   contact=None if url else "test@example.invalid")
    manifest = dict(schema_version=1,contract_version=1,project_id="wsprrypi",
                    project_version="0.0.0-test",case_id=case,created_at_utc=stamp,
                    collection_options=dict(configuration_files_included=False,
                        full_logs_included=False,i2c_probe_requested=False),
                    privacy_categories=[],collection_warnings=[],support_context=context,
                    files=[dict(path="sample.bin",size=len(payload),sha256=sha(payload))])
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream,mode="w:gz") as tar:
        for name,data in [("sample.bin",payload),("manifest.json",json.dumps(manifest).encode())]:
            member = tarfile.TarInfo("bundle/"+name)
            member.size = len(data)
            tar.addfile(member,io.BytesIO(data))
    raw = stream.getvalue()
    cipher = subprocess.check_output([BASE/"age","-r",recipient],input=raw,stderr=subprocess.DEVNULL)
    stem = f"wsprrypi-support-{case}-{artifact}"
    encrypted,sidecar = [folder/(stem+suffix) for suffix in api.SUFFIX]
    archive = folder/(stem+".tar.gz")
    meta = dict(schema_version=1,project_id="wsprrypi",case_id=case,artifact_id=artifact,
                created_at_utc=stamp,archive_filename=archive.name,archive_size=len(raw),
                archive_sha256=sha(raw),encrypted_filename=encrypted.name,encrypted_size=len(cipher),
                encrypted_sha256=sha(cipher),bundle_encryption_key_id=KEY,issue_url=url,
                upload_state="encrypted_artifact_downloaded")
    receipt = (json.dumps(meta)+"\n").encode()
    require(0<len(cipher)<=api.MAX[0] and 0<len(receipt)<=api.MAX[1])
    for path,data in [(archive,raw),(encrypted,cipher),(sidecar,receipt)]:
        path.write_bytes(data)
        path.chmod(0o400)
    return meta, encrypted, sidecar


def inspect(pair, bodies, identity, live):
    meta,encrypted,sidecar = pair
    for name,data,original in zip(("received.age","received.json"),bodies,(encrypted,sidecar)):
        require(data == original.read_bytes() and sha(data)==sha(original.read_bytes()))
        Path(name).write_bytes(data)
    result = subprocess.run((DENY if live else [])+[str(BASE/"inspect"),sha((BASE/"age").read_bytes()),
        "issue" if meta["issue_url"] else "pin", meta["case_id"],meta["archive_sha256"]],
        input=identity,timeout=60,env={"HOME":str(Path.cwd()),
        "TMPDIR":str(Path.cwd())+"/","PATH":"/usr/bin:/bin"},stderr=subprocess.DEVNULL)
    require(result.returncode==0)


def journal(**row):
    with open("evidence.jsonl","a") as f:
        f.write(json.dumps(row)+"\n")
        f.flush()
        os.fsync(f.fileno())


def check_window(cfg):
    require(time.time()+60 < cfg["end"]-3600 and time.monotonic()<cfg["until"]-3660)
    require(not Path("HALT").exists() and time.time()+180<cfg.get("validUntil",cfg["end"]))


def read(pipe,seconds=60):
    require(pipe.poll(seconds))
    result = pipe.recv()
    if isinstance(result,dict) and result.get("stopped") is True:
        journal(**result)
        raise ValueError("grant worker stopped")
    return result


def deliver(cfg,pipes,proc,pair,kind,index,uploader,identity,seen):
    meta,encrypted,sidecar=pair
    wire=[encrypted.read_bytes(),sidecar.read_bytes()]
    sizes=list(map(len,wire))
    def send(obj):
        proc.stdin.write(json.dumps(obj)+"\n")
        proc.stdin.flush()
    def receive():
        require(select.select([proc.stdout],[],[],15)[0])
        return decode(proc.stdout.readline(8192))
    require(0 < sizes[0] <= api.MAX[0] and 0 < sizes[1] <= api.MAX[1])
    require(sha(wire[0])==meta["encrypted_sha256"] and decode(wire[1])==meta)
    check_window(cfg)
    send(dict(kind=kind,caseID=meta["case_id"],artifact=meta["artifact_id"]))
    pin = None if index==0 else receive()["pin"]
    writer,reader=pipes
    paths,links=[],[]
    attempted=0
    class Connection:
        def __init__(self, host, timeout):
            self.host=host
        def request(self,method,target,data,headers):
            nonlocal attempted
            require(method=="POST")
            check_window(cfg)
            if not paths:
                require(self.host=="support.wsprrypi.net" and headers["Content-Type"]=="application/json")
                send({"target":target,"body":data.decode()})
                if not index:
                    require(receive()=={"lookup":477})
                    send(api.github(cfg))
                stem=receive()["stem"]
                paths.extend(api.names(stem,index))
                require(not seen.intersection(paths))
                seen.update(paths)
                journal(kind=kind,stem=stem,case=meta["case_id"],artifact=meta["artifact_id"],
                        localIssue=477 if index<2 else None,linkExposureUntil=time.time()+1860)
                writer.send((stem,sizes,list(map(api.content_hash,wire))))
                links.extend(read(writer))
                require(len(links)==2 and len(set(links))==2)
                for link in links:
                    require(uploader["valid_link"](link) and sha(link.encode()) not in seen)
                    seen.add(sha(link.encode()))
                reader.send((stem,sizes,list(map(api.content_hash,wire))))
                self.data=json.dumps(dict(zip(("bundle","receipt"),links))).encode()
                return
            n=attempted
            require(n<2 and self.host==api.CONTENT and "https://"+self.host+target==links[n])
            require(data==wire[n] and len(data)<=api.MAX[n] and headers=={"Content-Type":"application/octet-stream"})
            journal(attempt=paths[n],size=len(data),digest=sha(data))
            attempted+=1
            self.data=api.exchange(cfg,api.CONTENT,target,data,headers,16384)[0]
            require(decode(self.data)["content-hash"]==api.content_hash(data))
        def getresponse(self):
            self.status=200
            return self
        def read(self,maximum):
            require(len(self.data)<maximum)
            return self.data
        def close(self):
            pass
    try:
        transport = SimpleNamespace(client=SimpleNamespace(HTTPSConnection=Connection))
        with patch.dict(uploader["post"].__globals__, {"http": transport}):
            origin=uploader["DIRECT_ORIGIN"]
            if index==1:
                uploader["upload_pair"](origin,None,encrypted,sidecar,uploader["hashes"](wire[0]),wire[1],pin)
            else:
                args=dict(receipt=wire[1].decode(),issue=meta["issue_url"],case=meta["case_id"],
                          job=meta["artifact_id"],directory=str(encrypted.parent),key=KEY,
                          expires="2099-01-01T00:00:00Z")
                if pin:
                    args["invitation_pin"]=pin
                uploader["transfer"](origin,*uploader["approved_pair"](args))
        require(attempted==2)
    finally:
        # Even after an ambiguous POST, read only attempted names once. No new links.
        bodies=[]
        for path in paths[:attempted]:
            reader.send(path)
            revision,object_id,body=read(reader)
            require(revision not in seen and object_id not in seen)
            seen.update([revision,object_id])
            journal(observed=path,revision=revision,size=len(body))
            bodies.append(body)
    inspect(pair,bodies,identity,cfg["live"])
    journal(verified=kind)
    send({"verified":True})
    print("PASS",kind,"encrypted pair, receipt, decryption and archive",sum(sizes),flush=True)


def campaign(cfg):
    os.umask(0o077)
    cfg["remaining"]=dict(issue=1,upload=6)
    print("Reserved requests and application bytes",*api.reserve(),flush=True)
    work=Path(tempfile.mkdtemp(prefix="si-pairs.",dir="/private/tmp"))
    print("Private workspace",work,flush=True)
    os.chdir(work)
    if not cfg["live"]:
        Path("mock").mkdir()
    identity=subprocess.check_output([BASE/"age-keygen","-pq=false"],stderr=subprocess.DEVNULL)
    recipient=subprocess.check_output([BASE/"age-keygen","-y"],input=identity).decode().strip()
    key=identity.splitlines()[-1]
    pairs=[make_pair(kind,recipient) for kind in KINDS]
    uploader=runpy.run_path(str(BASE/"producer.py"))
    for f in ["direct.mjs","invitations.mjs","issuer.mjs"]:
        shutil.copyfile(BASE/f,f)
    children,pipes,seen=[],[],set()
    proc=None
    success=False
    try:
        ctx=multiprocessing.get_context("spawn")
        for role in ["writer","reader"]:
            check_window(cfg)
            parent,child=ctx.Pipe()
            worker=ctx.Process(target=api.role_main,args=(child,role,cfg))
            worker.start()
            child.close()
            children.append(worker)
            pipes.append(parent)
            digest,expires=read(parent,360)
            journal(role=role,expires=expires)
            require(digest not in seen)
            seen.add(digest)
            cfg["validUntil"]=min(cfg.get("validUntil",expires),expires)
            identity_digest = read(parent)
            require(isinstance(identity_digest,str) and len(identity_digest)==64)
            if role=="writer":
                expected_folder = identity_digest
            else:
                if identity_digest!=expected_folder:
                    journal(stopped=True,stage="folder comparison",reason="folder IDs differ")
                    print("STOP qualification folder IDs differ",flush=True)
                    raise ValueError("folder mismatch")
                print("Both qualification folder IDs matched",flush=True)
        proc=subprocess.Popen((DENY if cfg["live"] else [])+["/opt/homebrew/bin/node","issuer.mjs"],text=True,
                              stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
        for i,kind in enumerate(KINDS):
            deliver(cfg,pipes,proc,pairs[i],kind,i,uploader,key,seen)
        require(not any(cfg["remaining"].values()) and select.select([proc.stdout],[],[],15)[0])
        require(decode(proc.stdout.readline(256))=={"complete":True})
        proc.stdin.close()
        require(proc.wait(timeout=10)==0)
        for worker in children:
            worker.join(10)
            require(worker.exitcode==0)
        print("PASS all three paths, six objects,",sum(p.stat().st_size for _,a,b in pairs for p in (a,b)),"bytes",flush=True)
        success=True
    finally:
        if proc and proc.poll() is None:
            proc.kill()
            proc.wait()
        for pipe in pipes:
            pipe.close()
        for worker in children:
            worker.join(1)
            if worker.is_alive():
                worker.terminate()
                worker.join()
        if cfg["live"]:
            journal(outcome="verified" if success else "stopped", localTokens="discarded",
                    revocation="shared registration, retain expiry boundary")
        if success or not cfg["live"]:
            if success and cfg["live"]:
                shutil.copyfile("evidence.jsonl",BASE/"closed.jsonl")
            os.chdir(BASE)
            shutil.rmtree(work)


def offline():
    with socket.socket() as s:
        require(s.connect_ex(("127.0.0.1",1)) in (1,13))
    campaign(dict(live=False,app="fixture",account="fixture",
                  end=time.time()+14400,until=time.monotonic()+14400))


if __name__=="__main__":
    require(len(sys.argv)==1)
    offline()
