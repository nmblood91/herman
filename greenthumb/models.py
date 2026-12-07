from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, time

from greenthumb import care


@dataclass
class PlantSpec:
    name: str
    plant_id: str
    sensor_address: int
    watering_volume_ml: int
    # Water once the pot is down to this share of its soil's available water, a
    # whole percentage: the same scale as its moisture reading, so one target
    # means the same thirst in any soil. See greenthumb.care. Its water level
    # in words is worked out from it (care.water_level_for), never stored.
    target_available: int = care.DEFAULT_TARGET_AVAILABLE
    # The soil profile this plant wants. Loading a plant profile switches the
    # pot to it; the card warns if the pot is later given a different one.
    preferred_soil: str = ""
    # When the lights come on, for how many hours, and how bright this plant's
    # stretch of strip is, in percent. The stop time is worked out from the
    # first two (care.light_stop) rather than stored beside them.
    light_start_time: time = time(8, 0)
    light_hours: int = care.DEFAULT_LIGHT_HOURS
    light_brightness: int = care.DEFAULT_LIGHT_BRIGHTNESS
    # Whole millimeters, like the sweep bounds below. The carriage cannot be
    # placed over a pot to a fraction of a millimeter by eye, so a decimal
    # here would only be noise on the card.
    position_mm: int = 0
    # Which soil library entry this pot is filled with. Empty means not set,
    # which is distinct from a mix whose figures are unusable -- callers report
    # "no soil set" rather than assuming one.
    #
    # A property of the pot rather than of the plant, and grouped here with the
    # rest of them for that reason: the mix is physically in the pot, so
    # loading a plant profile leaves it alone.
    soil: str = ""
    # This pot's own field capacity reading, or None to use its soil profile's,
    # which is looked up live (GreenThumbAutomation._sync_scales). Probes of
    # the same kind still read a soaked pot of the same mix differently, so a
    # figure taken on one probe can sit well off on another; this is where the
    # pot's own probe gets its own figure.
    #
    # Taken in this pot's mix, so it goes when the pot is given a different
    # soil profile: a reading in coir says nothing about cactus mix.
    field_capacity_raw: int | None = None
    # When it was measured on this probe, or "" for a figure typed in.
    field_capacity_measured_at: str = ""
    # How the dose is laid down. "point" empties it at position_mm, which suits
    # a small pot. "sweep" walks the nozzle between the two bounds below for
    # the length of the dose, so a wide pot is watered across its width instead
    # of down one channel through the middle of the root ball.
    #
    # See greenthumb.sweep for the modes and for why the motion has to be the
    # dose rather than run beside it.
    watering_mode: str = "point"
    # Absolute rail coordinates, the same frame as position_mm, and ignored in
    # point mode. Equal values mean no span, which is why the mode cannot be
    # set to sweep until they are apart -- a sweep with no width would read as
    # configured and behave as a point.
    sweep_min_mm: int = 0
    sweep_max_mm: int = 0
    # Free text about this plant, saved and loaded with the rest of its care
    # settings. A property of the plant, not the pot: the reason you water
    # something at a given level travels with it.
    notes: str = ""
    # Which plant profile this pot's care settings came from, or "" for none.
    # Set by loading one onto the pot or saving the pot as one. Until then the
    # care settings are the code's placeholders, and the card says so rather
    # than presenting them as though somebody chose them.
    profile: str = ""
    # When this plant went into the pot, in epoch seconds: the moment a
    # different plant profile was last loaded onto it. The History chart draws
    # nothing from before it, so a new plant does not inherit the last one's
    # line. 0 means "never", and nothing is hidden. Reloading the same profile
    # or renaming the pot is not a new plant and leaves it alone.
    planted_at: int = 0
    # Auto-managed LED segment for the global strip. This is calculated by the app,
    # not exposed to the user for manual editing.
    led_start_index: int = 0
    led_end_index: int = 0
    # How this pot's stretch of strip is lit. Properties of the pot, like its
    # position, so loading a plant profile leaves them alone. light_color is
    # used during its scheduled hours (the brightness then comes from the
    # profile); the manual pair is used in manual mode with each zone set
    # separately. Two settings on purpose: changing one never changes the other.
    light_color: tuple[int, int, int] = care.DEFAULT_LIGHT_COLOR
    manual_color: tuple[int, int, int] = care.DEFAULT_LIGHT_COLOR
    manual_brightness: int = care.DEFAULT_LIGHT_BRIGHTNESS
    # Whether this pot is in use. An off pot's probe is not read, it is left
    # off the patrol and out of the status bar, and its stretch of strip stays
    # dark on the schedule; manual lighting still reaches it. A property of
    # the pot, so loading a plant profile leaves it alone.
    enabled: bool = True


@dataclass
class SensorSample:
    sensor_address: int
    moisture_percent: float
    moisture_raw: float = -1.0
    temperature_c: float | None = None
    timestamp: str = field(default_factory=lambda: datetime.now().isoformat(timespec="seconds"))


@dataclass
class PlantStatus:
    plant_id: str
    moisture_percent: float
    # The reading in the plant profiles' water level words (care.WATER_LEVEL_FLOORS),
    # or None while there is no reading.
    moisture_level: str | None
    # What waters: moisture_percent, the share of available water left,
    # against the plant's target on the same scale.
    target_available: int
    thirsty: bool = False
    pump_active: bool = False
    lighting_mode: str = "ambient"
    last_watered: str | None = None
    # How many readings are in the averaging window. Below the full window the
    # loop will not water yet, so the UI can say "still gathering" rather than
    # showing a percentage that is not yet trusted to act on.
    sample_count: int = 0
    window_size: int = 0
    # Why the pot has no reading, when it has no scale to read on: no soil
    # profile, or one missing a sensor reading. None when it has one.
    scale_problem: str | None = None
    # What the pot's probe made of its last watering: {"state", "at",
    # "minutes", "rise"}, state being pending, soaked, missed, unknown or
    # skipped. None when it has never been watered with the check on.
    last_soak: dict | None = None
    # False for a pot that has been turned off (PlantSpec.enabled).
    enabled: bool = True
