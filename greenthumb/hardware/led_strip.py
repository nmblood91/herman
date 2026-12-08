from __future__ import annotations

import logging
import time
from dataclasses import dataclass
from typing import Any

from greenthumb.hardware.klipper_client import MOTION_TIMEOUT

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class ChipSpec:
    color_order: str
    description: str
    # How many LEDs one controller IC drives, all showing the same color.
    leds_per_pixel: int = 1


# The strip is driven by Klipper's [neopixel strip] on the SKR Pico's RGB
# header, which the board buffers to 5V (a 74HCT365). Klipper clocks out
# WS2812-family timing at 800 kHz, which all three accept, so the chip only
# decides how many pixels there are and the usual channel order.
#
# 12V only. A 5V strip is not offered on purpose: sixty 5V pixels pull about
# 3.6A, which the Pico's 5V rail cannot supply on top of the Pi, so listing one
# would invite wiring a strip this power system cannot feed. See
# POWER_SYSTEM.md.
CHIPS = {
    # 12V, one pixel per LED, four pads because it carries a backup data line.
    # Untested on this build since the move to Klipper's timing.
    "WS2815": ChipSpec("GRB", "12V, one pixel per LED, 4 pads"),
    # 12V, one pixel per LED, three pads. Often sold as "12V WS2812B".
    # Untested on this build since the move to Klipper's timing.
    "GS8208": ChipSpec("GRB", "12V, one pixel per LED, 3 pads"),
    # Drives three LEDs per pixel. 12V WS2811 strips run the 800 kHz mode.
    # GRB is what the reference build's strip reads through Klipper, confirmed
    # on the dev unit.
    "WS2811": ChipSpec("GRB", "12V, three LEDs per pixel", leds_per_pixel=3),
}

# The strip is always one meter, the length of the table, at 60 LEDs a meter.
# So the chip alone decides how many pixels there are to address, and the
# strip type picker sets the count rather than leaving a division by three to
# whoever is wiring it up. A strip of another density needs LED_COUNT in .env.
STRIP_LEDS = 60

# WS2811 is what this build ships with. It drives three LEDs per pixel, which
# pixel_count takes care of.
DEFAULT_CHIP = "WS2811"

# Must match [neopixel strip] in deploy/klipper/printer.cfg.example. The
# chain is declared at its longest, with Klipper's own order fixed at RGB, so
# changing the strip type or the color order here never means rewriting
# printer.cfg and restarting Klipper. A shorter strip just has the unused tail
# clocked off its far end, and the reordering is done in show().
KLIPPER_LED = "strip"
CHAIN_COUNT = 60

# Klipper loses the strip's state when it restarts, and a static mode sends
# nothing until something changes, so the whole frame goes again this often.
RESYNC_SECONDS = 30.0
# After a failed send, Klipper is down or not ready. Waiting this long before
# trying again keeps the log from filling with one failure every half second.
RETRY_SECONDS = 5.0


def pixel_count(chip: str) -> int:
    """Addressable pixels on the one-meter, 60-LED strip with this chip."""
    spec = CHIPS.get(chip, CHIPS[DEFAULT_CHIP])
    return STRIP_LEDS // spec.leds_per_pixel


def _level(value: int) -> str:
    """One channel, 0-255, as the 0-1 fraction SET_LED takes."""
    value = max(0, min(int(value), 255))
    if value == 0:
        return "0"
    if value == 255:
        return "1"
    # Four places is finer than Klipper's own 1/255 step, so it rounds back to
    # the same byte.
    return f"{value / 255:.4f}"


