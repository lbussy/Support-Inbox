"""External entry point. Never invoked by prepare.sh or the offline suite."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import time


def main():
    os.umask(0o077)
    base = Path(__file__).resolve().parent
    if (sys.argv[1:] != ["delivery-request-1"] or not sys.flags.isolated
            or base != Path.cwd() or not re.fullmatch(r"/private/tmp/si-delivery\.[a-zA-Z0-9]{8}", str(base))
            or base.stat().st_mode & 0o077 or base.stat().st_uid != os.getuid()):
        raise ValueError()
    # Receive non-secret Gate C identifiers through private stdin. Never accept
    # tokens or credentials from the operator or a persistent Dropbox profile.
    cfg = json.loads(sys.stdin.buffer.readline(2048))
    if set(cfg) != {"app","account","started","reviewed","scopeConfirmed"}:
        raise ValueError()
    if (cfg["scopeConfirmed"] is not True or not re.fullmatch("[a-zA-Z0-9]{8,64}",cfg["app"])
            or not re.fullmatch("dbid:[a-zA-Z0-9_-]{8,128}",cfg["account"])
            ):
        raise ValueError()
    manifest = Path("SHA256SUMS").read_bytes()
    if hashlib.sha256(manifest).hexdigest()!=cfg["reviewed"]:
        raise ValueError()
    for line in manifest.decode().splitlines():
        digest,name=line.split("  ",1)
        if Path(name).is_symlink() or hashlib.sha256(Path(name).read_bytes()).hexdigest()!=digest:
            raise ValueError()
    now=time.time()
    if type(cfg["started"]) is not int or not 0 <= now-cfg["started"] < 10800:
        raise ValueError()
    end=cfg["started"]+14400
    with open("spent","x") as f:
        f.write(str(cfg["started"]))
        f.flush()
        os.fsync(f.fileno())
    sys.path.insert(0,str(base))
    from delivery import campaign
    campaign(dict(cfg,live=True,end=end,until=time.monotonic()+end-now))


if __name__=="__main__":
    try:
        main()
    except BaseException:
        print("STOP. Preserve local evidence and reconcile attempted names. Do not replay.")
        sys.exit(1)
