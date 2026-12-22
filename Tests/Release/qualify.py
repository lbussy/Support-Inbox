"""Build two private, unsigned test archives. Never install or publish them."""
import base64
import hashlib
import os
from pathlib import Path
import plistlib
import shutil
import stat
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
NAME = "Support Inbox"
BUNDLE = NAME + ".app"
BINARY = "Contents/MacOS/" + NAME
FILES = {BINARY, "Contents/Info.plist", "Contents/PkgInfo", "Contents/Resources/AppIcon.icns"}
POLICY = "(version 1)(allow default)(deny network*)"


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify(bundle):
    entries = list(bundle.rglob("*"))
    require(not any(p.is_symlink() for p in entries), "Unexpected bundle link")
    files = {str(p.relative_to(bundle)) for p in entries if not p.is_dir()}
    require(files == FILES and all((bundle / f).is_file() for f in FILES), "Unexpected bundle contents")
    info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    require(info["CFBundleIdentifier"] == "local.development.SupportInbox"
            and info["CFBundleExecutable"] == NAME and info["LSMinimumSystemVersion"] == "14.0",
            "Review bundle identity and deployment target")
    binary = bundle / BINARY
    require(os.access(binary, os.X_OK), "Lost executable mode")
    deps = subprocess.check_output(["otool", "-L", binary], text=True).splitlines()[1:]
    require(deps and all(line.strip().startswith(("/System/Library/", "/usr/lib/")) for line in deps),
            "Review runtime dependencies")
    return {name: digest(bundle / name) for name in sorted(FILES)}


def smoke(bundle):
    def probe(flag, data=b""):
        return subprocess.run(["sandbox-exec", "-p", POLICY, bundle / BINARY, flag],
                              input=data, capture_output=True, timeout=15)
    for flag in ["--shell-check", "--check-external-projects"]:
        result = probe(flag)
        require(result.returncode == 2 and b"Debug build" in result.stderr, "Unexpected probe status")
    png = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==")
    good = probe("--decode-static-png", png)
    require(good.returncode == 0 and good.stdout == bytes([0, 1, 0, 1, 255, 0, 0, 255]), "PNG probe failed")
    bad = probe("--decode-static-png", png[:-4])
    require(bad.returncode == 1 and not bad.stdout, "Truncated image accepted")


def build(work):
    work.mkdir()
    source = work / "source"
    for name in ["App", "Packages"]:
        shutil.copytree(ROOT / name, source / name, symlinks=True,
                        ignore=shutil.ignore_patterns(".build", "xcuserdata", ".DS_Store"))
    require(not any(p.is_symlink() for p in source.rglob("*")), "Unexpected source link")
    derived = work / "derived"
    with (work / "build.log").open("w") as log:
        subprocess.run(["xcodebuild", "-project", "App/Support Inbox.xcodeproj", "-scheme", NAME,
                        "-configuration", "Release", "-destination", "platform=macOS,arch=arm64",
                        "-derivedDataPath", derived, "-disableAutomaticPackageResolution", "-skipPackageUpdates",
                        "OTHER_LDFLAGS=$(inherited) -Wl,-S",
                        "CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "build"],
                       cwd=source, stdout=log, stderr=subprocess.STDOUT, check=True)
    bundle = derived / "Build/Products/Release" / BUNDLE
    verify(bundle)
    # Remove local source and object paths before packaging. Never strip a signed distribution build.
    subprocess.run(["xcrun", "strip", "-S", bundle / BINARY], check=True)
    manifest = verify(bundle)
    for path in (source, derived, Path.home()):
        require(os.fsencode(path) not in (bundle / BINARY).read_bytes(), "Local path in executable")
    archive = work / "UNSIGNED-local-test.zip"
    with zipfile.ZipFile(archive, "x") as out:
        for name in manifest:
            info = zipfile.ZipInfo(BUNDLE + "/" + name)
            info.create_system = 3
            info.external_attr = (stat.S_IFREG | (0o755 if name == BINARY else 0o644)) << 16
            out.writestr(info, (bundle / name).read_bytes())
    print(work.name, manifest, digest(archive), flush=True)
    return archive, manifest


def install(archive, manifest, destination):
    subprocess.run(["ditto", "-x", "-k", archive, destination], check=True)
    require(verify(destination / BUNDLE) == manifest, "Round trip changed the bundle")
    smoke(destination / BUNDLE)


if __name__ == "__main__":
    os.umask(0o077)
    output = Path(tempfile.mkdtemp(prefix="support-release-", dir="/private/tmp"))
    print("Private test output", output, flush=True)
    first, original = build(output / "first")
    second, rebuilt = build(output / "independent")
    require(first.read_bytes() == second.read_bytes(), "Builds differ")
    destination = output / "install"
    install(first, original, destination)
    moved = output / "previous"
    destination.rename(moved)
    install(second, rebuilt, destination)
    require(verify(moved / BUNDLE) == original, "Original installation changed")
    print("Unsigned archive comparison, replacement and offline probes passed")
