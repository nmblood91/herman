"""Turn built .deb files into a signed apt repository, ready to upload.

    python deploy/package/publish_apt.py --repo ../herman-apt --key <KEYID> build/package/out/*.deb

--repo is a local folder mirroring what is served at https://apt.hermantherobot.com.
Keep it between releases: every package already in its pool stays listed, so
an older version can still be installed by number. Afterwards upload the whole
folder (see deploy/package/README.md).

Signing happens here, on the machine holding the key, and nowhere else: CI
builds the package but never sees the key. That key is what every planter
trusts for its updates.

Standard library only, plus gpg on the PATH (Git for Windows ships one), so
this runs on Windows as well as Linux. The suite is the Debian codename each
package was built for, taken from its file name, because a package built for
one release's Python does not run on another.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import lzma
import re
import shutil
import subprocess
import sys
import tarfile
from datetime import datetime, timezone
from pathlib import Path

COMPONENT = "main"
ARCH = "arm64"


def name_pattern(arch: str) -> re.Pattern:
    return re.compile(rf"^greenthumb_(?P<version>[^_]+)_(?P<suite>[a-z]+)_{arch}\.deb$")


NAME = name_pattern(ARCH)


def control_fields(deb: Path) -> str:
    """The package's control file, read straight out of the ar archive."""
    data = deb.read_bytes()
    if not data.startswith(b"!<arch>\n"):
        raise ValueError(f"{deb.name} is not a .deb")
    at = 8
    while at < len(data):
        header = data[at:at + 60]
        name = header[:16].decode().strip().rstrip("/")
        size = int(header[48:58].decode().strip())
        body = data[at + 60:at + 60 + size]
        if name.startswith("control.tar"):
            if name.endswith(".xz"):
                body = lzma.decompress(body)
            elif name.endswith(".gz"):
                body = gzip.decompress(body)
            elif name != "control.tar":
                raise ValueError(f"{deb.name}: {name} is not xz; build with build-deb.sh")
            with tarfile.open(fileobj=io.BytesIO(body)) as tar:
                member = next(m for m in tar.getmembers() if m.name.lstrip("./") == "control")
                return tar.extractfile(member).read().decode().strip()
        at += 60 + size + (size % 2)
    raise ValueError(f"{deb.name} has no control file")


def packages_entry(deb: Path, repo: Path) -> str:
    data = deb.read_bytes()
    return "\n".join([
        control_fields(deb),
        f"Filename: {deb.relative_to(repo).as_posix()}",
        f"Size: {len(data)}",
        f"MD5sum: {hashlib.md5(data).hexdigest()}",
        f"SHA256: {hashlib.sha256(data).hexdigest()}",
    ])


def _order(char: str) -> int:
    # dpkg's ordering within the non-digit runs: ~ before everything, even the
    # end of the string, then letters, then everything else.
    if char == "~":
        return -1
    if char.isalpha():
        return ord(char)
    return ord(char) + 256


def _compare_part(a: str, b: str) -> int:
    """dpkg's comparison of one upstream version or revision."""
    while a or b:
        a_text = re.match(r"\D*", a).group()
        b_text = re.match(r"\D*", b).group()
        a, b = a[len(a_text):], b[len(b_text):]
        for i in range(max(len(a_text), len(b_text))):
            ca = _order(a_text[i]) if i < len(a_text) else 0
            cb = _order(b_text[i]) if i < len(b_text) else 0
            if ca != cb:
                return -1 if ca < cb else 1
        a_num = re.match(r"\d*", a).group()
        b_num = re.match(r"\d*", b).group()
        a, b = a[len(a_num):], b[len(b_num):]
        if int(a_num or 0) != int(b_num or 0):
            return -1 if int(a_num or 0) < int(b_num or 0) else 1
    return 0


def version_key(version: str):
    """Sorts versions the way apt does: 0.1.0~git... before 0.1.0."""
    import functools

    @functools.total_ordering
    class Key:
        def __init__(self, v: str):
            epoch, _, rest = v.rpartition(":") if ":" in v else ("0", "", v)
            upstream, _, revision = rest.rpartition("-") if "-" in rest else (rest, "", "")
            self.parts = (int(epoch or 0), upstream, revision)

        def __eq__(self, other):
            return self._cmp(other) == 0

        def __lt__(self, other):
            return self._cmp(other) < 0

        def _cmp(self, other):
            if self.parts[0] != other.parts[0]:
                return -1 if self.parts[0] < other.parts[0] else 1
            return _compare_part(self.parts[1], other.parts[1]) or _compare_part(self.parts[2], other.parts[2])

    return Key(version)


