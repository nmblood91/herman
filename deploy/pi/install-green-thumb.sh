#!/usr/bin/env bash
set -euo pipefail

echo "Installing GreenThumb on the Pi..."

# arm64 only (see ROADMAP.md). Checked first, because on 32-bit Pi OS the
# NodeSource step fails with "Unsupported architecture: armhf" only after
# I2C, SPI and the packages have all been set up.
ARCH=$(dpkg --print-architecture)
if [ "$ARCH" != "arm64" ]; then
  echo "⚠️  This Pi runs $ARCH Pi OS; GreenThumb needs 64-bit (arm64)."
  echo "    Reflash the card with Raspberry Pi OS (64-bit) and start again."
  exit 1
fi

# Which motion board drives the gantry. The planter is built around the SKR
# Pico, on the Pi's GPIO UART, and every run sets up for it unless told
# otherwise. The USB boards are still supported, named on every run:
#
#   sudo bash install-green-thumb.sh --board skr-mini-e3
#
# The board is recorded, but only so a change of board can be noticed below
# (the motor direction override and test pass are for the old one). It is not
# reused as the default: a Pi left on a USB board after the hardware moved to
# the Pico could never find the board, with nothing saying why. A Pi installed
# before the board was recorded has a printer.cfg and no record, and was a
# Mini E3.
BOARD_FILE=/home/pi/printer_data/motion-board
SAVED_BOARD=$(cat "$BOARD_FILE" 2>/dev/null || true)
if [ -z "$SAVED_BOARD" ] && [ -f /home/pi/printer_data/config/printer.cfg ]; then
  SAVED_BOARD=skr-mini-e3
fi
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
case "$BOARD" in
  skr-mini-e3 | skr-pico) ;;
  *)
    echo "Unknown board: $BOARD. Use skr-pico or skr-mini-e3 (V2 or V3)."
    exit 1
    ;;
esac
echo "Motion board: $BOARD"

# Enable I2C interface for sensor communication
echo "Enabling I2C interface..."
sudo raspi-config nonint do_i2c 0

# Halve the I2C clock. The sensor tree is around 2 m of cable across three
# hubs, and capacitance that long slows the rise time of SDA/SCL; a slower clock
# leaves more time for the line to reach a valid high. Sensors are read once a
# minute, so the lost bandwidth costs nothing.
I2C_BAUDRATE=50000
BOOT_CONFIG=/boot/firmware/config.txt
[ -f "$BOOT_CONFIG" ] || BOOT_CONFIG=/boot/config.txt
I2C_CLOCK_CHANGED=0
if [ -f "$BOOT_CONFIG" ]; then
  if grep -q "^dtparam=i2c_arm_baudrate=$I2C_BAUDRATE$" "$BOOT_CONFIG"; then
    echo "✓ I2C clock already $I2C_BAUDRATE Hz"
  elif grep -q "^dtparam=i2c_arm_baudrate=" "$BOOT_CONFIG"; then
    sudo sed -i "s/^dtparam=i2c_arm_baudrate=.*/dtparam=i2c_arm_baudrate=$I2C_BAUDRATE/" "$BOOT_CONFIG"
    I2C_CLOCK_CHANGED=1
  else
    echo "dtparam=i2c_arm_baudrate=$I2C_BAUDRATE" | sudo tee -a "$BOOT_CONFIG" >/dev/null
    I2C_CLOCK_CHANGED=1
  fi
  [ "$I2C_CLOCK_CHANGED" -eq 1 ] && echo "✓ Set I2C clock to $I2C_BAUDRATE Hz (applies after reboot)"
else
  echo "⚠️  No boot config found, leaving the I2C clock at its default"
fi

# Enable SPI; the LED strip is clocked out over MOSI (GPIO10, header pin 19)
echo "Enabling SPI interface..."
sudo raspi-config nonint do_spi 0

# Pin the core clock. The SPI peripheral divides its clock down from the VPU
# core clock, and the firmware raises and lowers that clock with load unless
# it is fixed. A change in the middle of a frame stretches the LED waveform and
# the strip shows a glitch -- seen as an occasional flicker in Rainbow, the one
# mode that sends 30 frames a second. The value depends on the board, so it is
# chosen from the model the firmware reports. A board not listed is left alone.
MODEL=$(tr -d '\0' </proc/device-tree/model 2>/dev/null || true)
case "$MODEL" in
  *"Pi 4"*) CORE_CLOCK_SETTINGS="core_freq=500 core_freq_min=500" ;;
  # Not pinned on a Pi 3. The A+ reset under load with both 250 and 400 pins
  # and no under-voltage, and a 400 pin holds the core clock up while the
  # firmware lowers the voltage at the 60 C soft limit. The LEDs may flicker
  # in Rainbow; a reset is worse. A pin left by an earlier run is commented out.
  *"Pi 3"*) CORE_CLOCK_SETTINGS="none" ;;
  *) CORE_CLOCK_SETTINGS="" ;;
