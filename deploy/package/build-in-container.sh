#!/usr/bin/env bash
# The half of build-deb.sh that runs inside an arm64 Debian container, the same
# release Raspberry Pi OS is built on. Do not run it by hand: build-deb.sh sets
# the environment, unpacks the commit being built at /src with the frontend
# already built, and mounts the output folder at /out.
#
# Everything is built here, at the path it runs from on the Pi, so the
# package unpacks into a working planter with nothing left to download or
# compile: both Python environments and Klipper's C helper are finished here.
set -euo pipefail

: "${VERSION:?}" "${COMMIT:?}" "${BUILT_AT:?}" "${APT_URL:?}" "${MAINTAINER:?}"
SRC=/src  # unpacked from the git archive by build-deb.sh
OUT=/out
APP=/opt/greenthumb
ROOT=/work/root

export DEBIAN_FRONTEND=noninteractive
export PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1 PIP_ROOT_USER_ACTION=ignore
apt-get update -q
# gcc and the headers: Klipper's C helper, and the few Python packages that
# ship no arm64 wheel (markupsafe 1.1.1, python-can). sudo for visudo.
apt-get install -y -q --no-install-recommends \
  python3 python3-venv python3-dev build-essential libffi-dev \
  git ca-certificates sudo >/dev/null

# In a subshell: os-release sets VERSION too, which would replace ours.
CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
# arm64 for a real package. Anything else is a test of these steps, and says
# so in its name and control file, where publish_apt.py refuses it.
ARCH=$(dpkg --print-architecture)
PY=$(python3 -c 'import sys; print(f"{sys.version_info[0]}.{sys.version_info[1]}")')
# The venvs link to this exact interpreter, not to whatever python3 becomes.
PYTHON=/usr/bin/python$PY
echo "Building greenthumb $VERSION for Debian $CODENAME $ARCH, Python $PY"

rm -rf "$APP" /work
mkdir -p "$APP" /work

# --- GreenThumb ------------------------------------------------------------

