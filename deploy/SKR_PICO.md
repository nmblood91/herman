# SKR Pico

The BTT SKR Pico V1.0 is Herman's motion board. It powers the Pi from its own
5 V regulator and talks to it over the Pi's GPIO UART, so one 5-wire cable
carries both the Pi's power and the motion link.

**Status: supported in software, not yet proven on the planter.** The firmware
builds and is checked by `tests/test_firmware_pin.py`, the printer.cfg it gets
is checked against Klipper's stock Pico config by `tests/test_printer_cfg.py`,
and the installer sets up the UART. None of it has run on hardware yet. The
checks in *First power-up* below are what prove it.

## Why it might end the reset hunt

The resets seen on a Pi 3 with a USB motion board
([pi/PI3A_RESET_HANDOFF.md](pi/PI3A_RESET_HANDOFF.md)) are tied to two things
the Pico takes away:

- **The USB link.** Klipper resets a USB board when it connects and the board
  re-enumerates. Over UART nothing re-enumerates, and `restart_method: command`
  restarts the firmware without touching the bus.
- **Two supplies with grounds joined through a USB cable.** On the Pico there is
  one supply. The Pi's 5 V and ground both come from the board that the motors
  and pump are on, over the same cable, so no ground loop runs through a signal
  cable.

What it does not fix is a weak 5 V. That now rests on the Pico's regulator,
which is covered next.

## Power: what the board actually delivers

From BTT's schematic (`Hardware/BTT SKR Pico V1.0-SCH.pdf` in
[bigtreetech/SKR-Pico](https://github.com/bigtreetech/SKR-Pico)):

- **Regulator:** a TI TPS5450 buck converter. It's a 5 A part, running from the
  board's 12 V input.
- **Output fuse:** 3.5 A (F4), between the regulator and the 5 V rail.
- **Set point:** about **4.99 V**. The feedback divider is 10 kΩ over 3.24 kΩ on
  a 1.221 V reference, which is 1.221 × (1 + 10/3.24) = 4.99 V. With the
  reference's ±1.5% that's 4.92–5.07 V at the regulator, before the fuse and
  the cable to the Pi.

So the Pi sees roughly 4.9–5.0 V. **That is below the 5.1 V a Pi's own supply
puts out**, and a 4.90 V micro-USB converter tried earlier logged
under-voltage. The Pico's path is better than that converter's in ways the
number doesn't show:

- a real regulator with tight load regulation, where the cheap module sagged
  as load rose
- 330 µF of bulk capacitance on the output
- no micro-USB connector and no Pi input polyfuse in the path
- two 5 V wires in the cable

None of that is proof. **`vcgencmd get_throttled` is the test**, as it was for
the converter.

A Pi 3 draws well under 1 A here. A Pi 4 with a USB camera can approach 2 A,
which is within the regulator and the fuse but leaves the least margin of any
configuration. Test that one separately if the camera tier is going to run on
a Pico.

**Never power the Pi from its own USB port at the same time.** The Pico's 5 V
reaches the Pi's 5 V rail directly through header pins 2 and 4. A second supply
on the Pi's USB input would be wired straight against it.

## Wiring

### Pi link: one 5-wire cable

The Pico's 5-pin header (labeled `IO0 IO1 GND 5V 5V`, on the left edge next
to FAN1) is laid out for the Pi. A straight 5-wire cable, with no wires
crossed, runs from it to the first five pins of the Pi header's outer row:

| Pico | Pi header | Pi function |
|---|---|---|
| 5V | pin 2 | 5 V in |
| 5V | pin 4 | 5 V in |
| GND | pin 6 | ground |
| IO1 (RP2040 UART0 RX) | pin 8 | GPIO14, TXD |
| IO0 (RP2040 UART0 TX) | pin 10 | GPIO15, RXD |

The header's order is the Pi's order reversed, so a straight cable lands each
board's TX on the other's RX by itself. **Don't swap IO0 and IO1** to cross
them: they already are, and swapping them puts TX on TX. Five
female-to-female jumpers work as well, wired as in the table.

