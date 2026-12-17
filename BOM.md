# Herman Bill of Materials (Initial Prototype / Production Planning)

Parts, quantities and cost. Prices are per planter at prototype quantities —
what one unit costs to build today, not a volume quote.

**Most unit prices are `TBD`.** They get filled in from real invoices rather
than estimated, the same way [PRINTED_PARTS.md](PRINTED_PARTS.md) was. A line
with a `TBD` unit price has a `TBD` line total, and any section containing one
cannot be subtotalled yet.

**Source** says where a line comes from. `Maker` means it ships in the
Maker Kit's hardware kit (see *Hardware kit* below). `BYO` is what the
builder already has, tools included. Any other name is the store
it is bought from, and blank means the store is still to be filled in. `TBD`
means it is not decided yet whether the kit includes it. The website's *Buy
parts* step lists every line the builder buys, with its store, from
`herman-web/src/data/shopping.ts`, so change both together. The Ready Kit ships everything except the shelf and the
reservoir.

The **Printed Parts Pack** is an add-on to the Maker Kit: every printed part, printed
by us with its heat-set inserts already pressed in. A Maker Kit with it ships
the same lines, but the inserts arrive in the parts instead of loose, and the
builder buys no filament.

## Cost summary

| Section | Priced so far | Lines still to price |
|---|---|---|
| Core structure | $157.07 | 1 — googly eyes |
| Printed parts — filament | $12.25 | complete — 1,021 g at $12 per kg |
| Printed parts — fasteners and inserts | $21.85 | complete — $19.63 in PRINTED_PARTS.md, plus $2.22 of spare inserts for the insert test block |
| Motion and control | $43.40 | 4 — harness heat shrink, pump heat shrink, 18 AWG wire, ferruled lead |
| Compute and monitoring | $40.00 | complete |
| Sensing | $61.10 | 1 — heat shrink |
| Watering system | $45.16 | complete |
| Lighting | $10.60 | 1 — hook-up wire |
| Power and electronics | $17.30 | complete |
| **Running total** | **$408.73** | **7 lines outstanding** |

Close to final. Seven lines are left: the gantry harness's heat shrink, the
small heat shrink on the pump's solder joints, 18 AWG wire and ferruled lead, the sensor cables' heat shrink, the LED strip's
hook-up wire, and the gantry face's googly eyes. They are short
lengths of wire and tubing and two stick-on eyes, so a finished prototype comes to a little over
**$408**.

Two lines carry no cost on purpose: the reservoir and the superglue are the
builder's own. And there is no bought nozzle — the tube is held by a printed part.

## Add-on packs

The Maker Kit has add-ons that take one part of the build off the builder's
hands. Each is priced from the lines below it, plus labour. Printed parts are
never inside a pack: they are their own add-on, so a builder who can print
still gets every pack. The rest of the motion parts, the rail, belt,
pulleys, tensioner, T nuts and cable chain, need no work before the gantry is
built, so they are in no pack. Counting each line once, the shopping list
($248.00), the hardware kit ($68.48) and the filament ($12.25) come to the
whole planter except the shelf and the reservoir: **$328.73** of parts.

| Add-on | Lines it takes | Parts cost | Work done for the builder |
|---|---|---|---|
| Printed Parts Pack | filament, the 38 heat-set inserts | $21.69 | printing, fitting the inserts |
| Sensor Pack | the 4 sensors and their 200 mm cables, the 2 side hubs and their 500 mm cables, the heat shrink | $56.00 + heat shrink | address pads soldered, cables made up and sealed |
| Gantry Pack | everything on the right-hand gantry end: motor, limit switch, pump, the pump and wiring harness lines in *Motion and control*, the 1 A fuse, the flyback diode, tubing | $51.90 + harness and pump heat shrink, 18 AWG wire, ferruled lead | pump leads soldered and sealed, pump harness built and its diode checked, home switch rewired and checked, motor, switch and pump leads made up into one labeled harness |
| Light Pack | the LED strip and its hook-up wire | $10.00 + hook-up wire | cable soldered to the strip and sealed |
| Boards Pack | SKR Pico, Pi, microSD, power supply, DC jack, 5 A fuse, 14 AWG wire, the 3 Wagos, the branch hub, the QT to Dupont cable and its 5-pin housing, and the LED harness: the 2 A fuse, the 22 AWG wires and the 3 lever nuts | $101.60 | the whole electronics box: Pico flashed, SD card set up, the board's screw terminals wired, busbar wired, the sensor hub's cable made up, the LED harness made up |

