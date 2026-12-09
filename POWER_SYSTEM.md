# Herman Power System

## Overview
Herman uses a 12V primary bus. The SKR Pico's own regulator makes the Pi's 5V. All components draw from a central busbar with fused circuits.

## Power Supply Specifications

### Main Charger
- **Input:** AC wall power
- **Output:** 12V DC @ minimum 5A (60W)
- **Recommended:** 12V @ 7A (84W) for headroom
- **Type:** Standard barrel jack or XT60 connector

**Why 5A minimum?**
- Pump (12V peristaltic, 100 mL/min): 0.2-0.3A
- LED strip (60 LEDs, 12V WS2811): ~1.2A @ full white
- SKR + Pi + sensors: ~0.5-1A
- Total peak: **25-29W**, the spread being how hard the LED strip is driven.
  So 5A (60W) is generous headroom rather than a floor. Itemised in the
  Power Budget below — the two ends of that range are the same system with
  the strip at 14W and at 18W, not two different estimates.

## Busbar Setup

```
12V Charger
    │
  [5A Inline Fuse Holder]
    │
  Busbar (+12V / GND)
    ├─→ [2A Inline Fuse Holder] ─→ LED strip +12V
    └─→ BTT SKR Pico (main power input)
             │
             ├─→ 5-wire cable (5V, GND, UART) ─→ Raspberry Pi
             └─→ HB connector ─→ [1A Inline Fuse Holder] ─→ 12V Peristaltic Pump
```

**The busbar is 12V only. There is no 5V busbar.** The Pico's 5V regulator
feeds the Pi over its cable and nothing else.

**The pump hangs off the SKR, not off the busbar**, so Klipper can switch it.
HB's mosfet switches the pump's *return* path to ground; the connector's
12/24V pin is the board's own input rail and is live whenever the board is.
See [deploy/README.md](deploy/README.md) for the connector-level wiring.

## Fuse Specifications

### Main Circuit Protection
- **Location:** Charger output → Busbar input
- **Type:** Fast-blow glass fuse (automotive style)
- **Rating:** 5A
- **Purpose:** Protects entire system from shorts in busbar or downstream

### Pump Circuit Protection
- **Location:** SKR HB `12/24V` terminal → the `+` junction block, upstream of where
  the diode and the pump lead branch off
- **Type:** Fast-blow glass fuse
- **Rating:** 1A
- **Purpose:** Protects the pump circuit, and is the only thing standing between
  a reversed flyback diode and the HB mosfet

**Why it sits on the pump's positive lead.** The pump's current path is
SKR VIN → HB 12/24V → pump (+) → motor → pump (−) → IO21 → mosfet → ground.
Only a fuse somewhere in that loop protects anything. A fuse on a *second* wire
run from the busbar to the HB 12/24V pin protects nothing, because that pin is
already the same node as the busbar — it is the board's own input rail brought
out to the connector.

**Why upstream of the junction, not on the pump branch.** The `+` block joins
three conductors: the feed, the diode cathode, and the pump lead. Fused upstream,
the fuse is in series with every path through that node. Fused on the pump branch
instead, a reversed diode shorts `12V → diode → IO21 → mosfet → GND` without ever
crossing it, leaving only the 5A main fuse — which the mosfet does not survive
waiting for. See [deploy/README.md](deploy/README.md).

**Why 1A and not 2A.** The pump draws 0.2-0.3A running. A 2A fuse would let a
fault pull nearly 2A indefinitely without ever blowing, which is barely
protection at all. 1A sits above the stall current of a motor this small — so a
jammed pump trips it, which is the point — while leaving room for start-up
inrush. Size a pump fuse against the pump, not against the supply.

### LED Circuit Protection
- **Location:** Busbar → LED strip +12V wire
- **Type:** Fast-blow glass fuse
- **Rating:** 2A
- **Purpose:** A shorted solder joint at the strip's input end, or a pinched
  strip, pulls until *something* blows. Without this that something is the 5A
  main fuse, which takes the Pi and the motion board down with it.