def gpg_path(path: Path) -> str:
    """A path as gpg reads it. Git for Windows' gpg is an MSYS program, which
    takes /c/Users/..., and reads C:\\Users\\... as a relative path."""
    if sys.platform == "win32" and shutil.which("cygpath"):
        return subprocess.run(["cygpath", "-u", str(path)], capture_output=True, text=True, check=True).stdout.strip()
    return str(path)


def gpg(*args: str) -> None:
    subprocess.run(["gpg", "--batch", "--yes", *args], check=True)


def publish_suite(repo: Path, suite: str, key: str) -> None:
    pool = repo / "pool" / suite
    debs = sorted(pool.glob("*.deb"))
    entries = "\n\n".join(packages_entry(deb, repo) for deb in debs) + "\n"

    dist = repo / "dists" / suite
    binary = dist / COMPONENT / f"binary-{ARCH}"
    binary.mkdir(parents=True, exist_ok=True)
    raw = entries.encode()
    (binary / "Packages").write_bytes(raw)
    # mtime 0, so republishing unchanged packages gives byte-identical files.
    (binary / "Packages.gz").write_bytes(gzip.compress(raw, mtime=0))

    files = [binary / "Packages", binary / "Packages.gz"]
    lines = [
        "Origin: Herman",
        "Label: Herman",
        f"Suite: {suite}",
        f"Codename: {suite}",
        f"Date: {datetime.now(timezone.utc).strftime('%a, %d %b %Y %H:%M:%S UTC')}",
        f"Architectures: {ARCH}",
        f"Components: {COMPONENT}",
        "Description: Herman planter software",
        "SHA256:",
    ]
    for path in files:
        data = path.read_bytes()
        lines.append(f" {hashlib.sha256(data).hexdigest()} {len(data):>10} {path.relative_to(dist).as_posix()}")
    release = dist / "Release"
    release.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    gpg("--local-user", key, "--clearsign", "--digest-algo", "SHA512",
        "-o", gpg_path(dist / "InRelease"), gpg_path(release))
    gpg("--local-user", key, "--armor", "--detach-sign", "--digest-algo", "SHA512",
        "-o", gpg_path(dist / "Release.gpg"), gpg_path(release))

    # The newest under a fixed name, for the one manual download a new
    # planter needs before apt takes over.
    newest = max(debs, key=lambda deb: version_key(NAME.match(deb.name)["version"]))
    shutil.copyfile(newest, repo / f"greenthumb_latest_{suite}_{ARCH}.deb")
    print(f"{suite}: {len(debs)} package(s), latest {newest.name}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--repo", required=True, type=Path, help="local mirror of the apt site")
    parser.add_argument("--key", required=True, help="the signing key's ID or fingerprint")
    parser.add_argument("debs", nargs="*", type=Path, help=".deb files to add")
    # Only for testing the update path on a PC with an amd64 test build; a
    # planter is arm64 and nothing else is ever published.
    parser.add_argument("--arch", default="arm64", help=argparse.SUPPRESS)
    args = parser.parse_args()
    global ARCH, NAME
    ARCH, NAME = args.arch, name_pattern(args.arch)

    repo = args.repo.resolve()
    suites = {path.name for path in (repo / "pool").glob("*") if path.is_dir()}
    for deb in args.debs:
        match = NAME.match(deb.name)
        if not match:
            print(f"Not a build-deb.sh package name: {deb.name}", file=sys.stderr)
            return 1
        control_fields(deb)  # refuse anything unreadable before touching the repo
        target = repo / "pool" / match["suite"] / deb.name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(deb, target)
        suites.add(match["suite"])
    if not suites:
        print("Nothing to publish: no packages given and none in the pool.", file=sys.stderr)
        return 1

    for suite in sorted(suites):
        publish_suite(repo, suite, args.key)
    # Binary, not armored: what Signed-By in the package's apt source expects.
    with open(repo / "herman-archive-keyring.gpg", "wb") as keyring:
        subprocess.run(["gpg", "--export", args.key], check=True, stdout=keyring)
    print(f"Ready to upload: {repo}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
