"""A pot's own field capacity reading, over its soil profile's.

Probes of the same kind read a soaked pot of the same mix differently, so a
soil profile's single figure can sit well off on another pot's probe. A pot
can carry its own; without one it uses the soil profile's, looked up live.
"""

import sys
import types

sys.modules["smbus2"] = types.ModuleType("smbus2")
sys.modules["spidev"] = types.ModuleType("spidev")

from greenthumb import soil_library, state
from greenthumb.config import settings
from greenthumb.hardware import soil_sensors
from greenthumb.hardware.soil_sensors import MIN_CALIBRATION_SPAN
from greenthumb.models import SensorSample
from greenthumb.services.automation import GreenThumbAutomation
from tests.helpers import CalibrationSurface, temp_state, temp_store

settings.auto_watering_enabled = False

DRY = settings.moisture_raw_dry  # 320
R_AND_R = "Rich & Retentive Mix"
FAST = "Fast-Draining Mix"


class Klip:
    def status(self): return {"ok": True, "position": 0.0, "homed": True, "max_x": 890.0}
    def __getattr__(self, n): return lambda *a, **k: {"ok": True}


class Hub(CalibrationSurface):
    addresses = [0x36, 0x37, 0x38, 0x39]

    def __init__(self):
        self.calibration = {}
        self.field_capacity = {}
        self.wilting_point = {}

    def read_one(self, address):
        return SensorSample(address, self.raw_to_percent(600.0, address), 600.0, 21.0)


class Nul:
    mode = "off"; color = (0, 0, 0); brightness = 0
    def __getattr__(self, n): return lambda *a, **k: {}


def build(path):
    return GreenThumbAutomation(
        Hub(), Klip(), Nul(), Nul(), history=temp_store(), state_path=path,
    )


def setup():
    path = temp_state()
    soil_library.install(path=path)
    state.save_soil(R_AND_R, {"field_capacity_raw": 1000, "wilting_point_raw": None}, path)
    auto = build(path)
    first, second = auto.plants[0], auto.plants[1]
    auto.save_pot(first.plant_id, soil=R_AND_R)
    auto.save_pot(second.plant_id, soil=R_AND_R)
    return auto, first, second


def capacity_of(auto, plant):
    return auto.sensor_hub.field_capacity.get(plant.sensor_address)


# --- without one, the soil profile's ---

auto, first, second = setup()
assert capacity_of(auto, first) == 1000, capacity_of(auto, first)
assert auto.field_capacity_source(first) == "soil"
print("ok: a pot with no reading of its own uses its soil profile's")

# --- with one, its own, and only that pot ---

result = auto.set_pot_field_capacity(first.plant_id, 930)
assert capacity_of(auto, first) == 930, capacity_of(auto, first)
assert capacity_of(auto, second) == 1000, "another pot of the same mix moved"
assert result["field_capacity_source"] == "pot", result
assert result["field_capacity_measured_at"] == "", "a typed figure claims to be measured"
print("ok: a pot's own reading is its top, and the other pots keep the soil profile's")

# Wilting point estimated up from its own top, not the soil profile's.
fraction = state.available_water_fraction(state.load_soils(auto._state_path)[R_AND_R])
expected = round(DRY + (930 - DRY) * fraction)
assert auto.sensor_hub.wilting_point[first.sensor_address] == expected, (
    auto.sensor_hub.wilting_point[first.sensor_address], expected,
)
print("ok: its wilting point is estimated from its own field capacity")

# A soil profile's wilting point reading came from some other probe, so a pot
# with its own field capacity still estimates.
state.save_soil(R_AND_R, {"wilting_point_raw": 500}, auto._state_path)
auto._sync_scales()
assert auto.sensor_hub.wilting_point[first.sensor_address] == expected
assert auto.sensor_hub.wilting_point[second.sensor_address] == 500
assert auto.wilting_point_source(first) == "estimated"
assert auto.wilting_point_source(second) == "reading"
print("ok: the soil profile's wilting point reading is used only by pots without their own top")

# A new soil profile reading reaches the others and not this one.
state.save_soil(R_AND_R, {"field_capacity_raw": 1010}, auto._state_path)
auto._sync_scales()
assert capacity_of(auto, first) == 930
assert capacity_of(auto, second) == 1010
assert auto._pots_using(R_AND_R) == [second.name], auto._pots_using(R_AND_R)
print("ok: the soil profile's new reading skips the pot with its own, and says so")

# --- it survives a restart ---

again = build(auto._state_path)
restored = again.get_plant(first.plant_id)
assert restored.field_capacity_raw == 930, restored.field_capacity_raw
assert capacity_of(again, restored) == 930
print("ok: it comes back after a restart")

# --- re-saving the pot in the same mix keeps it; another mix drops it ---

auto.save_pot(first.plant_id, soil=R_AND_R, position_mm=first.position_mm)
assert first.field_capacity_raw == 930
auto.save_pot(first.plant_id, soil=FAST)
assert first.field_capacity_raw is None, "a reading taken in another mix was kept"
assert capacity_of(auto, first) == state.load_soils(auto._state_path)[FAST]["field_capacity_raw"]
print("ok: the same mix keeps it, a different mix drops it")

# Loading a plant profile that switches the soil drops it as well.
auto.set_pot_field_capacity(first.plant_id, 930)
state.save_profile("Cactus", {"preferred_soil": R_AND_R}, auto._state_path)
auto.apply_plant_profile(first.plant_id, "Cactus")
assert first.soil == R_AND_R and first.field_capacity_raw is None
print("ok: a plant profile that changes the soil drops it too")

# --- clearing goes back to the soil profile's ---

auto.set_pot_field_capacity(first.plant_id, 930)
auto.set_pot_field_capacity(first.plant_id, None)
assert first.field_capacity_raw is None
assert capacity_of(auto, first) == 1010
print("ok: clearing it goes back to the soil profile's")

# --- refusals store nothing ---

auto.set_pot_field_capacity(first.plant_id, 930)
for bad in (DRY + MIN_CALIBRATION_SPAN - 1, "abc", True, float("nan")):
    try:
        auto.set_pot_field_capacity(first.plant_id, bad)
    except ValueError:
        pass
    else:
        raise AssertionError(f"accepted {bad!r}")
    assert first.field_capacity_raw == 930, bad
assert auto.set_pot_field_capacity(first.plant_id, DRY + MIN_CALIBRATION_SPAN)
print("ok: too close to the air reading, or not a number, is refused and nothing changes")

bare = build(temp_state())
try:
    bare.set_pot_field_capacity(bare.plants[2].plant_id, 900)
except ValueError as error:
    assert "soil profile" in str(error), error
else:
    raise AssertionError("a pot with no soil profile took a field capacity")
print("ok: a pot with no soil profile is refused")

# --- measuring with the pot's own probe ---

auto, first, second = setup()
soil_sensors_collect = soil_sensors._collect
try:
    def canned(hub, seconds, interval, progress=True, addresses=None):
        target = (addresses or hub.addresses)[0]
        return {target: {"reads": 50, "errors": 0, "values": [945.0] * 50}}
    soil_sensors._collect = canned
    outcome = auto.measure_pot_field_capacity(first.plant_id, seconds=5)
finally:
    soil_sensors._collect = soil_sensors_collect
assert outcome["written"], outcome
assert first.field_capacity_raw == 945 and first.field_capacity_measured_at, first
assert capacity_of(auto, first) == 945 and capacity_of(auto, second) == 1000
assert state.load_soils(auto._state_path)[R_AND_R]["field_capacity_raw"] == 1000, "the soil moved"
print("ok: measuring stores on this pot, dated, and leaves the soil profile alone")
