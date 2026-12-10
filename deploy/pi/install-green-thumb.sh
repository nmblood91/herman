#!/usr/bin/env bash
set -euo pipefail

echo "Installing GreenThumb on the Pi..."

# For a development checkout. A planter that ships runs the package instead
# (deploy/package/README.md), which needs neither git, Node nor this script.

# Which motion board drives the gantry. The planter is built around the SKR
# Pico, on the Pi's GPIO UART, and every run sets up for it unless told
# otherwise. The USB boards are still supported, named on every run:
#
#   sudo bash install-green-thumb.sh --board skr-mini-e3
#
# Always passed on to greenthumb-configure by name, rather than letting it keep
# the recorded board: a Pi left on a USB board after the hardware moved to the
# Pico could never find the board, with nothing saying why.
BOARD=skr-pico
while [ "$#" -gt 0 ]; do
  case "$1" in
    --board)
      if [ "$#" -lt 2 ]; then
        echo "--board needs a value: skr-pico or skr-mini-e3"
        exit 1
      fi
      BOARD=$2
      shift 2
      ;;
    --board=*)
      BOARD=${1#--board=}
      shift
      ;;
    *)
      echo "Unknown option: $1 (the only option is --board skr-pico|skr-mini-e3)"
      exit 1
      ;;
  esac
done

# Keep the system log across reboots. Raspberry Pi OS holds it in RAM, so when
# a Pi resets or drops off the network its log is gone by the time anyone can
# look -- the A+ that kept resetting left nothing behind on its card. Capped so
# the log cannot fill or wear out the SD card. The package ships the same file.
JOURNALD_CONF=/etc/systemd/journald.conf.d/greenthumb.conf
sudo mkdir -p "$(dirname "$JOURNALD_CONF")"
printf '[Journal]\nStorage=persistent\nSystemMaxUse=50M\n' | sudo tee "$JOURNALD_CONF" >/dev/null
sudo systemctl restart systemd-journald
sudo journalctl --flush
echo "✓ System log kept across reboots (up to 50 MB)"