esac
CORE_CLOCK_CHANGED=0
if [ "$CORE_CLOCK_SETTINGS" = "none" ]; then
  if [ -f "$BOOT_CONFIG" ] && grep -qE "^core_freq(_min)?=" "$BOOT_CONFIG"; then
    sudo sed -i -E 's/^(core_freq(_min)?=)/#\1/' "$BOOT_CONFIG"
    echo "✓ Unpinned the core clock ($MODEL; applies after reboot)"
  else
    echo "✓ Core clock left unpinned ($MODEL)"
  fi
elif [ -n "$CORE_CLOCK_SETTINGS" ] && [ -f "$BOOT_CONFIG" ]; then
  for SETTING in $CORE_CLOCK_SETTINGS; do
    KEY=${SETTING%%=*}
    if grep -q "^$SETTING$" "$BOOT_CONFIG"; then
      continue
    elif grep -q "^$KEY=" "$BOOT_CONFIG"; then
      sudo sed -i "s/^$KEY=.*/$SETTING/" "$BOOT_CONFIG"
    else
      echo "$SETTING" | sudo tee -a "$BOOT_CONFIG" >/dev/null
    fi
    CORE_CLOCK_CHANGED=1
  done
  if [ "$CORE_CLOCK_CHANGED" -eq 1 ]; then
    echo "✓ Pinned the core clock for the LED strip ($MODEL: $CORE_CLOCK_SETTINGS, applies after reboot)"
  else
    echo "✓ Core clock already pinned for the LED strip"
  fi
elif [ -z "$CORE_CLOCK_SETTINGS" ]; then
  echo "⚠️  Unrecognized board ($MODEL); leaving the core clock as it is"
fi

# The SKR Pico's link: the Pi's GPIO UART on header pins 8 and 10, as
# /dev/ttyAMA0 at Klipper's 250000 baud. A Pi 3 or 4 gives its good UART, the
# PL011, to Bluetooth and puts the mini-UART on the header, and the mini-UART's
# baud rate follows the core clock -- which is deliberately left unpinned on a
# Pi 3 (above), so Klipper over it would drift as the clock does. disable-bt
# moves the PL011 to the header instead. That turns Bluetooth off: nothing uses
# it yet, but BLE provisioning (ROADMAP.md) would need it back, on the
# mini-UART, which means a pinned core clock. The serial console has to go too,
# or a login prompt answers Klipper on the same wire. Only for the Pico; a USB
# board leaves all of this as it was.
UART_CHANGED=0
if [ "$BOARD" = "skr-pico" ]; then
  if [ -f "$BOOT_CONFIG" ]; then
    if grep -q "^enable_uart=1$" "$BOOT_CONFIG"; then
      :
    elif grep -q "^enable_uart=" "$BOOT_CONFIG"; then
      sudo sed -i "s/^enable_uart=.*/enable_uart=1/" "$BOOT_CONFIG"
      UART_CHANGED=1
    else
      echo "enable_uart=1" | sudo tee -a "$BOOT_CONFIG" >/dev/null
      UART_CHANGED=1
    fi
    if ! grep -q "^dtoverlay=disable-bt$" "$BOOT_CONFIG"; then
      echo "dtoverlay=disable-bt" | sudo tee -a "$BOOT_CONFIG" >/dev/null
      UART_CHANGED=1
    fi
  else
    echo "⚠️  No boot config found; the SKR Pico's UART cannot be enabled"
  fi
  CMDLINE=/boot/firmware/cmdline.txt
  [ -f "$CMDLINE" ] || CMDLINE=/boot/cmdline.txt
  if [ -f "$CMDLINE" ] && grep -qE "console=(serial0|ttyAMA0|ttyS0)," "$CMDLINE"; then
    sudo sed -i -E "s/ ?console=(serial0|ttyAMA0|ttyS0),[0-9]+//g; s/^ +//" "$CMDLINE"
    UART_CHANGED=1
  fi
  # The Bluetooth modem service would otherwise keep trying the UART it lost.
  sudo systemctl disable --now hciuart 2>/dev/null || true
  # /dev/ttyAMA0 belongs to dialout, and Klipper runs as pi.
  sudo usermod -aG dialout pi
  if [ "$UART_CHANGED" -eq 1 ]; then
    echo "✓ GPIO UART set up for the SKR Pico (applies after reboot)"
  else
    echo "✓ GPIO UART already set up for the SKR Pico"
  fi