**The soil-sensor hub's ground goes on pin 9**, not pin 6, which this cable
takes (see *Wiring the Soil Sensors* in [README.md](README.md)). The hub's 3.3 V (pin 1), SDA and SCL (pins 3 and 5)
are not affected. The LED strip no longer uses the Pi's header at all: it is on
the Pico's RGB header, below.

### Gantry, pump and LED strip

The installer writes these pins into `printer.cfg`, from
[klipper/skr-pico/pins.map](klipper/skr-pico/pins.map):

| What | Connector | Pico pin |
|---|---|---|
| Gantry motor | X | gpio11 step, gpio10 dir, gpio12 enable |
| Home switch | X-STOP (`IO4 GND 5V`) | gpio4: signal and GND only, leave 5V empty |
| Pump | HB screw terminal (`IO21 12/24V`) | gpio21 |
| LED strip data | RGB (`GND IO24 5V`): the left of the two 3-pin connectors set in from the bottom edge, E0-STOP being the right one. Not the edge row: the pinout prints its label under Y-STOP | gpio24: data and GND only, leave 5V empty. Buffered to 5V on the board. The strip's 12V comes from the busbar, fused at 2A |
| 12 V in | POWER | — |

![SKR Pico pinout](images/skr-pico-pinout.png)

#### Wiring the home switch

**Do not plug a 3-pin limit switch into X-STOP one-to-one.** GND is the
*middle* pin, so the switch's two outer wires land on IO4 and 5V. On this
build's module (S = common, G = NO, V = NC) that ties 5V to IO4 at rest, and
pressing the lever shorts 5V to GND, which browns out the board, the Qwiic hub
and the Pi. Common goes to the middle GND pin, NC goes to IO4, and nothing
touches 5V.

> **Wired wrong, the switch can destroy the Pico.** Plugged in one-to-one, the
> switch connects the board's 5V straight to IO4 while the lever is released.
> The RP2040's pins run at 3.3V and are not rated for 5V, so the pin, or the
> whole chip, can fail. Each press of the lever then shorts the 5V rail to
> ground, which overloads the board's 5V regulator and the Pi it feeds. The
> board may look fine after the first time and fail later. Do the continuity
> check below before the plug ever touches X-STOP with power on.

Starting from a straight 3-wire cable, all the changes are at the switch end:

1. **Leave the Pico-end plug as it is.** It plugs into X-STOP one-to-one.
2. **Leave the wire in the switch's V slot alone.** It runs to IO4, and V is NC.
3. **Pull the other two wires out of the switch-end housing.** Lift each
   retention tab with a pin and slide the contact out. One is the middle wire
   (G), which runs to the Pico's GND; the other is the outer wire from S, which
   runs to the Pico's 5V.
4. **Put the middle wire (GND) into the switch's S slot.** Common is now on
   GND, and G stays empty.
5. **Deal with the leftover wire.** It is still live 5V at the Pico end, so its
   cut end must never be left bare. Either peel it away from the cable all the
   way back to the Pico plug and cut it off flush there, or trim it and fold the
   end into the heat shrink on the main harness that carries the pump power and
   the motor cable.

Check with a multimeter on continuity at the Pico end before plugging in: the
IO4 and GND slots are closed with the lever released and open with it pressed,
and the 5V slot connects to nothing. Then `QUERY_ENDSTOPS` should read `open`
released and `TRIGGERED` pressed.

The pump takes a 1 A fuse on its positive lead, upstream of the flyback diode
(see [README.md](README.md)): HB's `12/24V` terminal is the board's input
rail, and `IO21` is the low-side MOSFET.

**Leave the X-DIAG jumper off.** The Pico's sensorless-homing jumpers connect a
driver's DIAG output to that axis's endstop pin, and BTT notes that an external
endstop can't be used with one fitted. Herman homes on a real switch.

**Leave the USB Power jumper off in normal running.** It feeds the board from
its USB-C port, and with 12 V connected, BTT says to remove it. It goes on only
for flashing, with 12 V unplugged (see *Flashing*).

## Flashing