The hardware kit ($68.48, plus the lines still to price) is the same
whichever add-ons are bought. A pack brings its own copies of the hardware-kit
lines it uses, already made up: the inserts in the Printed Parts Pack, the
pump harness and fuse in the Gantry Pack, the sensor cables in the Sensor
Pack, the power, sensor hub and LED harness parts in the Boards Pack. With a
pack, the matching loose parts in the kit are spares.

## Hardware kit

Every Maker Kit ships a **hardware kit**: the small, hard-to-find parts, so a
builder never buys a pack of a hundred to use two. It is every `Maker` line
in this file and in [PRINTED_PARTS.md](PRINTED_PARTS.md): **$68.48**, plus the
lines still to price.

- **Fasteners:** 38 heat-set inserts (28 M4 long, 6 M3 long, 4 M5 short), plus
  9 spares for the insert test block, 3 of each size · M4×12 socket cap ×20
  (19 into inserts, 1 belt clamp bolt) · M4×8 ×6 · M5×16 ×6 · M3×10 ×6 ·
  M3×6 ×4 · M5×10 flat head ×4 · #4 × 3/8" ×24 (22 into printed parts, 2 for the
  cable chain's end bracket) · M5 shoulder bolts ×3
- **Motion:** GT2 belt (about 2.1 m), GT2 drive pulley, 3 GT2 idler pulleys,
  belt tensioner block, 4 M5 T nuts, mechanical limit switch
- **Electrical:** Wagos (one 5-slot, two 3-slot), 5 lever nuts (2 pump,
  3 LED), 1N5822 flyback diode, 5 A, 2 A and 1 A fast-blow fuses in inline
  holders, panel-mount DC jack, wire (14 AWG, 18 AWG, 22 AWG, and 3-conductor
  20 AWG), 18 AWG ferruled lead, heat shrink (3/4" for the gantry harness,
  small for the pump joints, and the sensor sizes)
- **Sensing:** 4 STEMMA to STEMMA QT cables (200 mm), 2 STEMMA QT cables
  (500 mm), STEMMA QT to Dupont cable, 5-pin Dupont housing
- **Watering:** tubing and barb fittings
- **Other:** 2 googly eyes, 18 mm

Not in it: the parts on the website's shopping list, which the builder buys
(rail, cable chain, SKR Pico, Pi, microSD, power supply, soil sensors, hubs,
motor, pump, LED strip), and the builder's own tools, superglue included.

## Core structure

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| IKEA VITTSJÖ frame | 1 | $80.00 | $80.00 | IKEA | as-is; includes both shelves |
| 2020 aluminium extrusion rail, 1000 mm | 1 | $50.00 | $50.00 | VBX.com | comes with the gantry plate. 890 mm usable travel |
| T nuts | 4 | $0.50 | $2.00 | Maker | M5; one on top of and one under the rail at each end, for the gantry covers' screws |
| GT2 belt | 1 | $4.00 | $4.00 | Maker | roughly twice the rail plus pulley wrap, so about 2.1 m |
| GT2 drive pulley | 1 | $2.00 | $2.00 | Maker | motor end |
| GT2 idler pulley | 3 | $2.00 | $6.00 | Maker | ride on the shoulder bolts in the gantry holder fronts |
| NEMA 17 stepper motor, 42 × 23 mm, with its cable | 1 | $11.00 | $11.00 | Amazon | right-hand gantry holder |
| Belt tensioner block | 1 | $2.00 | $2.00 | Maker | aluminium, 40 × 10 × 5 mm; clamps the belt |
| M4×12 socket cap, belt clamp bolt | 1 | $0.07 | $0.07 | Maker | holds the belt in the tensioner block |
| Googly eyes, 18 mm | 2 | TBD | TBD | Maker | stick into the two round 18.2 mm recesses on the gantry face |

## Printed parts