cp -r "$SRC/greenthumb" "$APP/"
mkdir -p "$APP/frontend"
cp -r "$SRC/frontend/dist" "$APP/frontend/dist"
mkdir -p "$APP/deploy/klipper" "$APP/deploy/pi"
cp "$SRC"/deploy/klipper/{KLIPPER_COMMIT,make-printer-cfg.py,printer.cfg.example} "$APP/deploy/klipper/"
for board in "$SRC"/deploy/klipper/*/klipper.config; do
  cp -r "$(dirname "$board")" "$APP/deploy/klipper/"
done
cp "$SRC/deploy/pi/send-gcode.py" "$APP/deploy/pi/"
cp "$SRC"/{requirements.txt,pyproject.toml,LICENSE,.env.example} "$APP/"

"$PYTHON" -m venv "$APP/.venv"
"$APP/.venv/bin/pip" install -q --upgrade pip
"$APP/.venv/bin/pip" install -q -r "$SRC/requirements.txt"
# On the path the way an editable install would put it, rather than installed
# into site-packages: greenthumb/paths.py finds BUILD_INFO.json beside the
# code, so the code has to stay in /opt/greenthumb.
echo "$APP" >"$APP/.venv/lib/python$PY/site-packages/greenthumb.pth"

# The whole suite, on the Python that ships and the same pinned packages. In
# its own environment, because two tests drive the API through FastAPI's
# TestClient, which needs httpx, and httpx has no business on a planter. A copy
# of the source, so nothing the tests write lands in the mounted one.
cp -r "$SRC" /work/tests-src
"$PYTHON" -m venv /work/test-env
/work/test-env/bin/pip install -q -r "$SRC/requirements.txt" httpx
(cd /work/tests-src && PYTHONDONTWRITEBYTECODE=1 /work/test-env/bin/python tests/run_all.py)

# --- Klipper ---------------------------------------------------------------

KLIPPER_COMMIT=$(tr -d '[:space:]' <"$SRC/deploy/klipper/KLIPPER_COMMIT")
# Blobless rather than shallow: describe needs the tags, and the version
# string it gives is the one the SKR firmware carries.
git clone -q --filter=blob:none --no-checkout https://github.com/Klipper3d/klipper.git /work/klipper
git -C /work/klipper checkout -q "$KLIPPER_COMMIT"
KLIPPER_VERSION=$(git -C /work/klipper describe --always --tags --long --dirty)
mkdir -p "$APP/klipper" "$OUT"
# What the planter runs, not the whole tree: lib/ is 200 MB of chip vendor
# SDKs that only building SKR firmware needs, and that firmware is committed
# prebuilt. hub-ctrl is the one thing in lib/ the host can compile and run.
git -C /work/klipper archive HEAD -- klippy scripts src config lib/hub-ctrl COPYING README.md \
  | tar -x -C "$APP/klipper"
# The GPL's corresponding source for the firmware this package carries: all of
# Klipper at that commit, lib/ included. CI attaches it to the release, and the
# package's copyright file says where.
git -C /work/klipper archive --format=tar.gz --prefix="klipper-${KLIPPER_COMMIT:0:7}/" \
  -o "$OUT/klipper-source-${KLIPPER_COMMIT:0:7}.tar.gz" HEAD
# With no .git, Klipper reads its version from this file instead.
echo "$KLIPPER_VERSION" >"$APP/klipper/klippy/.version"

"$PYTHON" -m venv "$APP/klippy-env"
"$APP/klippy-env/bin/pip" install -q --upgrade pip
"$APP/klippy-env/bin/pip" install -q -r "$APP/klipper/scripts/klippy-requirements.txt"
# Klipper compiles c_helper.so on first start when it is missing or older
# than its sources, into its own folder -- which on the Pi is root-owned and
# has no gcc. Built here, after the sources were written, so it is newer than
# all of them; dpkg keeps file times, so it stays newer on the Pi.
"$APP/klippy-env/bin/python" "$APP/klipper/klippy/chelper/__init__.py"
test -f "$APP/klipper/klippy/chelper/c_helper.so"
"$APP/klippy-env/bin/python" -c "import cffi, greenlet, jinja2, serial; cffi.FFI()"

# --- Build record ----------------------------------------------------------

cat >"$APP/BUILD_INFO.json" <<EOF
{
  "version": "$VERSION",
  "commit": "$COMMIT",
  "built_at": "$BUILT_AT",
  "debian": "$CODENAME",
  "python": "$PY",
  "klipper_commit": "${KLIPPER_COMMIT:0:7}",
  "klipper_version": "$KLIPPER_VERSION"
}
EOF

# Bytecode now, because nothing can write it later: the code is root-owned and
# both services run as pi. Without it a Pi 3 recompiles every import on every
# start.
"$APP/.venv/bin/python" -m compileall -q "$APP/greenthumb" "$APP/.venv/lib"
"$APP/klippy-env/bin/python" -m compileall -q "$APP/klipper/klippy" "$APP/klippy-env/lib" || true
# compileall can touch nothing Klipper compares, but check anyway: a helper
# that looks stale on the Pi means Klipper never starts.
"$APP/klippy-env/bin/python" - <<'EOF'
import os, sys
sys.path.insert(0, "/opt/greenthumb/klipper/klippy")
import chelper
src = chelper.get_abs_files(os.path.dirname(chelper.__file__), chelper.SOURCE_FILES + chelper.OTHER_FILES)
lib = os.path.join(os.path.dirname(chelper.__file__), chelper.DEST_LIB)
assert not chelper.check_build_code(src + [chelper.__file__.replace(".pyc", ".py")], lib), "c_helper.so looks stale"
EOF

# pip goes: nothing on a planter installs Python packages, the package does,
# and it is 14 MB in each environment. setuptools stays, which python-can
# imports at run time.
"$APP/.venv/bin/python" -m pip uninstall -q -y pip
"$APP/klippy-env/bin/python" -m pip uninstall -q -y pip
# git archive keeps Klipper's group-writable modes. Root owns everything here,
# so nothing but root may write to it.
chmod -R go-w "$APP"

# --- Package tree ----------------------------------------------------------

mkdir -p "$ROOT/opt" "$ROOT/DEBIAN"
cp -a "$APP" "$ROOT/opt/"

install -D -m 0644 "$SRC/deploy/systemd/greenthumb-api.service" "$ROOT/usr/lib/systemd/system/greenthumb-api.service"
install -D -m 0644 "$SRC/deploy/package/klipper.service" "$ROOT/usr/lib/systemd/system/klipper.service"
# Updating from the web page: the units the API may start, and what they run.
for unit in greenthumb-update.service greenthumb-update-check.service greenthumb-update-check.timer; do
  install -D -m 0644 "$SRC/deploy/package/$unit" "$ROOT/usr/lib/systemd/system/$unit"
done
install -D -m 0755 "$SRC/deploy/package/greenthumb-update" "$ROOT/usr/lib/greenthumb/greenthumb-update"
install -D -m 0644 "$SRC/deploy/nginx/greenthumb.conf" "$ROOT/etc/nginx/sites-available/greenthumb.conf"
install -D -m 0755 "$SRC/deploy/pi/greenthumb-set-hostname" "$ROOT/usr/sbin/greenthumb-set-hostname"
install -D -m 0755 "$SRC/deploy/pi/greenthumb-configure" "$ROOT/usr/sbin/greenthumb-configure"
install -D -m 0440 "$SRC/deploy/package/sudoers" "$ROOT/etc/sudoers.d/greenthumb"
# A malformed sudoers file can lock sudo out of the whole Pi.
visudo -c -f "$ROOT/etc/sudoers.d/greenthumb"
mkdir -p "$ROOT/usr/lib/systemd/journald.conf.d" "$ROOT/usr/lib/NetworkManager/conf.d"
printf '[Journal]\nStorage=persistent\nSystemMaxUse=50M\n' >"$ROOT/usr/lib/systemd/journald.conf.d/greenthumb.conf"
printf '[connection]\nwifi.powersave = 2\n' >"$ROOT/usr/lib/NetworkManager/conf.d/greenthumb-wifi-powersave.conf"

CONFFILES="/etc/nginx/sites-available/greenthumb.conf
/etc/sudoers.d/greenthumb"

# The apt source and its key, so the first install from a downloaded .deb is
# also the last manual step: every later version arrives with apt upgrade.
KEYRING="$SRC/deploy/package/herman-archive-keyring.gpg"
if [ -f "$KEYRING" ]; then
  install -D -m 0644 "$KEYRING" "$ROOT/usr/share/keyrings/herman-archive-keyring.gpg"
  install -d "$ROOT/etc/apt/sources.list.d"
  cat >"$ROOT/etc/apt/sources.list.d/herman.sources" <<EOF
Types: deb
URIs: $APT_URL
Suites: $CODENAME
Components: main
Architectures: $ARCH
Signed-By: /usr/share/keyrings/herman-archive-keyring.gpg
EOF
  CONFFILES="$CONFFILES
/etc/apt/sources.list.d/herman.sources"
else
  echo "WARNING: no deploy/package/herman-archive-keyring.gpg: this package will not add the apt repository"
fi

install -d "$ROOT/usr/share/doc/greenthumb"
cat >"$ROOT/usr/share/doc/greenthumb/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: GreenThumb (Herman)
Source: https://github.com/nmblood91/herman

Files: *
License: GPL-3.0-only
 The full text is in /opt/greenthumb/LICENSE and in
 /usr/share/common-licenses/GPL-3.

Files: opt/greenthumb/klipper/* opt/greenthumb/deploy/klipper/*/firmware.*
Copyright: Kevin O'Connor and the Klipper contributors
License: GPL-3.0-only
 Klipper $KLIPPER_VERSION, unmodified, from https://github.com/Klipper3d/klipper
 at commit $KLIPPER_COMMIT. The host's source is in /opt/greenthumb/klipper,
 and each firmware's build options are beside it. The complete source the
 firmware was built from, chip libraries included, is
 klipper-source-${KLIPPER_COMMIT:0:7}.tar.gz on this version's release page:
 https://github.com/nmblood91/herman/releases

