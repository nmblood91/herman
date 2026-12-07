import sys, types, time
from datetime import time as dtime

sys.modules["smbus2"] = types.ModuleType("smbus2")

from greenthumb.hardware import led_strip
from greenthumb.hardware.led_strip import CHAIN_COUNT, KlipperStrip
from greenthumb.hardware.lighting import (
    DEFAULT_RAINBOW_SPEED,
    FASTEST_CYCLE_SECONDS,
    FRAME_INTERVAL,
    SLOWEST_CYCLE_SECONDS,
    LedController,
    Zone,
    rainbow_cycle_seconds,
)
from greenthumb.services.automation import within_window

# --- frame building ---
class FakeStrip:
    available = True
    error = None

    def __init__(self, order="RGB"):
        self.color_order = order
        self.frames = []

    def show(self, pixels):
        self.frames.append(list(pixels))
        return True

    def close(self):
        pass


def controller(count=60):
    strip = FakeStrip()
    return LedController(led_count=count, strip=strip), strip


led, strip = controller()
led.set_mode("off")
led._render()
assert set(strip.frames[-1]) == {(0, 0, 0)}, strip.frames[-1]
print("ok: off mode blanks every pixel")

led.set_static_color((255, 0, 0))
led.set_brightness(100)
led._render()
assert set(strip.frames[-1]) == {(255, 0, 0)}
assert led.mode == "manual", led.mode
print("ok: manual mode fills the strip and switches mode")

led.set_brightness(50)
led._render()
assert set(strip.frames[-1]) == {(127, 0, 0)}, strip.frames[-1]
print("ok: brightness scales the frame")

led.set_brightness(0)
led._render()
assert set(strip.frames[-1]) == {(0, 0, 0)}
print("ok: zero brightness goes dark without changing mode")
assert led.mode == "manual"

# identical frames must not be rewritten
led.set_brightness(100)
led._render()
before = len(strip.frames)
led._render()
led._render()
assert len(strip.frames) == before, "rewrote an unchanged frame"
print("ok: unchanged frames are not re-sent")

# rainbow spans hues and advances
led, strip = controller()
led.set_mode("rainbow")
led.set_brightness(100)
led._render()
first = strip.frames[-1]
assert len(set(first)) > 5, f"rainbow not varied: {set(first)}"
led._rainbow_offset = 40
led._render()
assert strip.frames[-1] != first, "rainbow did not advance"
print(f"ok: rainbow spans {len(set(first))} distinct colors and animates")

# The speed slider runs from a two-minute cycle to a twenty-second one, which
# is as fast as five frames a second stays smooth, and the default drifts.
assert rainbow_cycle_seconds(1) == SLOWEST_CYCLE_SECONDS
assert abs(rainbow_cycle_seconds(100) - FASTEST_CYCLE_SECONDS) < 1e-9
cycles = [rainbow_cycle_seconds(speed) for speed in range(1, 101)]
assert cycles == sorted(cycles, reverse=True), "a faster setting gave a slower rainbow"
assert 30 < rainbow_cycle_seconds(DEFAULT_RAINBOW_SPEED) < 50, rainbow_cycle_seconds(DEFAULT_RAINBOW_SPEED)
# At most a hundredth of the wheel a frame at the fastest setting.
assert 256 * FRAME_INTERVAL / FASTEST_CYCLE_SECONDS <= 2.56 + 1e-9
assert led.set_rainbow_speed(-5)["rainbow_speed"] == 0
assert led.set_rainbow_speed(250)["rainbow_speed"] == 100
for bad in (True, "fast", None):
    try:
        led.set_rainbow_speed(bad)
    except (ValueError, TypeError):
        pass
    else:
        raise AssertionError(f"accepted rainbow speed {bad!r}")
assert led.rainbow_speed == 100
print("ok: rainbow speed maps 1-100 onto a 2 min to 20 s cycle and refuses junk")

# Even the slowest setting must still move: the offset is fractional, so the
# per-frame step of about 0.4 accumulates instead of rounding to nothing.
led.set_rainbow_speed(1)
led._rainbow_offset = 0.0
frames = round(rainbow_cycle_seconds(1) / FRAME_INTERVAL)
led._advance_rainbow()
assert 0 < led._rainbow_offset < 1, led._rainbow_offset
for _ in range(frames - 1):
    led._advance_rainbow()