Weights, heat-set inserts, screws and their costs are tracked in
**[PRINTED_PARTS.md](PRINTED_PARTS.md)** — 15 parts at 1,021 g, plus $19.63 of
fasteners across 111 pieces. Covers the gantry holders and covers, the V-slot
adapter, the gantry face, the electronics holder, and the STEMMA QT sub
hubs. The cable chain is bought, with its own end brackets, under the watering
system.

The hardware kit also carries spare inserts for the **insert test block**, a
practice print, so a first-timer can ruin a few before the real parts:

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| Spare heat-set insert, M4 (long) | 3 | $0.25 | $0.75 | Maker | insert test block |
| Spare heat-set insert, M3 (long) | 3 | $0.24 | $0.72 | Maker | insert test block |
| Spare heat-set insert, M5 (short) | 3 | $0.25 | $0.75 | Maker | insert test block |

**$2.22**, on top of PRINTED_PARTS.md's $19.63.

## Motion and control

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| BTT SKR Pico | 1 | $40.00 | $40.00 | BIQU or Alibaba | TMC2209 drivers are **embedded**; often cheaper on Alibaba. Comes with the 5-wire cable to the Pi |
| Heat shrink, 3/4", 3:1 | 20 in | TBD | TBD | Maker | the gantry harness: motor, home switch and pump leads in one run |
| Heat shrink, small | 2 pieces | TBD | TBD | Maker | the pump's two solder joints, where its leads meet its terminals |
| Wire, 18 AWG | 30 in | TBD | TBD | Maker | the pump run |
| Lever nuts | 2 | $0.20 | $0.40 | Maker | pump harness: the diode and the pump leads meet in them, beside the pump |
| Ferruled lead, 18 AWG | 4 in | TBD | TBD | Maker | pump to SKR Pico harness, into the HB screw terminal |
| Mechanical limit switch, X homing | 1 | $3.00 | $3.00 | Maker | wired normally-closed |

The limit switch is wired normally-closed. Printer endstop modules are usually
sold 3-pin; one wire comes off — see [deploy/README.md](deploy/README.md) for
which.

Motion power and fuse protection live in *Power and electronics* rather than
being duplicated here; there is one 12 V supply for the whole machine.

## Compute and monitoring

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| Raspberry Pi 3 Model A+ | 1 | $30.00 | $30.00 | PiShop | production target; allow +$20 for a larger board or a price rise |
| MicroSD card, 32 GB | 1 | $10.00 | $10.00 | Various |  |

**Subtotal $40.00.** The Pi is powered
from the SKR Pico's own 5 V regulator, so there is no separate step-down to
buy; see [deploy/SKR_PICO.md](deploy/SKR_PICO.md).

**Production target: Raspberry Pi 3 Model A+.** Chosen on cost. Same BCM2837B0
and 1.4 GHz quad A53 as the 3 B+, dual-band WiFi, and the same 40-pin pinout —
so nothing about the wiring changes. What differs: 512 MB RAM, a single USB-A
port, no Ethernet, and a smaller 65 × 56 mm board with the same mounting
pattern. See the hardware notes in [ROADMAP.md](ROADMAP.md) for the
two things still to validate before this is locked.

**Boards to test, highest to lowest.** Each step answers whether the stack
still fits as RAM and ports come off:

| Board | RAM | What it adds to the test |
|---|---|---|
| Pi 4 (1 GB) | 1 GB | development board; every measurement so far is from here |
| Pi 3 B | 1 GB | the 3 B+ without dual-band WiFi, BT 4.2 or gigabit Ethernet — none of which this uses |
| Pi 3 B+ | 1 GB | same 85 × 56 mm outline and mounting holes as the Pi 4 |
| Pi 3 A+ | 512 MB | the production target, and the only one that tests anything new |

The A+ is the one that matters: the only 512 MB board and the only one
without Ethernet. **If the
on-device frontend build fits on the A+, it fits on everything above it** — so
test that first rather than working down the list.

**The A+ is in production until at least January 2030**, per Raspberry Pi's
own obsolescence statement. Worth having written down, because several retailer
listings still show the older January 2026 date, and that would mean the board
was already past its declared window. It is not. Nothing is forcing a change.

**Not worth it: Pi Zero 2 W.** It is hard to buy at list price, saves only
about $10 a unit, and needs a mounting pattern of its own. Revisit if supply
normalizes *and* volume makes that saving worth a second chassis.