Files: opt/greenthumb/.venv/* opt/greenthumb/klippy-env/*
License: various
 Third-party Python packages, each under its own license, recorded in its
 *.dist-info directory.
EOF

echo "$CONFFILES" >"$ROOT/DEBIAN/conffiles"
for script in preinst postinst prerm postrm; do
  install -m 0755 "$SRC/deploy/package/$script" "$ROOT/DEBIAN/$script"
done

INSTALLED_KB=$(du -sk --exclude=DEBIAN "$ROOT" | cut -f1)
cat >"$ROOT/DEBIAN/control" <<EOF
Package: greenthumb
Version: $VERSION
Architecture: $ARCH
Maintainer: $MAINTAINER
Installed-Size: $INSTALLED_KB
Depends: python$PY, python3, nginx, sudo, i2c-tools, iw, raspi-config, util-linux
Section: misc
Priority: optional
Homepage: https://hermantherobot.com
Description: Herman, the plant-watering robot
 The software for a Herman planter: the GreenThumb API and web app, and the
 Klipper host for its motion board, at the commit the board's firmware was
 built from. Waters each pot from its soil moisture and runs the lights.
EOF

mkdir -p "$OUT"
DEB="$OUT/greenthumb_${VERSION}_${CODENAME}_${ARCH}.deb"
# xz, not dpkg's zstd default, so publish_apt.py can read the control file with
# nothing but the Python standard library.
dpkg-deb --root-owner-group -Zxz --build "$ROOT" "$DEB"
dpkg-deb --info "$DEB"
echo "Built $DEB"
