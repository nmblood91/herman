#!/usr/bin/env bash
# Build the greenthumb .deb: everything a planter runs, in one file.
#
#   deploy/package/build-deb.sh            # writes build/package/out/*.deb
#
# Builds the committed HEAD, never the working tree: the package records the
# commit it came from, so it must be exactly that commit. Uncommitted changes
# are left out, with a warning.
#
# Needs git, Node 24 and Docker. The Python half runs in an arm64 Debian
# container -- natively on an arm64 machine, emulated anywhere else (Docker
# Desktop does this out of the box; on Linux, install qemu-user-static). The
# same script runs in CI (.github/workflows/package.yml) and on a dev machine.
#
# Environment, all optional:
#   DEBIAN_RELEASE  Debian codename to build for; must match the Pi OS image.
#                   Default trixie.
#   APT_URL         The apt repository the package points the Pi at.
#   MAINTAINER      The control file's Maintainer field.
#   DOCKER_PLATFORM Default linux/arm64. linux/amd64 builds natively on a PC
#                   with no emulation, to test the build steps; the package it
#                   makes says amd64, and publish_apt.py refuses it.
set -euo pipefail

DEBIAN_RELEASE=${DEBIAN_RELEASE:-trixie}
APT_URL=${APT_URL:-https://apt.hermantherobot.com}
MAINTAINER=${MAINTAINER:-Herman <packages@hermantherobot.com>}

REPO=$(git rev-parse --show-toplevel)
cd "$REPO"

# --- Version: one number, from pyproject.toml --------------------------------

PY_VERSION=$(sed -n 's/^version = "\(.*\)"$/\1/p' pyproject.toml | head -1)
JS_VERSION=$(node -p "require('./frontend/package.json').version")
if [ -z "$PY_VERSION" ] || [ "$PY_VERSION" != "$JS_VERSION" ]; then
  echo "Version mismatch: pyproject.toml says '$PY_VERSION', frontend/package.json '$JS_VERSION'."
  echo "Set both to the same number."
  exit 1
fi
COMMIT=$(git rev-parse --short HEAD)
# A release is HEAD tagged v<version>. Anything else is a development build,
# numbered to sort before that release (the ~), so a planter on a dev build
# still moves up to the real thing.
if [ "$(git tag --points-at HEAD | grep -cx "v$PY_VERSION" || true)" -eq 1 ]; then
  VERSION=$PY_VERSION
else
  VERSION="${PY_VERSION}~git$(git show -s --format=%cd --date=format:%Y%m%d%H%M HEAD).$COMMIT"
fi
BUILT_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "WARNING: uncommitted changes are not in this package; it builds $COMMIT."
fi
echo "greenthumb $VERSION from $COMMIT, for $DEBIAN_RELEASE"

# --- Source tree: HEAD, with LF endings whatever this checkout uses ----------

WORK=$REPO/build/package
rm -rf "$WORK/src" "$WORK/out" "$WORK/source.tar"
mkdir -p "$WORK/src" "$WORK/out"
git -c core.autocrlf=false archive --format=tar -o "$WORK/source.tar" HEAD
# On stdin: tar would read the C: of a Windows path as a remote host.
tar -x -C "$WORK/src" <"$WORK/source.tar"

# --- Frontend: built once here, the same files on every planter -------------

(cd "$WORK/src/frontend" && npm ci --no-audit --no-fund && npm run build)
rm -rf "$WORK/src/frontend/node_modules"

# --- Everything else, in arm64 Debian ---------------------------------------

# The container unpacks the source from the tar itself rather than reading
# this folder: a Windows drive mounted into Docker shows every file as
# executable, which would put 0755 on every file in the package. Only the
# built frontend, which needs no modes, comes from the folder. And Docker on
# Windows takes a Windows path, which Git Bash would otherwise rewrite.
host_path() { cygpath -w "$1" 2>/dev/null || echo "$1"; }
MSYS_NO_PATHCONV=1 docker run --rm --platform "${DOCKER_PLATFORM:-linux/arm64}" \
  -v "$(host_path "$WORK"):/in:ro" \
  -v "$(host_path "$WORK/out"):/out" \
  -e VERSION="$VERSION" -e COMMIT="$COMMIT" -e BUILT_AT="$BUILT_AT" \
  -e APT_URL="$APT_URL" -e MAINTAINER="$MAINTAINER" \
  "debian:$DEBIAN_RELEASE" bash -c '
    set -e
    mkdir /src
    tar -x -C /src -f /in/source.tar
    cp -r /in/src/frontend/dist /src/frontend/dist
    exec bash /src/deploy/package/build-in-container.sh'

echo ""
ls -l "$WORK/out"