**Not suitable at all:** Pi Zero / Zero W and any ARMv6 Pi. No 64-bit, and
NodeSource ships no ARMv6 packages — though note that second objection
disappears once the frontend ships prebuilt, since no Node runs on the device
at all. What remains is the disqualifier: one ARMv11 core at 1 GHz shared
between the Klipper host, the API and nginx, and Klipper's host loop is
latency-sensitive.

## Sensing

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| Capacitive soil moisture sensor (Adafruit STEMMA) | 4 | $9.00 | $36.00 | Adafruit | [product 4026](https://www.adafruit.com/product/4026); one per plant; its cable is the line below |
| STEMMA to STEMMA QT cable (JST PH to JST SH), 200 mm | 4 | $2.00 | $8.00 | Maker | [Adafruit product 4424](https://www.adafruit.com/product/4424); each sensor to its sub hub. The sensor's port is the larger JST PH, so a plain QT cable won't fit it |
| STEMMA QT (Qwiic) to Dupont header cable, 150 mm | 1 | $2.00 | $2.00 | Maker | [Adafruit product 4397](https://www.adafruit.com/product/4397) (out of stock there in December 2026; Adafruit links to it on DigiKey); the branch hub to the Pi's header pins |
| 5-pin Dupont housing | 1 | $0.10 | $0.10 | Maker | in the hardware kit; the builder is encouraged to move the cable above's four Dupont contacts into it: red, blue, yellow, empty, black, so it goes onto Pi pins 1–9 in one piece |
| STEMMA QT 5-port passive hub | 3 | $3.00 | $9.00 | Adafruit | [product 5625](https://www.adafruit.com/product/5625); two sub hubs over the plants, and a branch hub in the electronics box |
| STEMMA QT cable, 500 mm, heat-shrunk | 2 | $3.00 | $6.00 | Maker | each sub hub to the branch hub |
| Heat shrink, 3 sizes | per sensor, ×4 | TBD | TBD | Maker | sizes, lengths and order TBD. Over each sensor's electronics, the cable's connector and the 200 mm cable, leaving a short free end to plug into the sub hub |

**Three hubs.** A left and a right sub hub hang over the plants on the front
rail, feeding two sensors each over 200 mm cables. Each runs 500 mm back to a
branch hub in the electronics box, and 200 mm joins that to the Pi. Keeping
the bus off the back rail takes it away from the stepper, the pump and the LED
data line; see [SENSOR_WIRING.md](SENSOR_WIRING.md).

Three sensor address pads (A0/A1) give the sensors unique I2C addresses; those
are solder pads on the sensors rather than a purchased part.

## Watering system

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| 12 V peristaltic pump | 1 | $30.00 | $30.00 | Adafruit | [product 1150](https://www.adafruit.com/product/1150); not tapped — mounts on M3 inserts |
| Reservoir | 1 | BYO | — | BYO | top-loaded; a Nalgene works |
| Tubing and barb fittings | 1 set | $5.00 | $5.00 | Maker | |
| Cable chain, S10, 1 m | 1 | $10.00 | $10.00 | Amazon | carries the tube to the carriage. Moving end takes 2 × M4×8 into the V-slot adapter; the chain folds down and lies on the bottom board, and its fixed end's own bracket, which comes with the chain, is screwed to the board. Was printed — see [ROADMAP.md](ROADMAP.md) |
| #4 × 3/8" screw, cable chain end bracket to bottom board | 2 | $0.08 | $0.16 | Maker | the same screw as the printed parts' #4s, into 1/8" pilot holes; the bracket's exact position is still to measure |

**There is no bought nozzle.** The tube dribbles straight out, held by the
gantry face, which PRINTED_PARTS.md calls the nozzle holder. So the delivery end costs nothing beyond the tube, and
it is a printed part rather than a purchased one.

The reservoir is whatever you have to hand. With a top-loaded tank, feed the
tube through a hole in the lid rather than over the rim — the rim crossing is
a high spot in a suction line.

A stopped peristaltic pump already occludes the tube, so there is no check
valve to add.

The nozzle must sit above the reservoir water line. Vertical order is nozzle,
then pump, then reservoir — see [deploy/README.md](deploy/README.md) for why,
and what goes wrong if it is inverted.

## Lighting

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| Addressable LED strip, WS2811 12 V, 1 m at 60 LEDs/m | 1 | $10.00 | $10.00 | Amazon, or in the Light Pack | 3 LEDs per pixel — see note |
| Hook-up wire, 3-conductor, 20 AWG | about 24 in | TBD | TBD | Maker | power and data out to the strip |
| Lever nuts | 3 | $0.20 | $0.60 | Maker | LED harness, inside the electronics box: where the strip's cable meets the box wiring |

Buy it at **60 LEDs per meter**, and use 1 m of it: the length of the table.
The app works out the pixel count from the strip type on that basis, so a
denser or sparser strip splits into zones of the wrong length unless
`LED_COUNT` is set in `.env`. WS2811 is the default and drives three LEDs per
pixel, so it is 20 pixels. WS2815 and GS8208 are also supported and are one
pixel per LED, so 60. All three are 12 V; no 5 V chip is
offered, since sixty 5 V pixels would pull about 3.6 A on top of the Pi.

Strip power comes off the same 12 V supply, and its data line comes from the
SKR Pico's RGB header, which the board already buffers to 5 V, so no level
shifter is needed.

## Power and electronics

| Item | Qty | Unit | Line total | Source | Notes |
|---|---|---|---|---|---|
| 12 V power supply, 5 A min (7 A recommended) | 1 | $12.00 | $12.00 | Amazon | the only supply in the build |
| DC barrel jack, panel-mount, screw-in | 1 | $0.30 | $0.30 | Maker | screws into the 12 mm hole in the electronics box's side wall; size must match the supply's plug |
| Fuse in an inline holder, 5 A fast-blow | 1 | $0.50 | $0.50 | Maker | charger output into the busbar |
| Fuse in an inline holder, 1 A fast-blow | 1 | $0.50 | $0.50 | Maker | SKR HB to pump positive |
| Fuse in an inline holder, 2 A fast-blow | 1 | $0.50 | $0.50 | Maker | busbar to strip +12 V |
| 1N5822 flyback diode, 3 A Schottky | 1 | $2.00 | $2.00 | Maker | **required**, see [POWER_SYSTEM.md](POWER_SYSTEM.md) |
| Wire, 14 AWG | 12 in | $1.00 | $1.00 | Maker | charger to busbar, busbar to SKR |
| Wire, 22 AWG | 2 | $0.25 | $0.50 | Maker | LED data and ground reference |
| Superglue | a few drops | — | — | BYO | a builder's tool: holds the three Wagos down in the main electronics rear, and the pump's two in the right gantry holder |

**The busbar is the Wago connectors**, not a separate part — a 3-slot 221 for
+12V and a 5-slot for ground, at the main electronics rear, are the
distribution point that every "busbar" in [POWER_SYSTEM.md](POWER_SYSTEM.md)
refers to. A second 3-slot beside them joins the LED strip's grounds. All
three are counted in [PRINTED_PARTS.md](PRINTED_PARTS.md), so there
is no line for them here.

**The harnesses use a different lever nut**, not Wagos, at $0.20 each: two in
the pump harness (Motion) and three in the LED harness (Lighting). The pump's
own short leads are soldered to its terminals and sealed in small heat
shrink; those leads and the diode meet in the pump pair, so the diode is never
soldered and stays easy to inspect; see [deploy/README.md](deploy/README.md).

**See [POWER_SYSTEM.md](POWER_SYSTEM.md) for full electrical specifications.**

## Software stack

- Klipper on Raspberry Pi
- Python FastAPI service
- Local dashboard
- Sensor and watering service logic

## UI

- Local web app served from the Pi, reached at `http://herman.local` on the
  same network. No cloud account, by design — see
  [PRIVACY_SECURITY_SPEC.md](PRIVACY_SECURITY_SPEC.md). There is no phone app
  yet; the one sketched in [ROADMAP.md](ROADMAP.md) is LAN-only too, and
  exists mainly to handle first-run WiFi setup
- A per-species plant profile library is a roadmap item, not a current part;
  plant definitions live in `greenthumb/plants.py` and only the user-editable
  fields persist
