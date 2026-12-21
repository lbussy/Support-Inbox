"""Inert provider double. Activated only by the network-denied rehearsal."""
import json
import secrets
import urllib.parse as url
from provider import API, CONTENT, ROOT, GITHUB, content_hash, decode, mock_file, require, sha


def exchange(host, path, body, headers, limit):
    result = None
    if host=="api.github.com":
        require(body is None and path==GITHUB and "Authorization" not in headers)
        item=dict(id=100477,number=477,state="open",url="https://api.github.com"+path,
                  repository_url="https://api.github.com/repos/WsprryPi/WsprryPi")
    elif host==API and path=="/oauth2/token":
        args=url.parse_qs(body.decode(),strict_parsing=True)
        role=args["code"][0]
        require(role in ("reader","writer") and args["client_id"]==["fixture"])
        require(args["grant_type"]==["authorization_code"] and len(args["code_verifier"][0])>=43)
        item=dict(token_type="bearer",account_id="fixture",expires_in=14400,
                  scope="files.metadata.read files.content."+("write" if role=="writer" else "read"),
                  access_token=role+"-"+secrets.token_hex(24))
    elif host==CONTENT and path.startswith("/apitul/"):
        require("Authorization" not in headers and headers["Content-Type"]=="application/octet-stream")
        slot=path.split("/")[-1]
        require(len(slot)==64 and int(slot,16)>=0)
        with mock_file_by_slot(slot).open("xb") as f:
            f.write(body)
        item={"content-hash":content_hash(body)}
    else:
        writer=headers["Authorization"].startswith("Bearer writer-")
        require(writer or headers["Authorization"].startswith("Bearer reader-"))
        if host==CONTENT:
            require(not writer and path=="/2/files/download" and body==b"")
            rev=decode(headers["Dropbox-API-Arg"])["path"]
            require(rev.startswith("rev:"))
            info=decode(mock_file(rev).read_bytes())
            data=mock_file(info["path_display"]).read_bytes()
            require(len(data)<=limit)
            return data,json.dumps(info)
        require(host==API)
        args=decode(body)
        if path=="/2/files/get_metadata":
            name=args["path"]
            if name==ROOT:
                item={".tag":"folder","id":"id:offline","path_display":ROOT}
            else:
                require(not writer and name.startswith(ROOT+"/"))
                data=mock_file(name).read_bytes()
                item={".tag":"file","path_display":name,"size":len(data),"rev":sha(data)[:16],
                      "content_hash":content_hash(data),"id":"id:"+sha(name.encode())}
                mock_file("rev:"+item["rev"]).write_text(json.dumps(item))
        else:
            require(writer and path=="/2/files/get_temporary_upload_link")
            name=args["commit_info"]["path"]
            require(name.startswith(ROOT+"/") and args==dict(duration=1800,commit_info=dict(
                path=name,mode="add",strict_conflict=True,autorename=False)))
            item={"link":"https://content.dropboxapi.com/apitul/"+sha(name.encode())}
    data=json.dumps(item).encode()
    require(len(data)<=limit)
    return data,result


def mock_file_by_slot(slot):
    return mock_file("").parent/slot