assert abs(led._rainbow_offset % 256) < 1e-6 or abs(led._rainbow_offset - 256) < 1e-6, led._rainbow_offset
print("ok: the slowest rainbow still advances, and takes its full two minutes a cycle")

# 0 pauses it where it is: the colors stay, and stop moving.
led.set_rainbow_speed(37)
for _ in range(10):
    led._advance_rainbow()
held = led._rainbow_offset
paused = led.set_rainbow_speed(0)
assert paused["rainbow_speed"] == 0 and paused["rainbow_cycle_seconds"] is None, paused
assert rainbow_cycle_seconds(0) is None
for _ in range(100):
    led._advance_rainbow()
assert led._rainbow_offset == held, (led._rainbow_offset, held)
led._render()
assert len(set(strip.frames[-1])) > 5, "a paused rainbow went blank instead of holding its colors"
led.set_rainbow_speed(50)
led._advance_rainbow()
assert led._rainbow_offset != held, "it did not start again from where it paused"
print("ok: speed 0 holds the rainbow still, keeps its colors, and it moves on again from there")

# schedule mode lights only the plants that are on, each in its own color
led, strip = controller(count=60)
GREEN, RED = (0, 255, 0), (255, 0, 0)
led.set_mode("schedule")
led.set_plant_segments([
    Zone(0, 4, lit=True, brightness=100, color=GREEN),
    Zone(5, 9, lit=False, brightness=100, color=GREEN),
    Zone(10, 14, lit=True, brightness=100, color=RED),
    Zone(15, 19, lit=False, brightness=100),
])
led._render()
frame = strip.frames[-1]
assert frame[0:5] == [GREEN] * 5, frame[0:5]
assert frame[5:10] == [(0, 0, 0)] * 5, frame[5:10]
assert frame[10:15] == [RED] * 5, frame[10:15]
assert frame[15:20] == [(0, 0, 0)] * 5
print("ok: schedule lights only the plants inside their window, each in its own color")

# The regression: schedule used to light every pot in the color last picked
# for manual mode.
led.set_static_color((0, 0, 255))
led.set_mode("schedule")
led.set_plant_segments([Zone(0, 4, lit=True, brightness=100)])
led._render()
assert strip.frames[-1][0:5] == [(255, 255, 255)] * 5, strip.frames[-1][0:5]
print("ok: a manual color no longer leaks into schedule, which defaults to white")

# Each plant's stretch runs at that plant's own brightness, and the strip-wide
# brightness does not scale it on top.
led.set_brightness(10)
led.set_plant_segments([
    Zone(0, 4, lit=True, brightness=100, color=GREEN),
    Zone(5, 9, lit=True, brightness=50, color=GREEN),
    Zone(10, 14, lit=False, brightness=100, color=GREEN),
    Zone(15, 19, lit=True, brightness=0, color=GREEN),
])
led._render()
frame = strip.frames[-1]
assert frame[0:5] == [GREEN] * 5, frame[0:5]
assert frame[5:10] == [(0, 127, 0)] * 5, frame[5:10]
assert frame[10:15] == [(0, 0, 0)] * 5, "an unlit plant was drawn"
assert frame[15:20] == [(0, 0, 0)] * 5, "a plant at 0% was drawn"
print("ok: in schedule mode each plant is lit at its own brightness")

# Manual, all zones: the strip-wide color and brightness, and white at 75%
# out of the box.
led, strip = controller(count=60)
led.set_mode("manual")
assert led.manual_scope == "all"
led._render()
assert set(strip.frames[-1]) == {(191, 191, 191)}, set(strip.frames[-1])
led.set_static_color((0, 200, 0))
led.set_brightness(50)
led._render()
assert set(strip.frames[-1]) == {(0, 100, 0)}, set(strip.frames[-1])
print("ok: manual for all zones fills the strip, white at 75% by default")