class KlipperStrip:
    """Drives the addressable LED strip through Klipper's SET_LED.

    Every frame is one gcode/script call. Klipper runs scripts one at a time,
    and every script that moves the gantry ends in M400, so a frame sent while
    the gantry moves waits until the move is done: frames never interleave
    with motion, and at most one is ever waiting. The caller builds the next
    frame from the state at that point, so a frame held up by a move never
    arrives stale.
    """

    def __init__(
        self,
        klipper: Any = None,
        chip: str = DEFAULT_CHIP,
        color_order: str | None = None,
    ) -> None:
        self.klipper = klipper
        self.chip = chip if chip in CHIPS else DEFAULT_CHIP
        self.color_order = (color_order or CHIPS[self.chip].color_order).upper()
        self.error: str | None = None if klipper is not None else "No connection to Klipper"
        # The frame Klipper holds, as sent: wire-order channels per pixel. None
        # when that is not known, which makes the next frame go out whole.
        self._sent: list[tuple[int, int, int]] | None = None
        self._last_full = 0.0
        self._retry_at = 0.0

    @property
    def available(self) -> bool:
        """Whether frames can be sent, not whether a strip is listening: the
        data line is write-only, so an attached strip is not detectable."""
        return self.klipper is not None and self.error is None

    def set_chip(self, chip: str) -> ChipSpec:
        """Switch chip, and adopt that chip's usual channel order with it."""
        if chip not in CHIPS:
            raise ValueError(f"Unsupported LED chip: {chip}. Known: {', '.join(CHIPS)}")

        spec = CHIPS[chip]
        self.chip = chip
        self.color_order = spec.color_order
        # The pixel count changes with the chip: start from a blank chain.
        self._sent = None
        logger.info("LED chip set to %s (%s, %s)", chip, spec.description, spec.color_order)
        return spec

    def _wire(self, pixel: tuple[int, int, int]) -> tuple[int, int, int]:
        """A pixel's channels in the order the strip wants them, which become
        Klipper's RED, GREEN and BLUE since printer.cfg fixes its order at RGB."""
        red, green, blue = pixel
        channels = {"R": red, "G": green, "B": blue}
        first, second, third = (channels[name] for name in self.color_order)
        return (first, second, third)

    def script(self, pixels: list[tuple[int, int, int]]) -> tuple[str, list[tuple[int, int, int]]]:
        """The SET_LED script that brings the strip to this frame, and the
        frame as it will then stand. An empty script means nothing changed."""
        wanted = [self._wire(pixel) for pixel in pixels]
        base = self._sent
        lines: list[str] = []

        def command(color: tuple[int, int, int], index: int | None, transmit: bool) -> str:
            red, green, blue = color
            text = f"SET_LED LED={KLIPPER_LED} RED={_level(red)} GREEN={_level(green)} BLUE={_level(blue)}"
            if index is not None:
                text += f" INDEX={index}"
            if not transmit:
                text += " TRANSMIT=0"
            # Applied at once, not lined up behind queued moves.
            return text + " SYNC=0"

        if wanted and len(set(wanted)) == 1:
            # One color everywhere, the off and manual modes: one command sets
            # the whole chain, the tail past the strip included.
            if base == wanted:
                return "", wanted
            return command(wanted[0], None, True), wanted

        if base is None or len(base) != len(wanted):
            # Not known what Klipper holds: blank the whole chain first, so a
            # pixel this frame leaves dark is dark, then send every lit one.
            lines.append(command((0, 0, 0), None, False))
            changed = [index for index, color in enumerate(wanted) if color != (0, 0, 0)]
        else:
            changed = [index for index, color in enumerate(wanted) if color != base[index]]

        for position, index in enumerate(changed):
            last = position == len(changed) - 1
            lines.append(command(wanted[index], index + 1, last))
        if not changed and lines:
            # Blanked with nothing lit after it: send the blank.
            lines[-1] = command((0, 0, 0), None, True)
        return "\n".join(lines), wanted

    def show(self, pixels: list[tuple[int, int, int]]) -> bool:
        if self.klipper is None:
            return False
        if len(pixels) > CHAIN_COUNT:
            self.error = (
                f"{len(pixels)} LEDs is more than the {CHAIN_COUNT} that printer.cfg "
                "declares for the strip; lower LED_COUNT in .env"
            )
            return False

        now = time.monotonic()
        if self.error is not None and now < self._retry_at:
            return False
        if now - self._last_full >= RESYNC_SECONDS:
            # Klipper may have restarted since: send the whole frame again.
            self._sent = None

        full = self._sent is None
        text, wanted = self.script(pixels)
        if text:
            # The motion timeout: a frame waits behind any move in progress.
            result = self.klipper.send_gcode(text, timeout=MOTION_TIMEOUT)
            if not result.get("ok"):
                if self.error is None:
                    logger.error("Failed to send LED frame: %s", result.get("error"))
                self.error = str(result.get("error") or "Klipper refused the LED frame")
                self._sent = None
                self._retry_at = now + RETRY_SECONDS
                return False
        if self.error is not None:
            logger.info("LED strip reachable through Klipper again")
        self.error = None
        self._sent = wanted
        if full:
            self._last_full = now
        return True

    def close(self) -> None:
        # Nothing held open: each frame is its own request.
        pass