**Why 2A.** Sixty 12V pixels draw roughly 1.2-1.5A at full white depending on
the chip, and 2A is the usual 125-165% of maximum load. If it ever nuisance-blows
on a full-white scene, move to 3A rather than assuming a fault.

**A 5V strip does not belong on this branch at all**, and the software no
longer offers one: only 12V chips are selectable. Sixty WS2812B pixels pull
about 3.6A at 5V, which the Pico's 5V regulator cannot absorb on top of the
Pi. A 5V strip needs its own 5V supply and its own fuse sized to it.

## Power Budget

| Component | Voltage | Current | Power |
|-----------|---------|---------|-------|
| SKR Pico | 12V | 0.3A | 3.6W |
| Raspberry Pi | 5V | 0.6A | 3W |
| Pi Camera *(optional add-on)* | 5V | 0.1A | 0.5W |
| Soil Moisture Sensors (4x) | 3.3V | 0.05A | 0.15W |
| Addressable LEDs (60 LEDs, 12V) | 12V | ~1.2-1.5A (peak full white) | ~14-18W |
| Peristaltic Pump (12V, 100 mL/min) | 12V | 0.2-0.3A | ~3.6W |
| **Total Peak** | — | **~2.4A @ 12V** | **~29W** |
| **Typical Operation** | — | **~1A @ 12V** | **~12W** |

The Pi row is budgeted for a Pi 4, the development board. The Pi 3 A+ that
is the production target draws less, so a supply sized from this table has
margin on the shipping hardware rather than the other way round. The camera
row is the optional add-on and is absent from a base unit — see BOM.md.

**Notes:**
- LEDs typically don't run at full brightness; realistic average is 20-30% brightness
- Pump runs in short bursts; not continuous
- Peak draw occurs if everything runs simultaneously (rare)

**Why the LED figure is lower than 5V strips:**

Running the same light output at 12V instead of 5V draws roughly a third of the
current — about 1.2-1.5A for 60 LEDs against the ~3.6A the same count pulls on a
5V WS2812B strip. That is what keeps the strip inside a 2A fuse and off its own
supply.

**How many pixels you actually address depends on the chip.** WS2815 and GS8208
give one addressable pixel per LED, so 60 LEDs is 60 pixels. WS2811 wires the
LEDs in threes — one controller IC per group — so 60 LEDs is only 20 pixels, and
the three LEDs in a group always show the same color. Check the cut marks:
cuttable between every LED means one pixel per LED; cuttable every third LED
means WS2811. Picking the strip type on the Calibration tab sets the pixel
count, since the strip is always 1 m at 60 LEDs a meter. Only a strip of
another density needs `LED_COUNT` in `.env`, and then in pixels, not LEDs.

## 5V for the Pi

There is no separate converter. The SKR Pico's own regulator powers the Pi
through the 5-wire cable that also carries the motion link.

- **Regulator:** a 5A buck converter on the Pico, fed from its 12V input
- **Output fuse:** 3.5A, on the board
- **Set point:** about 4.99V, so the Pi sees roughly 4.9–5.0V
- **The test:** `vcgencmd get_throttled` must read `0x0`, idle and under load

**Never power the Pi from its own USB port at the same time.** The two
supplies would be wired straight against each other. The figures and the
first power-up checks are in [deploy/SKR_PICO.md](deploy/SKR_PICO.md).

## Wiring & Connectors

### Main Busbar

**The busbar is not a separate component.** It is two Wago 221
lever connectors at the main electronics rear: a 3-slot for +12V and a
5-slot for ground. Every "busbar" in this document means those two. A third
Wago, another 3-slot, sits beside them and joins the LED strip's grounds;
see *LED Strip Wiring*.

Lever connectors rather than a solder busbar or a screw block, for the same
reason the flyback diode sits in lever nuts rather than being soldered across
the pump terminals: the joints have to open for service without a soldering
iron.

- Gauge per run is in *Wire gauge* below
- A 221-412/413/415 accepts 24–12 AWG, so **10 AWG will not fit one**. A run
  long enough to want it would need the larger 221-6xx family