# Manual, each zone separately: every pot its own color and brightness, the
# strip-wide pair ignored, and LEDs between zones dark.
led.set_manual_scope("zones")
led.set_plant_segments([
    Zone(0, 4, manual_color=RED, manual_brightness=100),
    Zone(5, 9),
    Zone(12, 14, lit=True, color=GREEN, manual_color=(0, 0, 255), manual_brightness=0),
])
led._render()
frame = strip.frames[-1]
assert frame[0:5] == [RED] * 5, frame[0:5]
assert frame[5:10] == [(191, 191, 191)] * 5, "an untouched zone is not white at 75%"
assert frame[10:12] == [(0, 0, 0)] * 2, "LEDs between zones were lit"
assert frame[12:15] == [(0, 0, 0)] * 3, "a zone at 0% was drawn, or its schedule color leaked in"
assert frame[15:] == [(0, 0, 0)] * 45
print("ok: manual for separate zones lights each its own way and leaves the gaps dark")

led.set_manual_scope("ALL")
assert led.manual_scope == "all"
for bad in ("some", "", None):
    try:
        led.set_manual_scope(bad)
    except ValueError:
        pass
    else:
        raise AssertionError(f"accepted manual scope {bad!r}")
print("ok: the manual scope is all or zones and nothing else")

# segments beyond the strip must not blow up or wrap
led.set_mode("schedule")
led.set_plant_segments([Zone(18, 99, lit=True)])
led._render()
assert len(strip.frames[-1]) == 60
print("ok: an over-long segment is clipped to the strip")

# --- the strip, through Klipper ---
class FakeKlipper:
    """Records each script; answers ok unless told to fail."""

    def __init__(self):
        self.scripts = []
        self.fail = None

    def send_gcode(self, gcode, timeout=None):
        self.scripts.append(gcode)
        if self.fail:
            return {"ok": False, "error": self.fail}
        return {"ok": True, "result": {}}


def commands(script):
    """Each SET_LED line as {param: value}."""
    found = []
    for line in script.splitlines():
        words = line.split()
        assert words[0] == "SET_LED", line
        found.append(dict(word.split("=", 1) for word in words[1:]))
    return found


# Every byte survives the trip: Klipper turns the fraction back into a byte
# with int(v * 255 + .5).
for value in range(256):
    assert int(float(led_strip._level(value)) * 255 + 0.5) == value, value
print("ok: every channel value reaches Klipper as the same byte")

klip = FakeKlipper()
strip = KlipperStrip(klip, color_order="RGB")
assert strip.available
assert strip.show([(255, 0, 0)] * 20) is True
(only,) = commands(klip.scripts[-1])
assert only == {"LED": "strip", "RED": "1", "GREEN": "0", "BLUE": "0", "SYNC": "0"}, only
print("ok: one color everywhere is one command, applied at once")

sent = len(klip.scripts)
assert strip.show([(255, 0, 0)] * 20) is True
assert len(klip.scripts) == sent, "an unchanged frame was sent again"
print("ok: a frame Klipper already holds is not sent")

frame = [(255, 0, 0)] * 20
frame[2] = (0, 255, 0)
frame[7] = (0, 0, 255)
assert strip.show(frame) is True
lines = commands(klip.scripts[-1])
assert [line["INDEX"] for line in lines] == ["3", "8"], lines
assert lines[0]["TRANSMIT"] == "0" and "TRANSMIT" not in lines[1], lines
assert lines[0]["GREEN"] == "1" and lines[1]["BLUE"] == "1"
print("ok: only changed pixels are sent, 1-based, transmitted once at the end")

# A strip that does not know what Klipper holds blanks the chain, then sends
# only the lit pixels.
klip = FakeKlipper()
strip = KlipperStrip(klip, color_order="RGB")
frame = [(0, 0, 0)] * 20
frame[0] = (10, 20, 30)
frame[19] = (40, 50, 60)
strip.show(frame)
lines = commands(klip.scripts[-1])
assert "INDEX" not in lines[0] and lines[0]["RED"] == "0" and lines[0]["TRANSMIT"] == "0", lines[0]
assert [line.get("INDEX") for line in lines[1:]] == ["1", "20"], lines
assert len(lines) == 3
print("ok: a first frame blanks the chain and sends only the lit pixels")

