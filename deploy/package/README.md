# The greenthumb package

A planter's software ships as one Debian package, `greenthumb`, served from a
signed apt repository at **https://apt.hermantherobot.com**. A customer never
clones the repo or runs an install script, and every update after the first is
`apt upgrade`.

What the package contains, all built ahead of time:

| | Where on the Pi |
|---|---|
| The API, with its Python environment | `/opt/greenthumb`, `/opt/greenthumb/.venv` |
| The web app, already built | `/opt/greenthumb/frontend/dist` |
| Klipper's host at `KLIPPER_COMMIT`, its environment and compiled C helper | `/opt/greenthumb/klipper`, `/opt/greenthumb/klippy-env` |
| The SKR firmware and `printer.cfg` template | `/opt/greenthumb/deploy/klipper` |
| systemd units (with the update check and install), nginx site, sudoers rules, journald and Wi-Fi settings | `/usr/lib/systemd/system`, `/etc/nginx`, `/etc/sudoers.d/greenthumb`, ... |
| The apt source and signing key, so updates follow | `/etc/apt/sources.list.d/herman.sources`, `/usr/share/keyrings` |

What it writes on the Pi, and never replaces on an upgrade:

| | |
|---|---|
| `/etc/greenthumb/greenthumb.env` | settings (the checkout's `.env`) |
| `/var/lib/greenthumb` | state, plant history, calibration |
| `/var/log/greenthumb` | the API's log |
| `/home/pi/printer_data` | `printer.cfg` (regenerated, the old one backed up when it differs), `motor-direction.cfg` |

`BUILD_INFO.json` beside the code is what switches the app into this layout
(`greenthumb/paths.py`).

The only network step on the Pi is apt itself: nginx, Python and i2c-tools come
from Raspberry Pi OS. Nothing comes from GitHub, PyPI or npm.

## Installing it on a planter

On a fresh card with **Raspberry Pi OS Lite (64-bit), Trixie**, user `pi`:

```bash
curl -fsSLO https://apt.hermantherobot.com/greenthumb_latest_trixie_arm64.deb
sudo apt install ./greenthumb_latest_trixie_arm64.deb
sudo reboot
```

That installs the repository and its key along with the package. From then on
the planter looks for a new version once a day (`greenthumb-update-check.timer`)
and the web page says when one is ready: a dot on the Calibration tab, a note at
its top, and **Hold to update** under Software. Nothing installs by itself.

The button starts `greenthumb-update.service` through a sudoers rule that allows
exactly that. It holds the hardware lock while the install runs, so no dose can
be cut off by the restart. If the install fails, the lock is handed back and
the log tail shows on the page. Over SSH the same update is:

```bash
sudo apt update && sudo apt upgrade
```

A USB motion board instead of the SKR Pico: `sudo greenthumb-configure --board
skr-mini-e3`. Without `--board` it keeps the board the Pi already has, which is
what every upgrade does.

**A Pi with a development checkout cannot take the package.** The package
refuses to install over `/opt/greenthumb/.git`. Reflash it.

## The OS is pinned now

Both Python environments link against the exact Python the package was built
on, so a package runs only on the Debian release it was built for. That is
**Trixie, Python 3.13**, matching current Raspberry Pi OS. The package depends
on `python3.13`, so on Bookworm apt refuses it rather than installing something
broken.

Repository suites are named by release, so when Pi OS moves to the next one,
build with `DEBIAN_RELEASE=<codename>` and both suites can be served side by
side.

## Making a release

1. Set the version in `pyproject.toml` **and** `frontend/package.json` (the
   build refuses a mismatch). Commit.
2. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`.
3. The **package** workflow (`.github/workflows/package.yml`) builds the `.deb`
   natively on an arm64 runner, runs the whole test suite in it, and attaches
   the `.deb` and Klipper's full source to the GitHub release.
4. Download the `.deb` from the release, then sign and index it:

   ```bash
   python deploy/package/publish_apt.py --repo ../herman-apt --key <KEY-ID> greenthumb_0.2.0_trixie_arm64.deb
   ```

5. Upload the contents of `../herman-apt` to the `apt.hermantherobot.com` site
   (below). Upload `pool/` first and `dists/` last, so a planter never reads an
   index that lists a package not yet uploaded.

Without a tag (Actions tab, **Run workflow**, or locally) the version is
`<version>~git<date>.<commit>`. The `~` sorts it *before* `<version>`, so a dev
build still upgrades to the real release. Bump the version after each release,
or later dev builds sort below it.

### Building locally

```bash
bash deploy/package/build-deb.sh
```

Writes `build/package/out/`. Builds **HEAD**, not the working tree; commit
first. Needs Docker. An arm64 build on an x86 PC needs Docker's arm64
emulation (`docker run --privileged --rm tonistiigi/binfmt --install arm64`,
once per Docker restart). Without it, `DOCKER_PLATFORM=linux/amd64` runs every
step natively as a test. That package is labeled amd64, and `publish_apt.py`
refuses it.

## One-time setup

### The signing key

Every planter trusts this key for its updates. **Losing it** means no planter
accepts another update until each one is given a new key by hand. **Leaking it**
means anyone who can also write to the site can push code to every planter.

```bash
gpg --quick-generate-key "Herman packages <packages@hermantherobot.com>" ed25519 sign 10y
gpg --list-keys --keyid-format long packages@hermantherobot.com   # the KEY-ID
gpg --export <KEY-ID> > deploy/package/herman-archive-keyring.gpg
gpg --export-secret-keys --armor <KEY-ID> > herman-signing-key.asc      # the backup
```

- Commit `herman-archive-keyring.gpg` (the **public** half). Every package
  built after that installs the apt source. Without it the build warns, and the
  package works but does not update itself.
- Put `herman-signing-key.asc` somewhere offline (a USB stick in a drawer, a
  password manager), then delete it from this machine. **Never commit it.** Use
  a passphrase.
- The key expires in 10 years. Extend it with `gpg --quick-set-expire` well
  before then, re-export the public half, and ship a release: each package
  carries the current key, so planters pick up the extension with an ordinary
  upgrade.

### The site

A subdomain, **`apt.hermantherobot.com`**, with its own folder in hPanel. Not a
folder of the main site: deploying `herman-web` replaces the main site's files,
and would take the repository with it. Static files only, over HTTPS (Hostinger's
free certificate). Nothing on the server runs anything.

## GPL

Herman is GPL-3.0-only, the same as Klipper (`LICENSE`). The package ships
Klipper's host source unmodified, and firmware built from it. The complete
source behind the firmware, chip libraries included, is
`klipper-source-<commit>.tar.gz` on each GitHub release, and the package's
`/usr/share/doc/greenthumb/copyright` points there. So keep the releases: the
GPL requires that source to stay available for as long as a package built from
it is.