- Priced in [PRINTED_PARTS.md](PRINTED_PARTS.md), which is where the Wagos
  are counted

### Wire gauge

**Three wires cover the power runs: 14 AWG, 18 AWG for the pump, and a
3-conductor 20 AWG cable out to the LED strip.**

| Run | Current | Fuse | Gauge |
|---|---|---|---|
| Charger → Wago busbar | 2.4 A peak | 5 A | **14 AWG** |
| Wago → SKR, which also feeds the Pi | 0.9 A | none | **14 AWG** |
| Wago → LED strip, ~750 mm | 1.5 A peak | 2 A | **20 AWG**, 3-conductor |
| SKR HB pin → pump, ~500 mm | 0.3 A | 1 A | **18 AWG** |
| LED data and ground, from the SKR's RGB header | signal | — | 22 AWG |

There are three fuses in all: the 5 A main, the 2 A LED fuse and the 1 A pump
fuse. A run marked "none" has no fuse of its own, but the 5 A main still sits
upstream of it.

**Gauge here is set by the fuse, not by the length.** Nothing in this machine
is long enough or hungry enough for voltage drop to matter: the worst case is
the LED strip, and even 22 AWG over its 750 mm run loses 119 mV — 1% of 12 V,
invisible on a light. At 20 AWG it is 75 mV. The pump is further down still at
6 mV.

What does matter is that a wire has to survive its own fuse. A fuse carries
its rating indefinitely — that is what the rating means — so the wire behind
it has to be comfortable at that current forever, not just at the load's
normal draw.

Get that backwards and **the wire becomes the fuse**. Put 24 AWG, good for
about 0.58 A bundled, on the pump's 1 A circuit: a fault could sit at 0.9 A
indefinitely, under the fuse rating the whole time, and the wire cooks inside
the harness with nothing to stop it.

Bundled inside an enclosure a conductor carries far less than the same wire in
free air, and those are the figures to use here: 20 AWG is good for 1.5 A,
18 AWG for 2.3 A, 14 AWG for 5.9 A. So anything sitting behind the 5 A main
fuse wants 14 AWG.

**The LED strip is the one exception, for now.** Its run is 20 AWG on the
2 A fuse, which is over the 1.5 A bundled figure. The strip's own peak is
1.2–1.5 A, so a 1.5 A fuse would risk blowing on a full-white scene, and the
2 A fuse stays. The 1.5 A figure is the conservative one for wire bundled
inside an enclosure; 20 AWG carries well over 2 A in free air. Either move
the strip's power to 18 AWG, or keep its cable out of the bundled harness.

**Mixing gauges along one run is fine** — a fuse holder's heavy pigtail
spliced into lighter wire, say — as long as every segment clears the fuse on
its own. The practical form of the rule is that **the thinnest segment sets
the largest fuse allowed**, so check the skinny end rather than the heavy one.
Starting a circuit in 14 AWG does nothing for a thin stretch further along.

Watch the splice itself while you are at it. A loose lever joint or a cold
crimp is a resistance heater in series with the load, and no fuse will ever
notice it.

**That includes the SKR feed**, which looks like a light load and is not
separately fused — a fault on it draws until the 5 A main blows, so it is
sized for 5 A rather than for the 0.9 A it actually carries. It is a short
run, so this costs nothing but stiffness.


### Fuse Holders
- Inline fuse holders with **16 AWG or larger wire leads**. Their own pigtails
  are short and in free air, so 16 AWG is fine even on the 5 A main — the
  gauge table above applies to the runs, not to a 100 mm lead
- Crimp, solder, or use lever connectors (Wago 221 or similar). What to avoid is
  the push-fit "stab-in" type, where the conductor is held only by a spring barb
  and cannot be inspected or re-seated — a lever connector is a different thing
  and is fine on these currents
- Keep fuses accessible for quick replacement

### Pump Wiring
- 18 AWG, straight into the HB screw terminal — see *Wire gauge* above
- Both pump leads land on the SKR's HB connector, not on the busbar — that is
  what lets Klipper switch it