# Color order is done here, since printer.cfg fixes Klipper's at RGB: the
# first channel the strip wants goes out as RED.
klip = FakeKlipper()
strip = KlipperStrip(klip, color_order="GRB")
strip.show([(255, 0, 0)] * 5)
(only,) = commands(klip.scripts[-1])
assert (only["RED"], only["GREEN"], only["BLUE"]) == ("0", "1", "0"), only
strip.color_order = "BRG"
strip.show([(10, 20, 30)] * 5)
(only,) = commands(klip.scripts[-1])
level = led_strip._level
assert (only["RED"], only["GREEN"], only["BLUE"]) == (level(30), level(10), level(20)), only
print("ok: color order reorders the channels before they reach Klipper")

# A failed send: reported, not retried every half second, and the next frame
# that goes is whole, since Klipper may have restarted.
klip = FakeKlipper()
strip = KlipperStrip(klip, color_order="RGB")
strip.show([(1, 2, 3)] * 20)
klip.fail = "Printer is not ready"
mixed = [(0, 0, 0)] * 20
mixed[4] = (9, 9, 9)
assert strip.show(mixed) is False
assert not strip.available and strip.error == "Printer is not ready", strip.error
tries = len(klip.scripts)
assert strip.show(mixed) is False
assert len(klip.scripts) == tries, "retried straight away instead of waiting"
klip.fail = None
strip._retry_at = 0.0
assert strip.show(mixed) is True and strip.available and strip.error is None
lines = commands(klip.scripts[-1])
assert "INDEX" not in lines[0] and [line.get("INDEX") for line in lines[1:]] == ["5"], lines
print("ok: a failed send is reported, waits before retrying, then sends the whole frame")

# Klipper forgets the strip when it restarts, so the whole frame goes again
# every RESYNC_SECONDS even when nothing changed.
strip._last_full -= led_strip.RESYNC_SECONDS + 1
sent = len(klip.scripts)
assert strip.show(mixed) is True
assert len(klip.scripts) == sent + 1, "the resync sent nothing"
assert "INDEX" not in commands(klip.scripts[-1])[0]
print("ok: the whole frame is resent now and then, in case Klipper restarted")

assert strip.show([(0, 0, 0)] * (CHAIN_COUNT + 1)) is False
assert str(CHAIN_COUNT) in strip.error and not strip.available
print("ok: a strip longer than the chain printer.cfg declares is refused")

lost = KlipperStrip(None)
assert not lost.available and lost.show([(1, 1, 1)]) is False
print("ok: with no Klipper the strip reports unavailable instead of pretending")

# The controller's default strip is this one, on the automation's client.
klip = FakeKlipper()
led = LedController(klipper=klip)
assert isinstance(led.strip, KlipperStrip) and led.strip.klipper is klip
assert led.status()["ready"] is True
led.set_mode("off")
led._render()
assert len(klip.scripts) == 1
led._render()
assert len(klip.scripts) == 1, "an unchanged frame was sent again"
led._last_sent_at -= led_strip.RESYNC_SECONDS + 1
led.strip._last_full -= led_strip.RESYNC_SECONDS + 1
led._render()
assert len(klip.scripts) == 2, "the controller never resent an unchanged frame"
print("ok: the controller drives Klipper, and resends a static frame now and then")

# --- schedule window maths ---
assert within_window(dtime(12, 0), dtime(8, 0), dtime(20, 0)) is True
assert within_window(dtime(7, 0), dtime(8, 0), dtime(20, 0)) is False
assert within_window(dtime(20, 0), dtime(8, 0), dtime(20, 0)) is False
assert within_window(dtime(8, 0), dtime(8, 0), dtime(20, 0)) is True
print("ok: daytime window boundaries")

assert within_window(dtime(23, 0), dtime(20, 0), dtime(6, 0)) is True
assert within_window(dtime(3, 0), dtime(20, 0), dtime(6, 0)) is True
assert within_window(dtime(12, 0), dtime(20, 0), dtime(6, 0)) is False
print("ok: overnight window wraps past midnight")

# --- thread lifecycle ---
led, strip = controller()
led.set_mode("manual")
led.start()
time.sleep(0.2)
led.stop()
assert strip.frames, "render thread produced nothing"
print("ok: render thread starts, draws, and stops cleanly")

print("\nall LED checks passed")
