# Herman Printed Parts

Every printed part in the build, what holds it together, and what it weighs.

Weight is here because it is the one number that turns into money at volume:
filament cost per unit is weight times spool price, and it is also what decides
whether a part is worth redesigning. Inserts and screws are here because they
are the parts that get ordered in the wrong size, and because a part that has
already been printed cannot be re-tapped for a different insert.

**One planter is 1,021 g of printed parts**, everything but the camera mount.
At $12 per kg, PETG or PLA, that is $12.25 of filament per unit. Two parts are 46% of it: the main electronics
rear at 270 g and the right gantry holder rear at 205 g.

The water tube's cable chain is bought, not printed: an S10 chain, 1 m for
$10, in [BOM.md](BOM.md) under the watering system. The printed one couldn't
be made to run right. The chain comes with its own end brackets, so there is
no printed anchor either: the fixed end's bracket screws to the bottom board,
and the moving end into the V-slot adapter's two extra M4 inserts with M4×8. Going back to it is on the [ROADMAP.md](ROADMAP.md).

## Conventions

- **Weight** — the printed part on a scale, supports and brim removed, in
  grams. **Plastic only**: no inserts, no screws, and none of the hardware the
  part carries. The right-hand gantry parts are heavier than the left because
  of the plastic needed to mount a motor, an endstop and the pump, not because
  any of those are on the scale.
- **`0` versus `—`** — `0` means the part genuinely takes none of that
  fastener. `—` means the part does not exist yet, so the answer is unknown
  rather than zero. Only the camera mount uses `—`.
- **Heat-set inserts** — count × thread, then the length. `long` and `short`
  are the working shorthand; the real dimensions are not written down here
  because the inserts ship as a kit from the store rather than being sourced
  by the builder. See *Open items*.
- **Screws** — count × thread × length: `4 × M4×12`. Head type is the column
  it sits in.
- **Wago** — lever connectors, by slot count. These are the method for
  component terminals throughout this build, not an alternative to soldering;
  see [deploy/README.md](deploy/README.md).
- **Qty** — how many of that part are in one planter. Weight and fasteners
  are for one of them, so a Qty 2 row counts twice in the totals.

## Parts