- Short leads are soldered to the pump's two terminals and sealed in small
  heat shrink. Those leads and the flyback diode meet at a pair of 3-way lever
  connectors beside the pump, so the diode itself is never soldered. It is the
  part most worth being able to inspect, and that junction keeps it openable — see [deploy/README.md](deploy/README.md)

### LED Strip Wiring
- A 3-conductor 20 AWG cable, about 2 ft, carrying +12 V, data and ground out
  to the strip. It sits on the 2 A fuse as the exception in *Wire gauge*
  above; the drop is 75 mV over a 750 mm run
- Power the strip from the busbar through its own 2A fuse; **never from the
  Pi or the SKR's 5V**
- Data and ground come from the SKR Pico's RGB header (IO24 and GND), which
  buffers the data to 5V; leave its 5V pin empty
- Tie the strip's ground to the busbar ground and to the RGB header's GND, in
  the 3-slot Wago at the main electronics rear — the data line needs a shared
  reference or the strip sees noise instead of a signal
- The strip's 3-conductor cable meets the box wiring in three lever nuts
  inside the electronics box, one each for +12V, data and ground

## Safety Considerations

1. **Always fuse the main charger output** — protects against internal shorts
2. **Use fast-blow fuses** — electronics need quick response; slow-blow is for motors
3. **Flyback diode across the pump terminals** — Required, not optional. HB's
   mosfet expects a resistive heater; an inductive motor kicks the switched
   terminal above +12V at turn-off and can destroy it. Striped end to pump
   positive. Wiring and part number in [deploy/README.md](deploy/README.md)
4. **Bulk capacitor on the 12V rail — only if you need it.** A 0.2-0.3A pump on
   a 5A supply does not sag the rail meaningfully, and the SKR already carries
   bulk capacitance on VIN, so do not fit one by default. Add a 1000µF
   electrolytic near the SKR's power input only if the Pi reboots or Klipper
   drops the MCU connection *at the moment the pump starts*. Put it on the
   *rail*, not across the pump terminals: a capacitor in parallel with a
   low-side-switched motor is discharged through the mosfet at every turn-on
5. **Label all circuits** — Use tape/labels on busbar pads and fuse holders
6. **No bare connections** — Use heat shrink, electrical tape, or shrouded connectors
7. **Check voltage under load** — Monitor Pi voltage; it should not drop below 4.75V

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| Pi won't boot / reboots randomly | Low 5V voltage | Run `vcgencmd get_throttled`; anything but `0x0` means the Pico's 5V is sagging. See [deploy/SKR_PICO.md](deploy/SKR_PICO.md) |
| Pump doesn't run | Blown 1A fuse | Check for shorts in pump wiring, and that the flyback diode is not reversed |
| Strip dead but everything else fine | Blown 2A LED fuse | Inspect the strip's input end for a solder bridge |
| LEDs flicker or dim | Voltage sag under LED draw | Upgrade charger or add capacitor |
| LEDs do nothing at all | Grounds not tied together, or Klipper not running | Tie the strip ground to the busbar and the RGB header's GND; check `sudo systemctl status klipper` |
| LEDs flicker or show junk on the first pixels | Noise on the data line | Check the RGB header's ground reaches the strip, and run the data wire alongside it, twisted if you can |
| Lights freeze for a while, then catch up | The gantry was moving | Expected: LED frames wait for each move to finish |
| Red and green are swapped | Strip uses a different channel order | Press Red/Green/Blue under LED strip on the Calibration tab to see which is which, then change the color order there |
| Charger warm/hot | Overload or internal short | Reduce load; check for shorts; consider larger PSU |
| Fuses blow immediately | Direct short somewhere | Inspect all wiring for damage before replacing |

## Future Expansion

If adding more components (second pump, more LEDs, etc.):
1. Recalculate total current draw
2. Upgrade charger amperage if needed
3. Potentially upgrade fuse ratings proportionally
4. Consider a separate 12V supply for power-hungry subsystems