`deploy/klipper/skr-pico/firmware.uf2` is built for the RP2040 with no
bootloader, talking over UART0 on GPIO0/GPIO1 at 250000 baud. These match
BTT's Klipper instructions, built from the commit in `KLIPPER_COMMIT`.

![SKR Pico Boot, Reset and USB Power jumpers](images/skr-pico-boot-jumpers.png)

*Boot is the 2-pin header below the BIGTREETECH logo, left of the big
capacitor; USB Power is the 2-pin header beside the USB-C port; Reset is the
button by the SWD header. Image: BigTreeTech.*

The board is flashed on USB power alone, never with 12 V connected.

1. With the board unpowered, **12 V unplugged and the Pi cable disconnected**,
   fit jumpers on the **Boot** and **USB Power** pins. With USB Power fitted,
   the board's 5 V rail comes from the USB port, so 12 V must not be connected,
   and the Pi cable would try to power the Pi from your computer's USB port.
2. Connect the Pico's USB-C to a computer.
3. Press **Reset**. A USB drive named `RPI-RP2` appears.
4. Copy `firmware.uf2` onto it. The board reboots by itself and the drive goes
   away.
5. Unplug the USB cable, then remove both the Boot and USB Power jumpers. The
   new firmware runs the next time the board powers up from 12 V.

The USB-C port stays the recovery path whatever firmware is on the board. The
Boot jumper starts the RP2040's boot ROM, which flashing never touches, so a bad
build can't lock the board out, and no SD card is involved.

## Installing

On a fresh Pi:

```bash
sudo bash /opt/greenthumb/deploy/pi/install-green-thumb.sh
sudo reboot
```

The installer always sets up for the Pico unless told otherwise, including on a
Pi that was installed for a USB board: a plain run moves it to the Pico. The
USB board needs `--board skr-mini-e3`
on every run. For the Pico it:

- writes `enable_uart=1` and `dtoverlay=disable-bt` to `config.txt`
- removes the serial console from `cmdline.txt`
- disables `hciuart`
- adds `pi` to `dialout`
- points Klipper at `/dev/ttyAMA0`

Klipper can't reach the board until the reboot, so the installer skips its
connection check and asks for the reboot instead.

**Bluetooth is turned off.** On a Pi 3 or 4, the good UART (the PL011) is wired
to Bluetooth, and the header gets the mini-UART, whose baud rate follows the
core clock. The installer leaves the core clock unpinned on purpose, after
the A+ reset with it pinned. `disable-bt` gives the PL011 to the header
instead, so Klipper's link doesn't depend on the clock at all. Nothing uses
Bluetooth today. BLE provisioning ([ROADMAP.md](../ROADMAP.md)) would need it
back, which means `miniuart-bt` and, for that, a pinned core clock. That's a
decision for when provisioning is built, and it affects Bluetooth, not the
motion link.

**Moving between boards clears the motor direction test.** A saved direction
override names a pin on the old board, which Klipper on the new one can't
parse, and the motor is plugged into a different connector anyway. So the
installer removes the override and clears the test's pass. Nothing homes until
the test on the Calibration tab has been run again.

## First power-up

1. **Before connecting the Pi,** power the Pico from 12 V and measure across
   its `5V` and `GND` header pins with a multimeter, if you have one. Expect
   about 4.9–5.1 V.
2. Connect the Pi and boot it. After a few minutes idle, `vcgencmd
   get_throttled` should be `0x0`.
3. Load the Pi with the four-`yes` loop for a minute (see
   [pi/PI3A_RESET_HANDOFF.md](pi/PI3A_RESET_HANDOFF.md)), then check
   `get_throttled` again.
4. Run the installer and reboot.
5. Check `sudo systemctl status klipper`. The app's status bar should show the
   motion board connected.
6. Run the motor direction test on the Calibration tab, then home.
7. Run the pump from the Controls tab and confirm it stops.
8. Run `get_throttled` once more after homing and watering. A non-zero result
   means the Pico's 5 V is sagging under real load, and that has to be dealt
   with before the planter runs unattended.

**Still to do:** the Pico's footprint is 85 × 56 mm, Pi-sized, and the
electronics holder needs a mount for it.
