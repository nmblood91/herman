# Herman Pi Deployment

This folder contains the deployment files needed to run Herman on a Raspberry Pi with a single-axis gantry driven by Klipper.

## Files

- `systemd/greenthumb-api.service` — runs the FastAPI backend on `127.0.0.1:8000`, reached through nginx
- `nginx/greenthumb.conf` — serves the built React app and proxies `/api` to the backend
- `klipper/skr-pico/firmware.uf2` — pre-built Klipper MCU firmware for the SKR Pico, which talks to the Pi over UART and powers it; see [SKR_PICO.md](SKR_PICO.md)
- `klipper/printer.cfg.example` — bare-bones single-axis gantry Klipper template, written by `klipper/make-printer-cfg.py`
- `pi/install-green-thumb.sh` — install script for the Pi
- `pi/send-gcode.py` — sends one gcode command to Klipper and prints the reply

## Flashing the SKR Pico

Herman's motion board is the **BTT SKR Pico**. Its firmware is
`deploy/klipper/skr-pico/firmware.uf2`, and it is flashed once per board by
copying that file onto the USB drive the board presents in boot mode. No SD
card is involved. The steps, the wiring to the Pi and the first power-up
checks are in [SKR_PICO.md](SKR_PICO.md).

## Fresh Pi Setup

For a clean installation with the latest OS, start here:

1. **Flash Pi OS** using [Raspberry Pi Imager](https://www.raspberrypi.com/software/):
   - Choose **Raspberry Pi OS (64-bit)**
   - Set hostname: `herman` — this is the address the owner types, so it is
     the product name rather than the software's. The Python package, the
     service and `/opt/greenthumb` keep their own name and are never shown
   - Enable SSH
   - Set your WiFi network and country in the imager's advanced options.
     That is how a *development* Pi joins a network, and it is not how a
     shipped unit can work, since the customer's network is unknown at
     flashing time. See *Getting onto the customer's WiFi* in
     [ROADMAP.md](../ROADMAP.md)
   - **Username must be `pi`** — the systemd service, the Klipper paths, and the
     install script all reference `/home/pi` and run the API as `pi`. Any other
     username requires editing those in step with each other.

2. **Boot the Pi and wait ~2 minutes** for initial setup to complete.

3. **SSH into the Pi**:
   ```bash
   ssh pi@herman.local
   ```

   > **Shipping planters use the package instead** of steps 4 and 5: download
   > one .deb and `sudo apt install` it, and updates arrive with `apt upgrade`. See
   > [deploy/package/README.md](package/README.md). The checkout below is for development.

4. **Install git and clone the repo**:
   ```bash
   sudo apt update
   sudo apt install -y git
   sudo mkdir -p /opt/greenthumb
   sudo chown pi:pi /opt/greenthumb
   git clone --depth 1 https://github.com/nmblood91/herman.git /opt/greenthumb
   ```

   The repo is `herman` but it is cloned into `/opt/greenthumb`, and that is
   deliberate: Herman is the product, GreenThumb is the software, and the
   install path, the Python package and the systemd units all use the software
   name. Only things an owner reads say Herman.

   `sudo` creates the directory because `/opt` is root-owned, but the clone
   itself runs as `pi` so the checkout and `.git` belong to `pi` from the start.
   Cloning with `sudo` instead leaves a root-owned repo, and every later
   `sudo git` writes root-owned objects into `.git` that plain git then can't
   update.

5. **Run the installation script** (this installs everything):
   ```bash
   sudo bash /opt/greenthumb/deploy/pi/install-green-thumb.sh
   ```
   This will take 10-15 minutes. Watch for "GreenThumb install complete" at the end.

   It sets the Pi up for the SKR Pico and asks for a reboot at the end; see
   [SKR_PICO.md](SKR_PICO.md).

   It also seeds the **starter soil and plant libraries**. Both keep anything
   already there, so re-running the installer never replaces a mix or a plant
   you have tuned — pass `--overwrite` by hand to go back to the published
   figures. They are seeded rather than left to you because a pot takes its
   care settings by loading a plant profile, and is only watered once its mix is
   known: with neither library present a fresh planter has nothing to load and
   waters nothing.

   **Two things the installer cannot do**, because both need the hardware in a
   particular state, and watering stays off until they are done. The script
   prints them again at the end:

   ```bash
   # 1. the probes' dry point, all four in open air
   cd /opt/greenthumb && .venv/bin/python -m greenthumb.hardware.soil_sensors --calibrate dry
   ```

   2. Each mix's **field capacity**, in the app under Plants and Soil. Soak a
      pot of the mix through, let it drain 24 hours, pick which pot's probe to
      read it with, and press Measure. A pot with no field capacity reads `-1`
      and is never watered automatically — the status bar names the mixes it is
      waiting on.

6. **Reboot.** Klipper reaches the SKR Pico over the UART the installer just
   set up, and that only exists after a reboot. The installer has already
   written `printer.cfg` for the board.

7. **Verify everything is running**:
   ```bash
   sudo systemctl status klipper
   sudo systemctl status greenthumb-api.service
   sudo systemctl status nginx
   ```

   The install script also prints an interface check at the end. If it reports
   `/dev/i2c-1` missing, reboot and re-run it — the script is
   idempotent and safe to run repeatedly.

   Read the sensors directly, without going through the API:
   ```bash
   cd /opt/greenthumb && .venv/bin/python -m greenthumb.hardware.soil_sensors
   ```
   Sensors that are absent or unplugged report `-1` rather than a fake value.

   Check the bus is reliable, not just working, after any cabling change:
   ```bash
   cd /opt/greenthumb && .venv/bin/python -m greenthumb.hardware.soil_sensors --soak 120
   ```
   This hammers every address for two minutes and reports an error rate each.
   Intermittent I2C trouble is invisible in a single read and easy to mistake for
   a flaky sensor months later — see **Wiring the Soil Sensors** below.

8. **Open the web UI**:
   - Open `http://herman.local` in your browser
   - Or use the Pi's IP: `http://<pi-ip>`


## Repointing an existing checkout

The repo was renamed from `GreenThumb` to `herman`. GitHub redirects the old
URL, so a Pi cloned before the rename keeps working — but the redirect stops if
anything is ever created at the old path, and a remote pointing at a name that
no longer exists is a trap for whoever debugs it next. One command:

```bash
git -C /opt/greenthumb remote set-url origin https://github.com/nmblood91/herman.git
git -C /opt/greenthumb remote -v
```

The checkout stays at `/opt/greenthumb`. The product is Herman; the software,
the package and the paths are GreenThumb.

## Renaming an existing Pi

A Pi flashed before the product was named `herman` still answers to
`greenthumb.local`. Nothing in the code depends on the hostname, so it is one
command and a reboot:

```bash
sudo hostnamectl set-hostname herman
sudo sed -i 's/greenthumb/herman/g' /etc/hosts
sudo reboot
```

After that it is `herman.local`, and `greenthumb.local` stops resolving — so
update any bookmark or SSH config pointing at the old name. `/opt/greenthumb`,
the systemd units and the Python package are unaffected and keep their names.

## Updating an installed Pi

```bash
cd /opt/greenthumb
git pull
sudo systemctl restart greenthumb-api.service
```

**Never `sudo git pull`.** The repo is owned by `pi`, and running git as root
writes root-owned objects into `.git` that plain git can no longer update. `sudo`
is only needed for the initial clone's parent directory and for the install
script.

Re-run the install script instead of pulling when the change touches
`printer.cfg.example`, the systemd units, or the nginx config — those are copied
out of the repo at install time, so a pull alone does not apply them:

```bash
sudo bash /opt/greenthumb/deploy/pi/install-green-thumb.sh
```

**Invoke it with `bash`, and with `sudo`.** The script is not committed with the
executable bit, so `./deploy/pi/install-green-thumb.sh` answers `Permission
denied`; and it installs apt packages and writes systemd units, so it needs
root. Every invocation in this file is spelled that way for both reasons.

**A frontend change also needs a build, not just a pull.** `frontend/dist` is
gitignored and built here, so a pull brings new source without new output. Either
re-run the install script or build it directly:

```bash
cd /opt/greenthumb/frontend && npm run build
```

`dist/` is gitignored and has to stay that way. Committed build output means
every install rewrites tracked files and leaves the checkout permanently dirty,
and the next `git pull` aborts with "local changes would be overwritten by
merge". If a checkout is already in that state, see **Recovering a diverged
checkout** below.

Taken together, the above is why **`git pull` is a developer workflow, not an
update mechanism** — too much of an update lives outside what a pull applies. A
shippable path is sketched under *Updates, eventually* in
[ROADMAP.md](../ROADMAP.md).

**Re-running regenerates `printer.cfg` from the template.** The template is the
source of truth, which is how a config fix in the repo reaches the Pi, but it
means local tuning is replaced. Anything that differs is backed up first to
`~/printer_data/config/printer.cfg.<timestamp>.bak`, and the script prints the
`diff` command to recover from it. `position_endstop` is the one you will most
likely have changed, since it is measured against your own switch mounting.

If you would rather not have it touched at all, edit the live config by hand and
restart Klipper instead of re-running the installer:

```bash
nano ~/printer_data/config/printer.cfg
sudo systemctl restart klipper
tail -20 ~/klipper_logs/klippy.log
```

Read that log rather than assuming. A bad pin name makes Klipper reject the
whole config, which presents as the entire machine being dead rather than as one
line being wrong.

**If the change moved a pin, move the wiring to match.** Klipper will switch the
new pin whether or not anything is connected to it, so a config-only change
leaves the output dead with nothing reporting a fault. Confirm by driving the
thing itself — for the pump, the Run pump control on the Controls tab.

Neither a pull nor an installer run touches the live config in a way you can
skip checking, so for a one-line change like a moved pin it is worth reading
the value back:

```bash
grep -A3 'output_pin pump' ~/printer_data/config/printer.cfg
```

## Recovering a diverged checkout

If `git pull` aborts with "Your local changes to the following files would be
overwritten by merge", or lists untracked files it refuses to overwrite, the
checkout has drifted from the repo. Two things cause it: build output that used
to be committed and rebuilt in place, and files copied onto the Pi by hand
instead of pulled, which git has never heard of.

The repo is the source of truth, so the fix is to discard whatever is local. Take
a snapshot first — `.env` and `data/` are gitignored, so the git commands below
leave them alone, but they are the two things worth keeping:

```bash
cd /opt/greenthumb
tar czf ~/greenthumb-pi-snapshot.tar.gz .env data
```

Look before resetting. The second command is a dry run that lists exactly what
would be deleted:

```bash
git status --short
git clean -nd
```

Everything listed should be build output or files that exist in the repo anyway.
If something there was genuinely written on the Pi, save it before continuing.

```bash
git clean -fd
git fetch origin
git reset --hard origin/main
git log --oneline -1
```

`clean -fd` removes untracked files but not ignored ones, so `.venv`, `.env`,
`data/`, `logs/` and `node_modules/` survive. Then rebuild the derived files,
since a reset only restores what git tracks:

```bash
sudo bash /opt/greenthumb/deploy/pi/install-green-thumb.sh
```

Prefer this over `rm -rf /opt/greenthumb` and a fresh clone. It reaches the same
tracked-file state, while `rm -rf` would take `.env` and the history database
with it.

## Service behavior

- The backend runs as a systemd service on `127.0.0.1:8000`. It does not listen
  on the LAN; nginx on port 80 is the only way in from another machine.
- Nginx serves the built frontend from `/opt/greenthumb/frontend/dist`.
- `/api` requests are proxied to the Python API.

## Wiring the X Endstop

X homes against a mechanical switch on the **X-STOP** connector. Sensorless
(StallGuard) homing is not used: the board's X-DIAG jumper would route the
driver's DIAG output to the endstop pin, and an external switch cannot be used
with it fitted. Leave that jumper off.

Mount the switch inside the dead zone at the **right** end of the rail, next to
the motor, so the carriage trips it before reaching the mechanical limit.

Homing at the motor end keeps the belt span between the pulley and the carriage
at its shortest when the switch trips, which makes the reference the most
repeatable point on the rail. The effect is tens of microns on a 1 m GT2 belt, so
treat it as a tiebreaker rather than a requirement -- either end works, and the
switch can move as long as `position_endstop`, `position_max` and the park
position in `homing_override` move together.

**Wiring** — two pins, no power needed:

```
Switch COM ──→ X-STOP  GND
Switch NC  ──→ X-STOP  signal (IO4)
```

X-STOP is a 3-pin connector, `IO4 GND 5V`, and a mechanical switch is a
passive contact: `^gpio4` enables the MCU's internal pull-up, so the pin idles
high on its own and the switch only has to pull it to ground. Nothing here
needs power, so the `5V` pin stays empty.

**Getting this wrong can kill the board.** X-STOP's middle pin is GND, so a
3-pin switch plugged in one-to-one ties 5V to IO4, a 3.3V pin, and every
press shorts 5V to ground. See *Wiring the home switch* in
[SKR_PICO.md](SKR_PICO.md) for the rewire, and check it on continuity before
the plug goes on with power on.

**Most limit switches sold for printers are 3-pin, so the cable needs
rearranging at the switch end.** Which switch pins matter depends on the module,
and the S / G / V silkscreen is not a reliable guide — on many of them it is
generic connector labeling over a straight passthrough of the microswitch's own
C / NO / NC terminals, with no LED and no supply pin at all. Trace it first:
multimeter on continuity, work the lever, and find the pair that is **closed
with the lever released**. That is common and NC, and those are the two you use.

Then route them to the right Pico pins: **common to X-STOP's middle (GND) pin,
NC to IO4**, and nothing to 5V. Keeping the switch's outer two wires on a
straight cable is *not* enough — it lands them on IO4 and 5V and leaves GND
empty, which is the wiring the warning above is about.

**On this build's module** (S common, G NO, V NC) with a straight 3-wire cable,
the Pico-end plug stays as it is and all the changes are at the switch end:

1. Leave the wire in the switch's V slot alone. It runs to IO4, and V is NC.
2. Pull the other two wires out of the switch-end housing: lift each retention
   tab with a pin and slide the contact out rather than re-crimping.
3. Put the middle wire (the one from the Pico's GND) into the switch's S slot.
   G stays empty.
4. The leftover wire runs to the Pico's 5V and is live, so never leave its end
   bare: cut it off flush at the Pico plug, or trim it and fold it into the
   harness heat shrink.

The step-by-step with the continuity check is *Wiring the home switch* in
[SKR_PICO.md](SKR_PICO.md). Still trace your own module rather than trusting
this layout: it is a property of the module, not of the board, and a different
batch can differ.

**Prefer NC over NO** when the switch offers both. A broken wire or an unseated
connector then reads the same as triggered, so homing fails immediately. Wired
normally-open, a broken wire is indistinguishable from a healthy untriggered
switch, and the first sign of trouble is the carriage driving into the end of
the rail.

`printer.cfg` uses `endstop_pin: ^gpio4`, which expects a **normally-closed**
switch. The polarity convention is worth getting straight, because it is easy to
state backwards — "TRIGGERED" is a logical 1, `^` is the pull-up, and `!` inverts:

| Config | Switch | Released | Pressed |
|---|---|---|---|
| `^gpio4` | **NC** | closed → pin low → `open` | open → pull-up high → `TRIGGERED` |
| `^!gpio4` | **NO** | open → high → inverted → `open` | closed → low → inverted → `TRIGGERED` |

So the bare `^gpio4` is the normally-closed config and `^!gpio4` is the
normally-open one. Verify before homing:

```bash
python3 /opt/greenthumb/deploy/pi/send-gcode.py QUERY_ENDSTOPS
```

Released it must read `stepper_x:open`; held down by hand, `stepper_x:TRIGGERED`.

**If those are backwards, you are on the switch's normally-open pair** — move the
signal wire to the pair that is closed with the lever released, rather than
adding `!` to the pin. Adding `!` makes the reading correct and silently gives up
the fail-safe below, which is the whole reason for wiring NC.

Then confirm the fail-safe itself, by unplugging the connector with the lever
released:

```bash
python3 /opt/greenthumb/deploy/pi/send-gcode.py QUERY_ENDSTOPS
```

Unplugged it must read `stepper_x:TRIGGERED`. A disconnected switch reading as
triggered is the point: homing fails immediately instead of driving the carriage
into the end of the rail.

Y and Z read `TRIGGERED` and should be ignored. They are placeholder axes with
nothing wired to gpio16 and gpio22, and an unconnected pin with a pull-up reads high
— which is deliberate, so a stray `G28 Y` fails fast.

### If homing reports "Unknown command: G28.1"

The `homing_override` block must call plain `G28`, not `G28.1`. `G28.1` is a
Marlin command; Klipper does not have it, so the override fails on its first
line and the park move that follows refuses with `Must home axis first`,
leaving the axis unhomed with two errors that do not obviously point at the
config.

Calling `G28` from inside `homing_override` looks like it would recurse
forever and does not: Klipper sets a flag while the override script runs and
dispatches a nested `G28` to the real homing routine.

### Check the motor direction before homing

`homing_positive_dir: True` sends `G28 X` toward the switch at
`homing_speed: 40` mm/s. If the motor turns the other way it drives the
carriage into the far end of the rail at that speed, belt and all. Which way
it turns depends on the order of the coil pairs in the connector and on how
the belt is routed, so it is a property of the machine, not something the
board decides.

**Use the motor direction test on the Calibration tab.** Slide the carriage
to mid-rail by hand, press **Turn motor**, and answer which way it went. It
must move **10 mm toward the switch**. Nothing homes until the test has passed:
the app refuses every home, including the startup home and the hourly patrol,
so a reversed unit can never home the wrong way.

The test is `FORCE_MOVE STEPPER=stepper_x DISTANCE=10 VELOCITY=20` followed by
`M84`. `FORCE_MOVE` ignores endstops and soft limits entirely, which is what
makes it usable before homing and also why the distance is small. `M84` turns
the motor off afterwards, so the carriage slides by hand for another try.

**Answering "away from the switch"** flips `dir_pin` (`gpio10` becomes `!gpio10`
or back again) and restarts Klipper, then asks for the test again. The flipped
pin goes in `~/printer_data/config/motor-direction.cfg`, not in
`printer.cfg`. `printer.cfg` includes that file as its last section, and Klipper
merges a repeated `[stepper_x]` with the later value winning, so the file
overrides the template's `!gpio10`. The installer creates the file empty and
never rewrites it, which is why the fix survives the installer regenerating
`printer.cfg`. Don't edit `dir_pin` in `printer.cfg.example` to fix one unit;
that changes it for every unit.

### Do not jog to X0 until the rail is measured

After homing, Klipper believes the carriage is at `position_endstop` and that
there is that much travel below it. The shipped `890` was measured on one
build; until it has been checked against yours, `G1 X0` is an instruction to
drive the carriage somewhere that may be past the end of the rail.

Work leftward in steps instead, watching:

```bash
python3 /opt/greenthumb/deploy/pi/send-gcode.py "G91"
python3 /opt/greenthumb/deploy/pi/send-gcode.py "G1 X-100 F3000"   # repeat
python3 /opt/greenthumb/deploy/pi/send-gcode.py "G90"
```

The total distance from the trip point to the left end of usable travel is the
real `position_endstop`.

**Setting plant positions.** Jog the carriage until the nozzle sits over a
pot, then use *Use current position* on that plant's card in the Plants tab.
It fills the field without saving, so the number can be checked first. Aim the
nozzle rather than the carriage body: the offset between them is the same
error on every plant.

It refuses an unhomed gantry, because an unhomed axis reports a position
relative to wherever it powered up -- a meaningless number that looks like a
real one. It also refuses anything outside the rail, and warns when the
captured position is within 50 mm of another plant, which is what pressing the
button on the wrong card looks like.

**Plant positions have to fit inside it.** `position_max` is the furthest the
carriage can go, and a plant configured past it simply cannot be reached --
the move is refused and that plant is never watered. The defaults in
`greenthumb/plants.py` are scaled to the travel measured here; if yours is
shorter, they need scaling again. The app asks Klipper for the real limit
rather than keeping its own copy, so it follows `position_max` automatically
once Klipper is restarted. The one copy it does keep is `GANTRY_TRAVEL_MM` in
`.env`, used only while Klipper is not answering, so change it to match.

**Calibrating `position_endstop`.** `position_endstop` is the coordinate at
which the switch trips, and `position_max` is set to the same value, so the trip
point is the right end of usable travel. This build uses `890`. Measure it
against your own mounting, change both together, and keep X0 clear of the hard
stop at the far end. X0 stays the left end of usable travel, so plant positions
are unaffected by which end the switch lives at.

**Homing parks the carriage at X0**, the far end from the switch, rather than
leaving it where it tripped. That is a choice about who reads the screen: the
app shows the carriage position, and `0 mm` means something to the person who
owns one of these, while `890 mm` is a number they cannot interpret. It costs a
full traverse of the rail after every home, so raise the feedrate in
`homing_override` if the wait is irritating.

`homing_positive_dir: True` is stated explicitly. Klipper would infer it from
`position_endstop` sitting at the top of the range, but then a later edit to
`position_max` could silently reverse which way the carriage homes.

## The SKR's power connectors

BigTreeTech's pinout for the board is in
[bigtreetech/SKR-Pico](https://github.com/bigtreetech/SKR-Pico). The two screw
terminals this build uses:

| Silkscreen | Terminals | What it is |
|---|---|---|
| POWER | 12/24V, GND | power **in** |
| HB | IO21, 12/24V | bed output — **the pump** |

Two things to take from that table.

**The `12/24V` terminal on HB is the same node as the supply.** It is the
board's input rail brought out, live whenever the SKR is powered. The other
terminal differs: on POWER it is ground, and on HB it is the output's MOSFET
drain. This is why the pump fuse goes in the positive leg, and why putting the
supply into HB by mistake is the one genuinely damaging error here — the board
appears to power up while the supply's return sits on a MOSFET drain instead
of ground.

**The silkscreen names each terminal**, so there is no guessing: pump positive
goes to `12/24V` through the fuse; pump negative goes to `IO21`.

### Spare switched outputs

Four MOSFET outputs go unused, all low-side like HB and all usable the same
way with an `[output_pin]` section. Pins are from Klipper's stock config for
the board:

| Output | Pin | Connector |
|---|---|---|
| HE (hotend) | gpio23 | screw terminal |
| FAN1 | gpio17 | 2-pin header |
| FAN2 | gpio18 | 2-pin header |
| FAN3 | gpio20 | 2-pin header |

HE is the one to reach for if anything else ever needs switching — a second
pump, a solenoid, a box fan — because like HB it takes real wire without a
crimp. Z-STOP (gpio25) is also free as a spare input.

## Wiring the Pump to SKR Board

The peristaltic pump is controlled via the SKR's **HB (bed) connector**, which
is how Klipper can switch it on and off. It is a screw terminal, so 18 AWG
lands in it directly, and its MOSFET is sized for a bed heater — so a 0.3 A
pump never troubles it.

**HB switches the ground side, not the positive side.** The mosfet sits between
IO21 and ground. The connector's other pin is the board's own 12V input rail
brought out, so it is live whenever the SKR is powered — but the pump does not
run, because its return path through IO21 stays open until Klipper closes the
mosfet.

That is worth being clear about, because it decides where the fuse goes. The
pump's current path is:

```
SKR VIN → HB 12/24V → pump (+) → motor → pump (−) → IO21 → mosfet → GND
```

A fuse protects the pump only if it sits somewhere in *that* loop.

**Wiring — both pump leads land on HB:**
```
HB "12/24V" ──[1A Pump Fuse]──→ Pump (+)
HB "IO21"   ──────────────────→ Pump (−)
```

**Connection summary:**
- HB `12/24V` terminal → 1A fuse → pump positive
- Pump negative → HB `IO21` terminal
- Nothing from the pump goes to the busbar — the SKR's own power feed supplies it

Pump (+) could equally be taken from the busbar, since the HB 12/24V pin is
electrically the same node. Keeping the pair together at the connector just
means one plug to pull and one fuse unambiguously in series with the motor.

### Flyback diode (required)

HB's mosfet is designed for a heater cartridge, which is purely resistive. A
pump is an inductive motor: when the mosfet switches off, the collapsing field
drives the negative terminal above +12V, and that spike can destroy the mosfet.
A flyback diode gives the current a loop through the motor winding instead.

Fit it **across the pump's own two terminals**, in parallel with the motor — not
inline with a wire, and not at the board end.

```
  HB "12/24V"
       │
  [1A Pump Fuse]        in series, at the board end
       │
       ├──────────────┐
       │              │
    Pump (+)         ═╧═   STRIPED band at the top
       │              ▲    (cathode to the positive side)
   [ MOTOR ]          │
       │              │    1N5822, in parallel,
    Pump (−)          │    at the pump end
       │              │
       ├──────────────┘
       │
  HB "IO21" ──→ mosfet ──→ GND
```

**Striped end (cathode) to the positive terminal.** Orientation is not optional.
Reversed, the diode is forward-biased from +12V toward IO21, which is a dead
short through the mosfet.

It does not short at power-up, though, and that is worth being precise about:
the diode's path to ground runs through IO21, and the mosfet holds that open
until Klipper switches it. **A reversed diode draws nothing until the first time
the pump is commanded on**, and blows the 1A fuse then. So a clean power-up is
not evidence the diode is the right way round — check continuity before
powering, rather than letting the fuse answer the question.

### Where the fuse goes, and why

Put the fuse **upstream of the junction** — between the SKR and the `+` block —
not between the block and the pump.

The `+` node joins three things: the feed from the SKR, the diode's cathode, and
the pump's positive lead. A fuse upstream of that branch point is in series with
every path through it. A fuse on the pump branch alone protects only the pump,
and leaves two faults uncovered:

- **A reversed diode.** Its fault path is `12V → diode → IO21 → mosfet → GND`,
  which never passes through a fuse sitting on the pump branch. That short is
  then held back only by the 5A main fuse, and the mosfet fails long before a 5A
  fast-blow responds. The component the diode protects is destroyed by the diode.
- **The block itself.** The `+` node is live whenever the SKR is powered. A
  bridged connector or chafed insulation there is unfused for the same reason.

A fuse on the pump branch also sits *inside* the flyback loop, so the circulating
current at turn-off runs `motor → diode → fuse → motor`, adding length to the one
loop that is supposed to be short.

Part: a **1N5822** (3A Schottky) is comfortable overkill for a 0.2-0.3A pump and
costs the same as anything smaller, so it is the easy choice. A 1N5817 or 1N4001
is electrically adequate here too. Schottky parts switch faster and clamp the
spike more cleanly than a 1N400x.

### Mounting it: a junction block at the pump

Mount the diode on a pair of 3-way lever connectors (Wago 221 or similar) next
to the pump. Nothing is soldered to the pump terminals: the diode is the part
most worth being able to inspect or replace, and a joint you cannot open is a
joint you cannot check. All three slots of a lever connector are one node
internally, so each block becomes a junction of three conductors:

```
  SKR HB "12/24V" ──[1A fast-blow]──┐
                                     │
                          ┌──────────┴──────────┐
                          │  "+" BLOCK (3-way)  │   fused feed · cathode · pump+
                          └────┬──────────┬─────┘
                               │          │
                 STRIPED end  ═╧═         └──────────→ Pump (+)
                               ▲  1N5822
                               │
                          ┌────┴─────────────────┐
                          │  "−" BLOCK (3-way)   │   IO21 · anode · pump−
                          └────┬──────────┬──────┘
                               │          └──────────→ Pump (−)
  SKR HB "IO21" ──────────────┘
```

That puts the diode in parallel with the motor, cathode to positive, downstream
of the fuse — the topology the diagram above describes. Four things to respect:

- **Keep the block-to-pump leads short**, under about 10 cm, with the two leads
  running together. Wire between the diode and the winding is unprotected
  inductance, which is the whole thing the diode exists to absorb.
- **The "+" block is live whenever the SKR is powered.** HB's 12/24V pin is the
  board's input rail, not a switched output — the pump is off because IO21 is
  open, not because the positive side is dead. Power the board down before
  opening the block, and do not assume an idle pump means a safe node.
- **Seat the diode leads fully.** They are stiff 0.9 mm solid wire, within a
  Wago 221's range, but leave a few millimeters straight out of the diode body
  before any bend so the glass seal is not stressed, and sleeve the legs.
- **Label the block.** Reinstalling the diode backwards during maintenance is
  the one mistake that costs a mosfet, and nothing about the assembled block
  makes the orientation obvious.

Before powering it, check continuity across the pump terminals both ways with
the board off: the motor winding in one direction, the diode's forward drop in
the other. A dead short either way means a reversed diode or a bridged lead.

If the pump is mounted through an enclosure wall with the tube head outside and
the motor terminals inside, the block belongs inside with the terminals. Mount it
above the pump rather than beneath it.

The pump is declared in `printer.cfg` as an `[output_pin]`, not a heater:

```
[output_pin pump]
pin: gpio21
value: 0
shutdown_value: 0
```

`shutdown_value: 0` stops the pump if Klipper errors out mid-dose. It is
deliberately not a `[heater_generic]` — that requires a temperature sensor, and
Klipper's `verify_heater` watchdog would fault partway through every watering
when commanded heat produced no temperature rise.

The backend doses with `SET_PIN PIN=pump VALUE=1`, a `G4` dwell, then
`SET_PIN PIN=pump VALUE=0`, sent as a single script so the switch-off is queued
on the MCU and a dropped connection cannot strand the pump running.

See [POWER_SYSTEM.md](../POWER_SYSTEM.md) for complete busbar and fusing specifications.

## Wiring the Soil Sensors

Four Adafruit STEMMA soil moisture sensors hang off a passive I2C hub on the Pi's
**Bus 1**. Each needs a unique address; addressing, the `.env` setting and the
per-plant mapping are in [SENSOR_WIRING.md](../SENSOR_WIRING.md).

### Pi header pins

```
Hub red (3.3V) ----> Pin 1   (or pin 17)
Hub blue (SDA) ----> Pin 3   (GPIO 2)
Hub yellow (SCL) --> Pin 5   (GPIO 3)
Hub black (GND) ---> Pin 9   (or any GND: 14, 20, 25, 30, 34, 39)
```

Not pin 6: the SKR Pico's cable takes pins 2–10 of the outer row, 6 included
([SKR_PICO.md](SKR_PICO.md)).

Bus 1 is what `i2cdetect -y 1` queries and what the install script's
`dtparam=i2c_arm_baudrate` applies to. Nothing else in the build touches these
pins — the LED strip is on the SKR Pico's RGB header, not the Pi.

**Power the sensors from 3.3V, not 5V.** The STEMMA boards and the Pi's I2C pins
are both 3.3V parts, and the pull-ups discussed below reference whatever the
sensors are fed. Feeding them 5V puts 5V on SDA and SCL through those pull-ups,
which the Pi's pins are not tolerant of.

### Cable length and bus capacitance

The soil sensors hang off a hub tree rather than home runs back to the Pi. Two
sub-hubs hang over the plants on the front rail; a branch hub in the
electronics box joins them to the Pi:

| Run | Length |
|---|---|
| 4 × sensor drops into the two sub-hubs | 200 mm each |
| Left sub-hub → branch hub in the box | 500 mm |
| Right sub-hub → branch hub in the box | 500 mm |
| Branch hub → Pi | 150 mm |
| **Total** | **≈ 2.0 m** |

The two sub-hub runs do not have to match — they are separate branches, and only
the total matters. Both are 500 mm here because that reaches from either side.

The sensor drops stay at 200 mm wherever the hubs are, so hanging the hubs
closer buys a tidier route and freer probe placement rather than less cable.
The 2.0 m total and the capacitance below are the real figures, not a stage on
the way to something shorter.

**Total bus capacitance is what matters, not the longest run**, and it is the sum
of every branch. I2C allows 400 pF; at roughly 60 pF/m that 2.0 m contributes
about 120 pF, plus ~10 pF per sensor pin and a little for the three hub boards.
Call it 172 pF, so about 43% of budget. The tree also uses *less* cable than
home running each sensor would.

If your runs differ, redo that sum rather than comparing against the total here —
the figure that matters is the sum of every branch, not the longest one.

**Measured, as a baseline.** A 120 s soak at 50 kHz with the harness open and
nothing else in the loom. Taken on an earlier, shorter layout with everything
on the back rail, so it is the number the front-rail tree has to match rather
than a measurement of it:

```
addr     reads  errors    rate  raw min/mean/max       verdict
0x36       474       0   0.00%  332 / 338 / 345        clean
0x37       474       0   0.00%  322 / 328 / 334        clean
0x38       474       0   0.00%  327 / 332 / 337        clean
0x39       474       0   0.00%  320 / 324 / 328        clean
```

1896 reads, no errors, and a raw spread of only 6-13 counts per address — so the
bus was quiet, not merely working. Re-soak after moving the hubs and keep that
result as the new baseline; matching this means the longer runs cost nothing.
Worth keeping as the reference point: once the
LED data line and stepper leads are in the loom, a soak that degrades against
this is a routing problem rather than a cable-length or pull-up problem, which
narrows the search considerably.

Too much capacitance slows the rise time of SDA and SCL, so the line has not
reached a valid high when the clock samples it. It does not fail cleanly — you
get occasional NACKs, which surface here as sensors randomly reporting `-1`.

Three things keep it healthy:

- **The I2C clock is set to 50 kHz** by the install script
  (`dtparam=i2c_arm_baudrate` in the boot config, applied after a reboot). Half
  the default speed means twice the time for the line to rise. The sensors are
  read once a minute, so the lost bandwidth costs nothing.
- **Use passive hubs with no pull-up resistors.** Each STEMMA sensor already
  carries 10 kΩ pull-ups; four in parallel with the Pi's built-in 1.8 kΩ is
  already about 1 kΩ, or 3.3 mA, which is at the I2C sink limit. Every hub that
  adds its own drags that lower until the sensors cannot pull the line
  convincingly low. If your hubs have them, remove the resistors rather than
  buying different hubs.
- **Route away from the LED data line and the stepper wiring.** 2 m of I2C run
  parallel to an 800 kHz addressable-LED data line will cause more trouble than the
  capacitance ever will. Crossing at right angles is fine; running alongside is
  not. Sharing a few centimeters near the Pi header is harmless.

Verify with a soak test rather than a single read:

```bash
cd /opt/greenthumb && .venv/bin/python -m greenthumb.hardware.soil_sensors --soak 120
```

Clean means zero errors. Under 1% is tolerable. Above that, slow the clock
further, check the hubs for stacked pull-ups, and look at routing. Exit status is
non-zero when any populated address exceeds 1%, so it can gate a scripted check.

## Plumbing layout

Vertical order matters more than anything else about the water path. Top to
bottom: **nozzle, pump, reservoir.**

"Nozzle" here is the open end of the outlet tube, held over the pot by the
gantry face. There is no fitting to buy — the tube just dribbles.

```
   HIGH POINT  ──────── top of the outlet run
     │      ╲
     │       ╲  falling leg
     │        ╲
     │       NOZZLE  ──────── over the pot
     │
     │   outlet line (rising)
     │
   PUMP  ────────────── above the reservoir water line
     │
     │   suction line, short and steadily rising
     │
   RESERVOIR  ───────── lowest; water line below the nozzle
```

### Nozzle above the reservoir water line

This is the safety-critical one. A siphon can only run downhill, so with the
tank at the bottom a failed tube seal or a popped fitting means nothing happens
— the water has nowhere to go. Invert it and the same failure drains the whole
tank onto the floor.

What makes this safe rather than merely lucky is that **a stopped peristaltic
pump is a closed valve**: its rollers occlude the tube, so there is no open path
even when it is off. That is also why raising the reservoir would not let you
drop the pump — you would just be relying on that same occlusion to hold back a
gravity feed permanently instead of only while idle.

### Pump above the water line

The pump does not need to sit below the water; peristaltic pumps self-prime.
The cost is that the pump inlet becomes the *highest* point of the suction line
and so the first place to go dry if prime slips. That is a non-event in itself —
prime recovers in seconds.

Keep the suction line short and steadily rising, with no high spots to trap air.
Suction joints are far less forgiving than pressure joints: a pinhole that would
never drip on the outlet side will break prime on the inlet side.

### Reservoir, and the suction tube

A tank with a **bottom or side bulkhead outlet** is the tidier option: the tube
leaves at the lowest point and stays wet whenever there is water above it. Worth
looking for — *bulkhead fitting*, *hydroponic reservoir with drain*, or any tank
sold with a spigot. A plain tank plus an aftermarket bulkhead fitting works too.

**A tube simply dipped in from the top is fine.** It needs no fittings and
pumps identically. Two things to watch, both about prime:

- **The rim crossing is a high spot**, which is exactly what a suction line is
  not supposed to have. Keep it as low as you can — through a hole in the lid
  rather than over the edge — and keep the whole run short.
- **Weight the intake end** so it stays at the bottom. A tube that floats up as
  the tank drains starts sucking air well before the tank is empty.

## Wiring the LED Strip

Supported strips, selectable as **LED strip type** in the Calibration tab:

All 12V. A 5V strip is deliberately not supported: sixty 5V pixels pull about
3.6A, well past what the SKR Pico's 5V regulator can give on top of the Pi.

| Chip | Supply | Pixels | Pads | Notes |
|---|---|---|---|---|
| **WS2811** | 12V | one per **3** LEDs | 3 | **Default.** Set LED count to LEDs / 3 |
| WS2815 | 12V | one per LED | 4 | 4th pad is a backup data line |
| GS8208 | 12V | one per LED | 3 | Often sold as "12V WS2812B" |

Klipper drives all three with the same 800 kHz timing, so the type sets how
many pixels there are and the usual channel order. Picking the wrong one lights
the wrong number of pixels in the wrong colors. Only the WS2811 has been run on
this build since the strip moved to the motion board; WS2815 and GS8208 should
work at that timing but are untested. **To tell 12V strips apart, check the
cut marks.** Cuttable between every LED means one pixel per LED (WS2815 /
GS8208); cuttable only every third LED means WS2811.

```
12V Busbar (+) --[2A Fuse]--> Strip +V
Busbar GND -----------------> Strip GND --+-- SKR Pico RGB header GND
SKR Pico RGB header IO24 -----------------+-> Strip DIN
SKR Pico RGB header 5V: leave empty
```

**The strip runs off the SKR Pico's RGB header** (`GND IO24 5V`), driven by
Klipper's `[neopixel strip]` on `gpio24`. It is not on the board's edge: it is
the left one of the two 3-pin connectors set in from the bottom edge, above the
endstop row, with E0-STOP on its right. The pinout image prints its label
under Y-STOP, which is not where the connector is. Data on the middle pin, GND
on the left, 5V (right) empty. The
board buffers that pin to 5V through a 74HCT365, so the strip gets a clean 5V
data signal. It used to hang off the Pi's GPIO10 at a bare 3.3V, which one
batch of WS2811 strip misread (stable colors, with random groups latching the
wrong one now and then), and which cost a Pi 3 A+ its pin 19. Nothing for the
strip goes on the Pi's header any more.

**Only IO24 and GND come from the header.** The strip takes its 12V from the
busbar through the 2A fuse. The header's 5V pin stays empty: it is the same
5V rail that feeds the Pi.

The 2A fuse is what keeps a shorted solder joint at the strip's input end from
taking down the Pi and the motion board with it. Don't skip it. Sizing and the
5V case are in [POWER_SYSTEM.md](../POWER_SYSTEM.md).

**Ground goes to both the busbar and the header.** The data line is measured
against ground, and without a shared reference the strip sees garbage or
nothing. Connect ground before power, and check with a meter that the strip's
12V pad and its data pad are not connected to each other.

Run data and ground side by side, twisted together if you can, all the way to
the strip end. A data line with its ground return right next to it picks up
far less interference than one routed on its own.

**12V, not 5V.** The data side is 5V either way, but a 5V strip would also
need 5V *power*, up to about 3.6A at 60 LEDs, and the only 5V on the planter is
the Pico's rail that already runs the Pi. The 12V strips draw around 1.2-1.5A at
60 LEDs full white from the 12V supply, which never touches that rail.

**How frames reach the strip.** The planter sends `SET_LED` commands through
Klipper: one command when the whole strip is one color, otherwise one per
pixel that changed (at most 20 on the WS2811 strip). Static modes send only
when something changes, plus a full resend every 30 seconds in case Klipper
restarted. Rainbow runs at 5 frames a second, about 100 commands a second, and
its fastest setting is a 20-second cycle. Klipper runs commands one at a time
and every move waits for the gantry to stop, so **the lights pause while the
gantry moves** and catch up when it stops. That is deliberate: LED traffic
never interleaves with motion. Check from the Pi with:

```bash
python3 /opt/greenthumb/deploy/pi/send-gcode.py "SET_LED LED=strip RED=1 GREEN=0 BLUE=0 SYNC=0"
```

Every group on the strip should go the same solid red. In printer.cfg the
chain is declared as 60 pixels in RGB order whatever the strip: the planter
sends only as many pixels as the strip has and does its own channel ordering,
so changing the strip type or color order never touches printer.cfg.

If red and green come out swapped, change **LED color order** in settings.
Selecting a strip type resets that order to the one that chip normally uses, so
choose the type first and adjust the order afterwards.

## Connecting the Camera

Optional, and an add-on rather than part of a base unit. A **Camera Module 3
Wide** on the standard 15-pin CSI ribbon, into the Pi's camera connector.

There is no UI for this. The API serves the stream and nothing else consumes
it, so reach it with a browser or curl.

The Wide covers roughly 3.5 times its standoff, against 1.5 times for the
75-degree version, so it is the one to fit. Even so, **this frame does not have
the 260 mm of standoff that 890 mm of rail would need**, so a fixed camera sees
part of the rail rather than all four plants. Aim it at whatever matters most
and expect the ends to fall outside the shot.

Lift the latch on the Pi's camera connector, slide the ribbon in with the
**silver contacts facing away from the Ethernet/USB end**, and press the latch
down. The ribbon wants a gentle curve; a sharp fold cracks the traces.

Check what it actually sees by fetching one frame, which is cheaper than
holding a stream open:

```bash
curl -s localhost:8000/api/v1/camera/snapshot -o frame.jpg
```

To watch it live, open `http://herman.local/api/v1/camera/stream` in a browser.
An MJPEG response plays in a plain `<img>`, so a browser renders it with no
player.

**Only one process can hold the camera at a time.** The API takes it while
somebody is reading the stream and releases it about fifteen seconds after the
last reader disconnects. So `rpicam-hello` run by hand while a stream is open
will fail to acquire the camera - that is the two of them competing, not a
fault. Close the stream, wait, and try again.

Bringing it up, in order, so a failure points at one thing:

```bash
rpicam-hello --list-cameras     # the sensor is detected at all
rpicam-vid -t 2000 --codec mjpeg -o /tmp/test.mjpeg   # capture works
curl -s localhost:8000/api/v1/camera                  # the API agrees
```

If `--list-cameras` finds nothing, it is the ribbon or its seating, and nothing
further along can work. If capture works but the API says `fitted: false`,
`rpicam-vid` is not on the service's PATH. If the picture is live but lags in
jerky batches, nginx is buffering it - check that the
`/api/v1/camera/stream` location in `deploy/nginx/greenthumb.conf` carries
`proxy_buffering off`.

**The service account needs the `video` group**, and the installer does not
add it. libcamera reaches the sensor through `/dev/video*` and `/dev/media*`,
both owned by that group, and the API runs as `pi`. Without it the capture
fails in a way that looks like no camera at all:

```bash
sudo usermod -aG video pi
sudo systemctl restart greenthumb-api
```

The live view is local only. Nothing is recorded and nothing leaves the
network - see [PRIVACY_SECURITY_SPEC.md](../PRIVACY_SECURITY_SPEC.md).

## Harness routing

Dress the wiring as **two groups that do not run alongside each other**:

```
  POWER / MOTION  (may share one bundle)      SIGNAL  (separate runs)
  ────────────────────────────────────        ──────────────────────────
  stepper motor leads                         I2C soil sensor tree
  pump power (HB pair)                       LED data line (Pico RGB)
  X endstop pair (X-STOP)                     camera ribbon
```

Crossing between groups at right angles is fine. Running parallel for any
distance is what causes trouble.

### Why the first group can share a bundle

The aggressor is the stepper leads, not the pump. With `stealthchop_threshold:
999999` the TMC2209 sits in stealthChop permanently — roughly 23 kHz voltage PWM
at `run_current: 0.7` — and those leads stay active even with the carriage
parked, because holding current is chopped too. The pump is the milder one: a
0.2-0.3A brushed motor with two switching events per dose.

The endstop would normally be the victim, except that **the way it is wired keeps
it out of trouble**. `endstop_pin: ^gpio4` with an NC switch means the untriggered
state is *switch closed*, so gpio4 is tied to ground through a few ohms of contact
resistance for the whole approach. Capacitive coupling from a 12V bundle cannot
lift that to a logic high. The high-impedance state — the MCU's internal pull-up,
tens of kΩ — only exists *after* the switch trips, by which point homing has
already stopped. Klipper also wants `endstop_sample_count` consecutive agreeing
samples (4, 15 µs apart) before it believes a transition, which filters anything
shorter than about 60 µs.

Nothing in the bundle is above 12V, so there is no isolation or insulation
concern, and at 0.7A and 0.3A bundling derates nothing worth calculating.

### Keep each pair paired

Loop area is what couples, and a pair carrying equal and opposite current has
almost none. So:

- **Use the stock 4-conductor motor cable.** Don't pull individual conductors
  into different parts of the bundle; keep each coil's two wires together.
- **Keep the endstop's two wires together**, twisted if convenient. One wire in
  the bundle with its ground returning by some other path is the one arrangement
  that would actually pick up noise.

### Testing it from the UI

The Calibration tab's **Watch for 20s** button reads the switch once a second
and interprets each reading, which saves going to `QUERY_ENDSTOPS` by hand. Press
the switch while it runs and watch the reading follow.

That live watch is the test worth doing, because a single reading cannot tell
a switch on the NO terminal from a broken wire -- wired normally closed, both
read triggered with the carriage parked away from the switch. Pressing the
switch separates them: a NO contact closes and the reading flips to open, a
broken circuit does not change at all.

It takes the gantry lock while it reads, because Klipper waits for any move in
flight before answering an endstop query. During a watering cycle it will say
the gantry is busy rather than hang.

### The NC wiring is load-bearing

When `QUERY_ENDSTOPS` reads inverted, the tempting fix is to add `!` to the pin
and move on. It does make the reading correct — `^!gpio4` is the normally-open
config — but it costs both properties this section depends on. Wired NO, the pin
floats on the internal pull-up for the whole homing approach instead of being
clamped to ground, which is the susceptible arrangement in a shared bundle; and a
broken wire becomes indistinguishable from a healthy untriggered switch.

So if the reading is backwards, re-trace the switch for the pair that is closed
with the lever released and move the signal wire there, rather than flipping the
config.

### Signal runs

The I2C tree is the genuinely sensitive bus in this system: open-drain, about 1 kΩ
of effective pull-up, and deliberately slowed to 50 kHz. It fails as intermittent
`-1` readings rather than cleanly, so give it its own route and verify with a soak
rather than a single read — see
[Cable length and bus capacitance](#cable-length-and-bus-capacitance). Soak it
after any change to how the harness is dressed, not just after changing a cable:

```bash
cd /opt/greenthumb && .venv/bin/python -m greenthumb.hardware.soil_sensors --soak 120
```

The LED data line belongs in this group as an aggressor rather than a victim —
800 kHz edges that the I2C run in particular should stay away from.

## Troubleshooting

If the installation script disconnects or fails, use these commands to diagnose:

**Check service status:**
```bash
sudo systemctl status klipper
sudo systemctl status greenthumb-api.service
sudo systemctl status nginx
```

**Check Klipper logs:**
```bash
tail -50 ~/klipper_logs/klippy.log
```

**Check the API logs:**
```bash
sudo journalctl -u greenthumb-api.service -n 50
```

**Find out why the Pi reset or dropped off the network:** the installer keeps
the system log across reboots, so the end of the previous boot is still there.
It just stopping, with no shutdown messages, means the power went.
```bash
sudo journalctl -b -1 -n 80 --no-pager
```

**Verify directories exist:**
```bash
ls -la /opt/greenthumb/
ls -la ~/printer_data/config/
```

**Restart services if needed:**
```bash
sudo systemctl restart klipper
sudo systemctl restart greenthumb-api.service
sudo systemctl restart nginx
```

If the install script fails midway, you can safely re-run it — it checks for existing installations and skips already-completed steps.

## Safety

- Keep the first gantry tests very short.
- Confirm the gantry can move freely before sending motion commands from the UI.
- Use a physical e-stop or kill switch for early hardware testing.