fi

# The API runs as pi, so it needs these groups to reach /dev/i2c-1 and
# /dev/spidev0.0. Raspberry Pi OS usually grants them to the first user, but not
# to one created later, and the failure looks like a wiring fault.
sudo usermod -aG i2c,spi,gpio pi

# raspi-config normally applies these live, but on a first boot the device nodes
# can be absent until the modules load.
sudo modprobe i2c-dev 2>/dev/null || true
sudo modprobe spi-bcm2835 2>/dev/null || true

# Keep the system log across reboots. Raspberry Pi OS holds it in RAM, so when
# a Pi resets or drops off the network its log is gone by the time anyone can
# look -- the A+ that kept resetting left nothing behind on its card. Capped so
# the log cannot fill or wear out the SD card.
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
sudo apt install -y git python3-venv python3-pip nginx curl

# Install core dependencies
echo "Installing build dependencies..."
sudo apt install -y python3-dev libffi-dev build-essential libncurses-dev libusb-dev avrdude gcc-arm-none-eabi binutils-arm-none-eabi swig i2c-tools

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

# Create printer_data and log directories
sudo -u pi mkdir -p /home/pi/printer_data/config /home/pi/printer_data/gcodes /home/pi/klipper_logs

KLIPPER_SERIAL=""
if [ "$BOARD" = "skr-pico" ]; then
  # Fixed by the UART set up above, and present whether or not the Pico is.
  KLIPPER_SERIAL=/dev/ttyAMA0
  echo "✓ SKR Pico on the GPIO UART ($KLIPPER_SERIAL)"
else
  # Auto-detect Klipper device with retry (up to 30 seconds)
  echo "Detecting Klipper device (waiting up to 30 seconds)..."
  KLIPPER_DEVICE=""
  for i in {1..30}; do
    # grep exits non-zero when the board is not up yet, which pipefail would
    # otherwise turn into an immediate exit instead of a retry.
    KLIPPER_DEVICE=$(ls /dev/serial/by-id/ 2>/dev/null | grep -i klipper | head -1 || true)
    if [ -n "$KLIPPER_DEVICE" ]; then
      echo "✓ Found Klipper device: $KLIPPER_DEVICE"
      KLIPPER_SERIAL=/dev/serial/by-id/$KLIPPER_DEVICE
      break
    fi
    if [ $i -lt 30 ]; then
      echo "  Waiting... ($i/30)"
      sleep 1
    fi
  done

  if [ -z "$KLIPPER_DEVICE" ]; then
    echo ""
    echo "⚠️  No Klipper device detected after 30 seconds"
    echo "Make sure your SKR board is connected and powered on."
    echo "After connecting it, run:"
    echo "  sudo bash /opt/greenthumb/deploy/pi/install-green-thumb.sh"
    echo ""
  fi
fi

# Generate printer.cfg from template with actual device ID.
#
# The template is the source of truth, so this overwrites the live config. That
# is deliberate -- it is how a config fix in the repo reaches the Pi -- but
# position_endstop is meant to be measured against your own switch mounting, so
# back up anything that differs before replacing it rather than discarding it
# silently. Nothing is written when the generated file already matches, so
# re-running the script does not pile up backups. make-printer-cfg.py also
# swaps the template's Mini E3 pins for the Pico's when that is the board.
PRINTER_CFG=/home/pi/printer_data/config/printer.cfg
if [ -n "$KLIPPER_SERIAL" ]; then
  # A name from mktemp rather than a fixed one in /tmp, which anything on the
  # Pi could have put a link at. Made readable, because pi copies it below.
  NEW_PRINTER_CFG=$(mktemp)
  chmod 644 "$NEW_PRINTER_CFG"
  python3 /opt/greenthumb/deploy/klipper/make-printer-cfg.py "$BOARD" "$KLIPPER_SERIAL" > "$NEW_PRINTER_CFG"
  if [ -f "$PRINTER_CFG" ] && ! cmp -s "$NEW_PRINTER_CFG" "$PRINTER_CFG"; then
    PRINTER_CFG_BACKUP="$PRINTER_CFG.$(date +%Y%m%d-%H%M%S).bak"
    sudo -u pi cp "$PRINTER_CFG" "$PRINTER_CFG_BACKUP"
    echo "⚠️  Existing printer.cfg differed from the template; backed up to:"
    echo "    $PRINTER_CFG_BACKUP"
    echo "    Re-apply any local tuning with:"
    echo "    diff \"$PRINTER_CFG_BACKUP\" \"$PRINTER_CFG\""
  fi
  sudo -u pi cp "$NEW_PRINTER_CFG" "$PRINTER_CFG"
  rm -f "$NEW_PRINTER_CFG"
  echo "✓ Generated printer.cfg with device serial ID"