| Part | Qty | Weight | Heat-set inserts | Socket cap | #4 | M5 shoulder bolt | Flat head | Wago |
|---|---|---|---|---|---|---|---|---|
| Left gantry holder, rear | 1 | 71 g | 5 × M4 (long) | 5 × M4×12, 1 × M5×16 | 0 | 0 | 0 | 0 |
| Left gantry holder, front | 1 | 45 g | 2 × M4 (long) | 0 | 0 | 2 | 0 | 0 |
| Right gantry holder, rear | 1 | 205 g | 5 × M4 (long) | 5 × M4×12, 1 × M5×16 | 0 | 0 | 0 | 2 × 3-slot (the pump's + and − blocks) |
| Right gantry holder, front | 1 | 85 g | 1 × M4 (long), 2 × M3 (long) | 2 × M3×10 (pump, into inserts), 4 × M3×10 (motor, into motor) | 2 | 1 | 0 | 0 |
| Left gantry cover | 1 | 10 g | 0 | 2 × M5×16 (into T-nuts on top of and under the rail) | 0 | 0 | 0 | 0 |
| Right gantry cover | 1 | 35 g | 0 | 2 × M5×16 (into T-nuts on top of and under the rail) | 0 | 0 | 0 | 0 |
| Gantry V-slot adapter | 1 | 30 g | 4 × M5 (short), 3 × M4 (long), 4 × M3 (long) | 1 × M4×12, 2 × M4×8 (cable chain) | 0 | 0 | 4 × M5×10 | 0 |
| Gantry face (nozzle holder) | 1 | 15 g | 0 | 4 × M3×6 | 0 | 0 | 0 | 0 |
| Main electronics, rear | 1 | 270 g | 4 × M4 (long) | 4 × M4×8 (holding the front on, in counterbores) | 12 | 0 | 0 | 1 × 5-slot, 2 × 3-slot |
| Main electronics, front | 1 | 65 g | 0 | 0 | 0 | 0 | 0 | 0 |
| STEMMA QT sub hub, rear | 2 | 80 g | 4 × M4 (long) | 4 × M4×12 | 0 | 0 | 0 | 0 |
| STEMMA QT sub hub, fronts (front and back cover) | 2 | 15 g the pair | 0 | 0 | 4 | 0 | 0 | 0 |
| Camera module mount | 1 | — | — | — | — | — | — | — |
| Insert test block (practice) | 1 | not weighed | 3 × M3 (long), 3 × M4 (long), 3 × M5 (short) | 0 | 0 | 0 | 0 | 0 |
| T-nut pick (tool) | 1 | about 1.5 g (1.2 cm³ in the STL, 20 × 20 × 4 mm) | 0 | 0 | 0 | 0 | 0 | 0 |

## Fastener totals

One planter, before spares. Totalled from the table above rather than counted
by hand, so re-total it if the table changes.

| Fastener | Qty | Unit | Line total | Source | Goes into |
|---|---|---|---|---|---|
| M4 heat-set insert (long) | 31 | $0.25 | $7.75 | Maker | gantry holders 13, electronics rear 4, sub hubs 8, V-slot adapter 3 (1, plus 2 for the cable chain), insert test block 3 |
| M3 heat-set insert (long) | 9 | $0.24 | $2.16 | Maker | V-slot adapter 4, right gantry holder front 2, insert test block 3 |
| M5 heat-set insert (short) | 7 | $0.25 | $1.75 | Maker | V-slot adapter 4, insert test block 3 |
| M4×12 socket cap | 19 | $0.07 | $1.33 | Maker | M4 inserts — gantry holders 10, sub hubs 8, and the V-slot adapter's first M4 insert |
| M4×8 socket cap | 6 | $0.07 | $0.42 | Maker | 4 through the electronics front's counterbores into the rear's 4 inserts: the counterbore leaves 2 mm of plastic under the head, so M4×12 would bottom out · 2 at the bought cable chain's end, into the V-slot adapter's other two M4 inserts |
| M5×16 socket cap | 6 | $0.08 | $0.48 | Maker | 2 into the VITTSJÖ frame, one per rear holder · 4 from the gantry covers, 2 each, into T-nuts on top of and under the rail |
| M3×10 socket cap | 6 | $0.05 | $0.30 | Maker | 2 into the right gantry holder front's inserts, holding the pump · 4 into the motor's own tapped holes |
| M3×6 socket cap | 4 | $0.05 | $0.20 | Maker | the gantry face's four corners, into the adapter's four M3 inserts. The face has only 2 mm of plastic under the head and the insert holes are 6.4 mm deep: M3×8 would barely fit and M3×10 bottoms out |
| M5×10 flat head | 4 | $0.40 | $1.60 | Maker | through the V-slot gantry plate into the adapter's 4 M5 inserts — flat, not socket, see below |
| #4 × 3/8" | 22 | $0.08 | $1.76 | Maker | electronics rear 12, sub hubs 8, right gantry front 2 |
| M5 shoulder bolt | 3 | $1.00 | $3.00 | Maker | M4 inserts — left gantry holder front 2, right gantry holder front 1 |
| Wago 5-slot | 1 | $0.50 | $0.50 | Maker | main electronics rear: the busbar's ground |
| Wago 3-slot | 4 | $0.30 | $1.20 | Maker | main electronics rear 2: the busbar's +12 V, and the junction for the LED strip's grounds · right gantry holder rear 2: the pump's + and − blocks, with the flyback diode across them |
| **Total** | **122** | | **$22.45** |  | |

**47 heat-set inserts, 70 fasteners and 5 Wago connectors per planter —
$22.45 of hardware.** Nine of those inserts are for the insert test block,
a practice print for learning to set inserts before the real parts.

The heat-set inserts are $11.66 of that: 52% of the cost from 39% of the
pieces, and the single biggest line at $7.75 for the long M4s alone. That is
what a $0.25 part does sitting next to a $0.05 screw, and it is worth knowing
before a redesign adds two more bosses to something.

The idler wheels the shoulder bolts carry are not counted here — they are a
drive component and sit in [BOM.md](BOM.md) under core structure.

Against the filament: 1,021 g is $12.25 at $12 per kg, so
**$34.70 of raw material per planter** for everything printed and everything
holding it together.

**The thread-by-thread check**, worth re-running after any edit:

- **M4 balances at 28.** 31 inserts, all long, against 28 screws: 19 M4×12, 6 M4×8, and the 3 shoulder bolts,
  which are M4 at the thread. The 3 over are the insert test block's, which
  takes no screws.
- **M5 balances.** The adapter's 4 inserts take the 4 M5×10 flat heads
  (the other 3 of the 7 are the insert test block's). The
  6 M5×16 go elsewhere: 2 into the VITTSJÖ frame and 4 from the gantry covers
  into the rail's 4 T-nuts.
- **M3 balances.** 6 inserts (9, less the insert test block's 3) against 10 screws, and the 4 over are
  deliberate: the motor is tapped, so its four screws go straight into it.
  The pump is not, which is exactly why the right gantry holder front carries
  two M3 inserts. The gantry face's four corner screws take the adapter's
  four.

Every thread is accounted for. A mismatch means a fastener is missing from
the table, or a part has a boss nothing uses — and note that a screw going
into tapped hardware is not a mismatch: the motor here, and the screws into
rail T-nuts (the covers' four M5×16).

**Total both sides from the parts table, not from this one.** A balance check
run on the totals cannot catch an error that undercounts inserts and screws by
the same amount — it reports a clean balance at the wrong number. The M4 line
read 21 against 18 for exactly that reason, both short by the four inserts and
four screws in the second sub hub.

A note on the shoulder bolts, because the naming invites a mistake: an M5
shoulder bolt is 5 mm at the shoulder and **M4 at the thread**, so all three go
into M4 inserts. They are not M5 fasteners and do not belong in that line.

## Open items

Every fastener is placed.

Every part but the camera mount and the insert test block is weighed. The
filament total leaves the test block out until it is.

The pump's two and the motor's four M3 screws are M3×10, the gantry face's four are M3×6, the `#4` are 3/8", and every other
fastener is dimensioned.

Insert dimensions are deliberately left as `long` and `short`. The inserts are
sold as a kit from the store rather than sourced by whoever assembles the unit,
so the shorthand is enough for the build. The real dimensions, and the hole
each insert needs in the CAD, are in [INSERTS.md](INSERTS.md).

## What each part carries

Only the parts with a constraint worth recording.

- **The two gantry holders are not mirror images, and the right side carries
  everything.** `printer.cfg` homes in the positive direction onto
  `position_endstop: 890`, and the comment there notes homing happens at the
  motor end. X0 is the left end of the rail, so the motor and the limit switch
  both live in the right-hand holder — and so does the pump. The left holder
  carries two idler pulleys on shoulder bolts and nothing else.

  The weights corroborate it, but read them carefully: they are printed
  plastic only, so none of that hardware is on the scale. The right
  side is heavier at all three parts — 205 g against 71 g at the rear, 85 g
  against 45 g at the front, 35 g against 10 g on the cover — because of the
  plastic needed to mount it. Roughly 200 g of extra material is the cost of
  putting the motor, the endstop and the pump on one end.

- **The limit switch takes two of four holes.** The right gantry holder front
  has four #4 holes on a 15 × 15 mm square for the limit switch, but the
  switch uses only two of them, so the part takes 2 × `#4`, not 4.

- **The rail fins hold the rail.** The right gantry holder front has two
  5 mm fins, 20.2 mm apart, beside the limit-switch tower. The end of the
  2020 rail sits between them. The right gantry cover goes over the fins, and
  its two M5×16 pass through the cover and the Ø5.2 hole in each fin into
  the two T-nuts in the rail's V-slot, one on top and one underneath. So the
  cover's screws do two jobs: they hold the cover on and they clamp the rail
  to the holder. Slide the T-nuts into the rail before its end goes between
  the fins.

- **The right gantry holder rear is hollowed for the wiring.** The motor
  body sits in a 42.5 mm square pocket under the front plate, and the pump in
  a 45 mm-deep pocket below it. The pump pocket's floor has two 20 × 20 mm
  recesses, carved **+** and **−**, for the pump harness's two 3-slot Wagos,
  superglued in (the flyback diode sits across them). A ramp runs from the pump pocket up
  into the motor pocket, and a harness channel, 4 mm wide up the outer wall
  and 8 mm across the top, carries the limit switch, motor and pump wires out
  under the rail. The channel's bends and floor are rounded so the wires don't
  catch, without making it any wider, since the walls beside it are only
  3–4 mm.

- **The pulley count runs the other way.** Two shoulder bolts on the left
  holder front against one on the right, which is the left side doing the
  idler job while the right drives. The bolts are counted above; the wheels
  that ride on them are in [BOM.md](BOM.md). Worth a line in the assembly
  notes when those get written, because it is obvious while building and
  invisible six months later.

- **The gantry face carries the business end.** One part, held by four M3
  screws at its corners into the V-slot adapter's four M3 inserts, which is
  what those inserts are for. It replaced a separate top and bottom face. It
  is the nozzle holder, so it is the part that decides where water actually
  lands relative to the position the app reports. If it is ever
  revised, the plant positions captured with the *use current position* button
  are measured against the old geometry and need recapturing.

- **Main electronics holder** (rear and front) has to take the BTT SKR Pico
  (85 × 56 mm) and the Pi, in either outline: 85 × 56 mm for the Pi 4 / 3 B /
  3 B+ development boards, and 65 × 56 mm for the Pi 3 A+ that is the
  production target. Port faces differ too. It also sits inside the enclosure while the water path stays outside, so
  nothing on it should be reachable by a leak from above. The 12 `#4` screws
  here are more than half of every `#4` in the build, which fits — that is board
  mounting. Its three Wagos are the busbar, a 3-slot for +12 V and a
  5-slot for ground, plus a second 3-slot where the LED strip's grounds meet. The pump's two
  Wagos are glued into the right gantry holder rear instead. The LED harness
  uses a cheaper lever nut, counted in [BOM.md](BOM.md). The front is a flat 6 mm
  plate over the top of the rear, held by 4 × M4×8 in counterbores into the
  rear's four corner inserts.

- **STEMMA QT sub hubs** (each rear and fronts) — one design, printed twice:
  the left and right hubs are the same part, 80 g for the rear and 15 g for
  its two covers. Each hangs out across the V-slot rail with two soil sensors
  hanging off it, and the nozzle travels underneath. Each runs back to the branch
  hub in the electronics box on a **500 mm** cable. The rear clamps around the
  VITTSJÖ frame's metal rail, and the hub itself screws onto the front. The two
  hubs take identical hardware — 4 × M4 inserts and 4 × M4×12 on each rear,
  holding the fronts on, and the hub's 4 × `#4` into each front. I2C is routed away from the motor, pump and LED
  wiring deliberately; see [SENSOR_WIRING.md](SENSOR_WIRING.md) for why bus
  capacitance and the 50 kHz clock make that routing a requirement rather than
  tidiness.

- **Gantry V-slot adapter — the flat heads are deliberate.** Its four M5
  inserts take the M5×10 **flat** heads rather than socket caps, because a
  socket cap stands proud enough to foul the rail as the carriage travels.
  That is a constraint on any future revision of this part, not a parts-bin
  substitution: swapping them back for socket caps would bind the gantry.
  These four are what hold the adapter to the V-slot gantry plate, through the
  plate's four holes. Use all four: the prototype ran on two, but production
  gets all four. An earlier design also had four M5×16 from the adapter into
  rail T-nuts; those are gone, and the rail's four T-nuts now belong to the
  gantry covers.

## Still to come

- **DC jack wrench.** A printed tool for the DC jack's nut, shipped in the
  print files so a Maker needs no wrench of their own. The nut is about
  13 mm, to be confirmed. Not modelled or weighed yet.
- **Eccentric nut wrench.** A printed tool for turning the eccentric nuts on
  the V-slot gantry plate's wheels, to set the carriage's grip on the rail.
  Shipped in the print files like the DC jack wrench. Size and weight TBD.
- **Camera module mount.** An optional paid add-on, not part of the base build.
  It takes the standard 15-pin CSI ribbon, which the Pi 3 A+ and every
  development board share — the narrow 22-pin connector on the Pi Zero 2 W is
  the reason that board is deferred until after launch.

What it can see follows from where it sits. The 120° lens on the Camera
  Module 3 Wide covers roughly **3.5 times its standoff**, so framing all
  890 mm would take 260 mm of depth — which this frame does not have. A fixed
  mount therefore sees part of the rail, and the mount decides which part:

  - **Centered on the rail**, for the widest symmetric view of the middle.
  - **Or deliberately off-center**, trading the far end for a closer look at
    one or two plants.

  Worth measuring the standoff actually available before committing, since it
  sets the coverage: 3.5 times that number is the span in shot.

  The module is 25 × 24 mm with four M2 holes on a 21 × 12.5 mm pattern, and
  the ribbon wants a gentle radius rather than a fold. See [BOM.md](BOM.md) and
  [ROADMAP.md](ROADMAP.md).

## Print settings

Every part prints with the same settings, and every part fits a 256 × 256 mm bed:

| Setting | Value |
|---|---|
| Material | PLA or PETG |
| Nozzle | 0.4 mm |
| Layer height | 0.2 mm |
| Infill | 15% gyroid |
| Supports | Only where a part needs them |

The electronics box rear looks best with its bottom 5 mm in a second colour
(a filament change after layer 25): the holes in its floor are much easier to
see when wiring.

## Worth capturing later

The obvious next columns once the open items above are closed: material and
color, print time, layer height and whether the part needs supports. Of those,
**material matters most** — several of these parts sit near the water path or
under the LED strip, and that is a PETG-or-PLA decision with a real consequence
rather than a preference.