# Turn off Wi-Fi power saving. With it on, the Pi's Wi-Fi chip naps between
# beacons, and a headless Pi drops off the network -- the A+ (Wi-Fi only, no
# Ethernet) went unreachable while idle. 2 is NetworkManager's "disable". The
# file applies from the next boot; iw turns it off now, without the reconnect
# that restarting NetworkManager would cost an SSH session.
if [ -d /etc/NetworkManager/conf.d ]; then
  printf '[connection]\nwifi.powersave = 2\n' | sudo tee /etc/NetworkManager/conf.d/greenthumb-wifi-powersave.conf >/dev/null
  # Every wireless interface, by what the kernel lists rather than by the name
  # wlan0, which a USB adapter or a renamed interface does not have.
  for WIRELESS in /sys/class/net/*/wireless; do
    [ -e "$WIRELESS" ] || continue
    sudo iw dev "$(basename "$(dirname "$WIRELESS")")" set power_save off 2>/dev/null || true
  done
  echo "✓ Wi-Fi power saving off"
else
  echo "⚠️  NetworkManager not found; leaving Wi-Fi power saving as it is"
fi

sudo apt update
sudo apt install -y git python3-venv python3-pip nginx curl i2c-tools
# Klipper compiles its C helper with gcc on first start. The ARM cross
# compiler, avrdude and the rest that used to be here built SKR firmware, which
# is committed prebuilt in deploy/klipper and never built on the planter.
sudo apt install -y python3-dev libffi-dev build-essential

# The checkout has to exist before anything below reads a template out of it.
# The documented flow clones it as pi first (see deploy/README.md); this is the
# fallback for running the script from a copied-in file, and it has to come
# before printer.cfg is generated rather than after.
if [ ! -d /opt/greenthumb ]; then
  sudo mkdir -p /opt/greenthumb
  sudo chown pi:pi /opt/greenthumb
  # Clone as pi rather than root. A later chown -R repairs the ownership either
  # way, but cloning as the owning user is what deploy/README.md documents and
  # leaves nothing to repair.
  sudo -u pi git clone --depth 1 https://github.com/nmblood91/herman.git /opt/greenthumb
fi

# I2C, the motion board's link and printer.cfg: the same script the package
# runs. It says what it changed in its state file.
sudo bash /opt/greenthumb/deploy/pi/greenthumb-configure --board "$BOARD"
. /run/greenthumb-configure.state

# Node 24 LTS. Was 20, which went end of life in April 2026. Checked by major
# version rather than presence, so a Pi still on 20 is moved up the next time
# this runs instead of building on it forever. npm comes with it.
NODE_MAJOR=24
if [ "$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)" -lt "$NODE_MAJOR" ]; then
  echo "Installing Node.js $NODE_MAJOR LTS..."
  curl -fsSL "https://deb.nodesource.com/setup_$NODE_MAJOR.x" | sudo -E bash -
  sudo apt install -y nodejs
fi

cd /opt/greenthumb
sudo mkdir -p /opt/greenthumb/logs
# The installer runs as root, so without this the checkout is root-owned and
# pi cannot pull updates or run the helper scripts. Repeated after the venv and
# npm build below, which run as root and would otherwise leave .venv and
# node_modules root-owned.
sudo chown -R pi:pi /opt/greenthumb

# Create .env from template if it doesn't exist
if [ ! -f /opt/greenthumb/.env ]; then
  cp /opt/greenthumb/.env.example /opt/greenthumb/.env
  echo "✓ Created .env from template"
fi

python3 -m venv .venv
. .venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt
# Install the project itself, editable. Without this, `greenthumb` is importable
# only when the working directory happens to be /opt/greenthumb -- which is why
# the API service sets WorkingDirectory, and why running a module by hand from
# anywhere else failed with ModuleNotFoundError. Editable so a git pull takes
# effect without reinstalling.
pip install -e .

# Seed the starter libraries.
#
# Not optional, and this is the fix for a real gap: a pot takes its care
# settings by loading a plant profile, and it is only watered automatically once
# its mix is known. With neither library present a fresh planter has nothing to
# load and waters nothing -- and the only advice the UI could give was to come
# back here and run these two commands by hand.
#
# Safe to run unconditionally rather than guarded on first install: both keep
# any entry already there, so re-running the installer never replaces a mix or
# a plant somebody has tuned. Pass --overwrite by hand to go back to the
# published figures.
#
# As pi, not as root like the venv above. The state file is replaced on every
# write by a new one that only its writer can read, so written as root it stays
# unreadable to the running API until the chown below, several minutes of npm
# later. The API reads an unreadable file as an empty one, and a setting saved
# from the UI in that time wrote the file back without either library or the
# probe calibration.
echo "Installing the starter soil and plant libraries..."
sudo -u pi /opt/greenthumb/.venv/bin/python -m greenthumb.soil_library --install
sudo -u pi /opt/greenthumb/.venv/bin/python -m greenthumb.plant_library --install

cd /opt/greenthumb/frontend
# install rather than ci: the committed lockfile is generated on Windows and
# lacks the ARM Rollup binary, which ci would faithfully omit and then fail to
# build. install resolves the right platform package.
npm install
npm run build

# venv and npm both ran as root, so hand the tree back to pi before anything
# below touches git as pi. A root-owned .venv also means a later `pip install`
# as pi fails for no visible reason.
sudo chown -R pi:pi /opt/greenthumb

# That resolution rewrites package-lock.json, which leaves the checkout dirty
# and makes the next git pull refuse to fast-forward. The churn is per-platform
# and regenerated every install, so drop it.
sudo -u pi git -C /opt/greenthumb checkout -- frontend/package-lock.json

# Install Klipper host software (last, to avoid blocking on large clone)
echo "Installing Klipper host software..."
# Exactly the commit in deploy/klipper/KLIPPER_COMMIT, never the latest. The
# firmware on the SKR (deploy/klipper/<board>/firmware.bin) was built from that commit,
# and Klipper on the Pi has to match it: a newer one can refuse to talk to the
# board until it is reflashed from an SD card. tests/test_firmware_pin.py
# checks the firmware and the pin agree.
KLIPPER_COMMIT=$(tr -d '[:space:]' </opt/greenthumb/deploy/klipper/KLIPPER_COMMIT)
if [ ! -d /home/pi/klipper/.git ]; then
  sudo -u pi git init -q /home/pi/klipper
fi
if [ "$(sudo -u pi git -C /home/pi/klipper rev-parse HEAD 2>/dev/null)" != "$KLIPPER_COMMIT" ]; then
  echo "Checking out Klipper ${KLIPPER_COMMIT:0:7}, the commit the SKR firmware was built from..."
  sudo -u pi git -C /home/pi/klipper fetch -q --depth 1 https://github.com/Klipper3d/klipper.git "$KLIPPER_COMMIT"
  sudo -u pi git -C /home/pi/klipper checkout -q --force FETCH_HEAD
fi
echo "✓ Klipper at ${KLIPPER_COMMIT:0:7}"
# Klipper's Python libraries go in its own virtualenv, built from Klipper's own
# requirements list -- the way Klipper's installer does it. They used to be a
# `pip install --break-system-packages` into pi's user site, where a broken or
# half-finished cffi (seen on a Pi 3 A+) shadowed everything and Klipper died
# on every start with "module 'cffi' has no attribute 'FFI'". A venv does not
# see the user site at all, so nothing left there can break it.
KLIPPY_ENV=/home/pi/klippy-env
if [ ! -x "$KLIPPY_ENV/bin/python" ]; then
  echo "Creating Klipper's Python environment..."
  sudo -u pi python3 -m venv "$KLIPPY_ENV"
fi
sudo -u pi "$KLIPPY_ENV/bin/pip" install -q --upgrade pip
sudo -u pi "$KLIPPY_ENV/bin/pip" install -q -r /home/pi/klipper/scripts/klippy-requirements.txt
# Fail here, with the reason, rather than leave a Klipper that dies on start.
if ! sudo -u pi "$KLIPPY_ENV/bin/python" -c "import cffi, greenlet, jinja2, serial; cffi.FFI()"; then
  echo "⚠️  Klipper's Python environment is broken. Remove it and re-run:"
  echo "    rm -rf $KLIPPY_ENV"
  exit 1
fi
echo "✓ Klipper's Python environment is ready"

# Always create/update the systemd service (even if Klipper was already cloned)
#
# Not ordered after the network, which Klipper never uses: it talks to the
# board over USB or the UART and to the API over a local socket. Waiting for
# network-online held the gantry and the pump back on a Pi whose Wi-Fi was
# down, and a planter has to water with or without Wi-Fi.
KLIPPER_UNIT=$(mktemp)
cat > "$KLIPPER_UNIT" << 'EOF'
[Unit]
Description=Klipper 3D Printer Firmware
Documentation=https://www.klipper3d.org/

[Install]
WantedBy=multi-user.target

[Service]
Type=simple
User=pi
RuntimeDirectory=klipper
ExecStart=/home/pi/klippy-env/bin/python /home/pi/klipper/klippy/klippy.py /home/pi/printer_data/config/printer.cfg -l /home/pi/klipper_logs/klippy.log -a /run/klipper/uds
Restart=always
RestartSec=10
EOF

# Unmask first. A masked unit is a symlink to /dev/null, so the cp below would
# write the unit into /dev/null without complaint and Klipper would never start.
sudo systemctl unmask klipper
sudo install -o root -g root -m 0644 "$KLIPPER_UNIT" /etc/systemd/system/klipper.service
rm -f "$KLIPPER_UNIT"
sudo systemctl daemon-reload

# Start Klipper and verify it connects.
#
# enable then restart, not `enable --now`. On an already-running unit `--now`
# is a no-op, so re-running the installer left Klipper on the printer.cfg it
# started with even though the file had just been regenerated -- which is the
# opposite of what re-running it is documented to do.
echo "Starting Klipper..."
sudo systemctl enable klipper
sudo systemctl restart klipper

# Wait for Klipper to reach the board, rather than trusting systemd's word for
# it: "active" only means the process started, and a Klipper that crashes on
# start is restarted every 10 s and looks active in between. So Klipper itself
# is asked, over the socket the API uses: its state is "ready" only once it has
# configured the board. (Not the log: Klipper writes no line when it gets there,
# and the line this used to wait for never appeared, so the check always ran
# out and warned about a board that was fine.)
# Up to 60 s, which a Pi 3 A+ compiling Klipper's C helper on first start needs.
# A dot per check, so a minute of waiting does not look like a hang.
klipper_ready() {
  sudo -u pi "$KLIPPY_ENV/bin/python" - <<'PYEOF' 2>/dev/null
import json, socket, sys
s = socket.socket(socket.AF_UNIX)
s.settimeout(2)
s.connect("/run/klipper/uds")
s.sendall(json.dumps({"id": 1, "method": "info", "params": {}}).encode() + b"\x03")
data = b""
while not data.endswith(b"\x03"):
    chunk = s.recv(4096)
    if not chunk:
        break
    data += chunk
sys.exit(0 if json.loads(data.rstrip(b"\x03"))["result"]["state"] == "ready" else 1)
PYEOF
}
if [ "$BOARD" = "skr-pico" ]; then
  LINK_HINT="the Pico's 5-wire cable to header pins 2-10"
else
  LINK_HINT="the SKR's USB cable"
fi
KLIPPER_OK=0
if [ "$UART_CHANGED" -eq 1 ]; then
  # The UART the Pico answers on does not exist until the reboot, so there is
  # nothing to wait for yet.
  echo "Klipper will reach the SKR Pico after the reboot below."
else
  echo "Verifying Klipper connection (up to 60 s)..."
  for i in $(seq 1 30); do
    sleep 2
    printf "."
    if klipper_ready; then
      KLIPPER_OK=1
      break
    fi
  done
  echo ""
fi
if [ "$UART_CHANGED" -eq 1 ]; then
  :
elif [ "$KLIPPER_OK" -eq 1 ]; then
  echo "✓ Klipper connected to the motion board"
elif [ -S /run/klipper/uds ]; then
  echo "⚠️  Klipper is running but has not reached the motion board."
  echo "    Check $LINK_HINT and the board's 12V, then: tail -30 ~/klipper_logs/klippy.log"
else
  echo "⚠️  Klipper is not running. The last thing it said:"
  sudo journalctl -u klipper -n 15 --no-pager
fi

# Let the API set the timezone, and nothing else. The lighting schedule runs on
# wall-clock time, so a planter in the wrong zone lights at the wrong hours, and
# the UI fixes that in one tap -- but the service runs as pi and timedatectl
# needs root. Scoped to the one subcommand: set-timezone only, so this grants no
# ability to change the clock, disable NTP, or run anything else.
SUDOERS_FILE=/etc/sudoers.d/greenthumb-timedatectl
echo "pi ALL=(root) NOPASSWD: /usr/bin/timedatectl set-timezone *" | sudo tee "$SUDOERS_FILE" >/dev/null
sudo chmod 0440 "$SUDOERS_FILE"
# visudo -c rather than trusting the write: a malformed sudoers file can lock
# sudo out entirely, so remove it again rather than leave that behind.
if sudo visudo -c -f "$SUDOERS_FILE" >/dev/null 2>&1; then
  echo "✓ API may set the system timezone"
else
  sudo rm -f "$SUDOERS_FILE"
  echo "⚠️  Could not install the timezone sudoers rule; set the zone with"
  echo "    sudo timedatectl set-timezone <Area/City>"
fi

# Let the API shut the Pi down or reboot it, from the buttons at the bottom of
# the Controls tab. Pulling the plug on a running Pi can corrupt the SD card;
# a shutdown button is what makes the safe way the easy way. Scoped to exactly
# these two commands, with no arguments.
SUDOERS_POWER=/etc/sudoers.d/greenthumb-power
echo "pi ALL=(root) NOPASSWD: /usr/bin/systemctl poweroff, /usr/bin/systemctl reboot" | sudo tee "$SUDOERS_POWER" >/dev/null
sudo chmod 0440 "$SUDOERS_POWER"
if sudo visudo -c -f "$SUDOERS_POWER" >/dev/null 2>&1; then
  echo "✓ API may shut down and reboot the Pi"
else
  sudo rm -f "$SUDOERS_POWER"
  echo "⚠️  Could not install the power sudoers rule; the Shutdown and Reboot"
  echo "    buttons will say so. Use sudo systemctl poweroff over SSH instead."
fi

# Let the API rename the Pi (the Network name panel on the Calibration tab).
# The helper is copied out of the checkout to a root-owned path: pi owns
# /opt/greenthumb, and sudo running a script pi can edit would hand pi root.
# The helper checks the name itself before touching anything.
sudo install -o root -g root -m 0755 /opt/greenthumb/deploy/pi/greenthumb-set-hostname /usr/local/sbin/greenthumb-set-hostname
SUDOERS_HOSTNAME=/etc/sudoers.d/greenthumb-hostname
echo "pi ALL=(root) NOPASSWD: /usr/local/sbin/greenthumb-set-hostname *" | sudo tee "$SUDOERS_HOSTNAME" >/dev/null
sudo chmod 0440 "$SUDOERS_HOSTNAME"
if sudo visudo -c -f "$SUDOERS_HOSTNAME" >/dev/null 2>&1; then
  echo "✓ API may rename the Pi"
else
  sudo rm -f "$SUDOERS_HOSTNAME"
  echo "⚠️  Could not install the rename sudoers rule; rename with"
  echo "    sudo hostnamectl set-hostname <name>"
fi

sudo cp /opt/greenthumb/deploy/systemd/greenthumb-api.service /etc/systemd/system/greenthumb-api.service
sudo systemctl daemon-reload
# Same as Klipper above: `--now` would not restart an already-running service,
# so a pull that brought new Python kept being served by the old process.
sudo systemctl enable greenthumb-api.service
sudo systemctl restart greenthumb-api.service

sudo cp /opt/greenthumb/deploy/nginx/greenthumb.conf /etc/nginx/sites-available/greenthumb.conf
sudo ln -sf /etc/nginx/sites-available/greenthumb.conf /etc/nginx/sites-enabled/greenthumb.conf
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl restart nginx

sudo systemctl status greenthumb-api.service --no-pager

# Verify the buses the hardware actually needs, so a fresh install reports a
# missing device node here rather than as a silent -1 reading later.
echo ""
echo "Verifying hardware interfaces..."

if [ -e /dev/i2c-1 ]; then
  echo "✓ I2C bus present"
  echo "  Soil sensors detected at:"
  # A scan that fails is reported, not fatal: everything is installed by now,
  # and exiting here would lose the summary and the reboot advice below.
  sudo i2cdetect -y 1 | awk 'NR>1 {for (i=2; i<=NF; i++) if ($i != "--" && $i != "") printf "    0x%s\n", $i}' \
    || echo "    ⚠️  Could not scan the bus (i2cdetect failed)"
else
  echo "⚠️  /dev/i2c-1 missing — soil sensors will not be readable"
fi

printf "\nGreenThumb install complete.\n"
printf "Open: http://$(hostname -I | awk '{print $1}')\n"
printf "API docs: http://$(hostname -I | awk '{print $1}')/docs\n"

# Worked out by greenthumb-configure, which knows what it changed.
if [ "$I2C_MISSING" -eq 1 ]; then
  printf "\n⚠️  Reboot required to finish enabling I2C, then re-run this script.\n"
elif [ -n "$REBOOT_REASON" ]; then
  printf "\n⚠️  Reboot %s: sudo reboot\n" "$REBOOT_REASON"
fi