else
  # Fallback: copy template as-is if device not detected yet
  if [ ! -f "$PRINTER_CFG" ]; then
    sudo -u pi cp /opt/greenthumb/deploy/klipper/printer.cfg.example "$PRINTER_CFG"
  fi
fi

# The motor direction override. printer.cfg includes it last, and Klipper
# refuses to start over a missing include, so it has to exist -- empty until the
# direction test on the Calibration tab finds the motor turning the wrong way
# and writes a flipped dir_pin into it. Created only when absent and never
# rewritten here: that is what lets a corrected direction survive this script
# regenerating printer.cfg above.
DIRECTION_CFG=/home/pi/printer_data/config/motor-direction.cfg
# Except across a change of board. An override names a pin on the board it was
# written for, which the other board does not have, and Klipper would refuse to
# start over it. Nor does a passed test carry over: the motor now plugs into a
# different connector. So the override goes here and the pass is cleared once
# the API's environment exists, below, and nothing homes until the test on the
# Calibration tab has been run again.
BOARD_CHANGED=0
if [ -n "$SAVED_BOARD" ] && [ "$BOARD" != "$SAVED_BOARD" ]; then
  BOARD_CHANGED=1
  sudo rm -f "$DIRECTION_CFG"
  echo "⚠️  Motion board changed from $SAVED_BOARD to $BOARD: run the motor direction"
  echo "    test on the Calibration tab again before homing."
fi
if [ ! -f "$DIRECTION_CFG" ]; then
  printf '%s\n' \
    "# Written by Herman's motor direction test, on the Calibration tab." \
    "# printer.cfg includes this file last, so a dir_pin here overrides the" \
    "# one in printer.cfg. Run the test again rather than editing it." \
    | sudo -u pi tee "$DIRECTION_CFG" >/dev/null
  echo "✓ Created motor-direction.cfg (no override yet)"
fi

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
# The other half of a board change (see motor-direction.cfg above): forget the
# direction test's pass. With the API stopped first, so it cannot write its
# own copy of the pass back before the restart below reads this one.
if [ "$BOARD_CHANGED" -eq 1 ]; then
  sudo systemctl stop greenthumb-api.service 2>/dev/null || true
  sudo -u pi /opt/greenthumb/.venv/bin/python -c \
    "from greenthumb import state; state.update_state({'motor_direction': {'checked': False}})"
  echo "✓ Cleared the motor direction test's pass"
fi
# Recorded only now, with everything above done: an install that stopped
# partway still sees the board as changed when it is run again.
echo "$BOARD" | sudo -u pi tee "$BOARD_FILE" >/dev/null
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
REBOOT_NEEDED=0

if [ -e /dev/i2c-1 ]; then
  echo "✓ I2C bus present"
  echo "  Soil sensors detected at:"
  # A scan that fails is reported, not fatal: everything is installed by now,
  # and exiting here would lose the summary and the reboot advice below.
  sudo i2cdetect -y 1 | awk 'NR>1 {for (i=2; i<=NF; i++) if ($i != "--" && $i != "") printf "    0x%s\n", $i}' \
    || echo "    ⚠️  Could not scan the bus (i2cdetect failed)"
else
  echo "⚠️  /dev/i2c-1 missing — soil sensors will not be readable"
  REBOOT_NEEDED=1
fi

if [ -e /dev/spidev0.0 ]; then
  # Write-only bus: whether a strip is actually on the other end is not
  # detectable, so claim only what this proves.
  echo "✓ SPI enabled (required for the LED strip; cannot detect the strip itself)"
else
  echo "⚠️  /dev/spidev0.0 missing — LED strip will not light"
  REBOOT_NEEDED=1
fi

printf "\nGreenThumb install complete.\n"
printf "Open: http://$(hostname -I | awk '{print $1}')\n"
printf "API docs: http://$(hostname -I | awk '{print $1}')/docs\n"

if [ "$REBOOT_NEEDED" -eq 1 ]; then
  printf "\n⚠️  Reboot required to finish enabling I2C/SPI, then re-run this script.\n"
elif [ "$UART_CHANGED" -eq 1 ]; then
  printf "\n⚠️  Reboot to bring up the SKR Pico's UART: sudo reboot\n"
elif [ "$I2C_CLOCK_CHANGED" -eq 1 ] || [ "$CORE_CLOCK_CHANGED" -eq 1 ]; then
  printf "\n⚠️  Reboot to apply the new clock settings.\n"
fi
