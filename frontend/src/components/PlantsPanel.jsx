import { useEffect, useRef, useState } from 'react'
import { API_BASE } from '../api'
import { describeLighting, useClock24h } from '../time'
import { cardTitle } from '../potLabel'
import { groupByCategory } from '../profileGroups'
import { PotFieldCapacity } from './PotFieldCapacity'
import { PotLightColor } from './PotLightColor'
import { OnOff } from './Segmented'

// Pot fields only. A card no longer edits what a plant wants -- that is the
// Plant Profile Editor's job, and a pot takes those settings by loading a
// plant profile.
// Keeping both here meant "Save Plant" wrote a profile as a side effect of
// saving a rail coordinate, so you could not touch one without the other.
//
// These are no longer a form waiting on a button: each field writes itself a
// moment after the last edit, so the draft is a debounce buffer rather than a
// pending change. What that costs is below -- resync has to leave a card that
// is mid-edit alone, and two states of a draft have to be held back rather
// than sent.
const draftFrom = (plant) => ({
  soil: plant.soil ?? '',
  position_mm: plant.position_mm ?? 0,
  watering_mode: plant.watering_mode ?? 'point',
  sweep_min_mm: plant.sweep_min_mm ?? 0,
  sweep_max_mm: plant.sweep_max_mm ?? 0,
})

// Mirrors greenthumb.sweep.MIN_SPAN_MM, and only for the hint below: the
// planter refuses a narrower span itself, so this number being stale would
// show a misleading warning rather than let a bad span through.
const MIN_SWEEP_SPAN_MM = 10

// Which stretch of rail each capture button fills in, for a note that names it.
// Pressing one of these on the wrong card or the wrong field is the whole risk.
const CAPTURE_LABELS = {
  position_mm: 'watering spot',
  sweep_min_mm: 'left edge',
  sweep_max_mm: 'right edge',
}

const describeSweep = (draft) => {
  const low = Number(draft.sweep_min_mm)
  const high = Number(draft.sweep_max_mm)
  if (draft.sweep_min_mm === '' || draft.sweep_max_mm === '' ||
      !Number.isFinite(low) || !Number.isFinite(high)) {
    return { text: 'Set both edges of the span.', warn: true }
  }

  const span = Math.abs(high - low)
  if (span < MIN_SWEEP_SPAN_MM) {
    return {
      text:
        `${Math.round(span)} mm is too narrow to sweep — it needs at least ` +
        `${MIN_SWEEP_SPAN_MM} mm. Use Fixed Position for a pot narrower ` +
        'than that.',
      warn: true,
    }
  }
  // Nothing to say about a good span: a problem reaches the card through the
  // held-save note, so a line stating the width would only add clutter.
  return { text: '', warn: false }
}

// How long to wait after the last edit before writing a pot field. Three of
// them are number inputs, so a save per keystroke would write 3, then 35, then
// 355 -- and 3 mm is a coordinate the gantry would happily accept. Short
// enough that nobody walks away from a card they think they have finished.
const SAVE_DEBOUNCE_MS = 700

const POSITION_FIELDS = ['position_mm', 'sweep_min_mm', 'sweep_max_mm']

// Which drafts are not worth sending yet, and what to say instead. There is no
// Save button any more, so an edit either reaches the planter or says why it
// did not: a draft that sits unsaved and unmentioned is the one failure this
// has to avoid.
const reasonToHold = (draft, plant) => {
  // Number('') is 0, which is finite and is also the left end of the rail, so
  // without this, clearing the box to retype would park the watering spot
  // there the moment the debounce fired.
  if (String(draft.position_mm).trim() === '' || !Number.isFinite(Number(draft.position_mm))) {
    return 'Watering position is blank, so nothing has been saved.'
  }
  // Positions are whole millimeters. Held rather than rounded quietly, so the
  // card never saves a different number from the one on screen.
  const fractional = POSITION_FIELDS.find(
    (field) => (field === 'position_mm' || draft.watering_mode === 'sweep') &&
      !Number.isInteger(Number(draft[field])),
  )
  if (fractional) {
    return `Use whole millimeters — ${draft[fractional]} has a decimal. Not saved.`
  }
  // The planter refuses these too. Held here so a half-typed number reads as
  // "not yet" under the field rather than a red failure in the status bar.
  const out = outsideZone(plant, Number(draft.position_mm))
  if (out) return `Watering position ${out} Not saved.`
  if (draft.watering_mode === 'sweep') {
    const summary = describeSweep(draft)
    // The API refuses a sweep whose span is too narrow to be one, so sending
    // this would be a red error for a card the user is still filling in.
    if (summary.warn) return `${summary.text} Not saved yet.`
    const edge = outsideRange(plant, 'left', Number(draft.sweep_min_mm)) ||
      outsideRange(plant, 'right', Number(draft.sweep_max_mm))
    if (edge) return `${edge} Not saved.`
  }
  return ''
}

// Each plant may only be watered inside its own stretch of rail, and the
// planter reports it (greenthumb.plants.ZONES). Null when it has not said, in
// which case the planter's own refusal is the only check.
const zoneOf = (plant) => {
  if (plant?.zone_min_mm == null || plant?.zone_max_mm == null) return null
  const low = Number(plant.zone_min_mm)
  const high = Number(plant.zone_max_mm)
  if (!Number.isFinite(low) || !Number.isFinite(high)) return null
  return { low, high }
}

const describeZone = (plant) => {
  const zone = zoneOf(plant)
  return zone ? `${zone.low}–${zone.high} mm` : ''
}

// What each rail field accepts: the whole zone for the watering position, and
// for the sweep edges the zone less 50 mm at the far end (the left edge stays
// 50 mm below the zone's top, the right edge 50 mm above its bottom). The
// planter reports the edge limits, so there is no margin to keep in step here.
// Null when it has not said.
const rangeOf = (plant, field = 'position') => {
  const zone = zoneOf(plant)
  if (!zone) return null
  const leftMax = Number(plant.sweep_left_max_mm)
  const rightMin = Number(plant.sweep_right_min_mm)
  if (field === 'left' && Number.isFinite(leftMax)) return { low: zone.low, high: leftMax }
  if (field === 'right' && Number.isFinite(rightMin)) return { low: rightMin, high: zone.high }
  return zone
}

// Appended to each rail field's title, so the range it accepts sits right
// where the number goes in. Nothing when the planter has not said.
const rangeSuffix = (plant, field) => {
  const range = rangeOf(plant, field)
  return range ? `: accepts ${range.low}–${range.high} mm` : ''
}

const EDGE_NAMES = { left: 'Left edge', right: 'Right edge' }

// "Left edge 420 mm is outside 200–395 mm." or '' when it is inside.
const outsideRange = (plant, field, value) => {
  const range = rangeOf(plant, field)
  if (!range || (value >= range.low && value <= range.high)) return ''
  return `${EDGE_NAMES[field]} ${value} mm is outside ${range.low}–${range.high} mm.`
}

// "250 mm is outside Plant 1's range (0–200 mm)." or '' when it is inside.
const outsideZone = (plant, value) => {
  const zone = zoneOf(plant)
  if (!zone || (value >= zone.low && value <= zone.high)) return ''
  return `${value} mm is outside ${plant.name}'s range (${describeZone(plant)}).`
}

// -1 is "no reading", not dry. The backend uses it for a probe that is
// unplugged or unreadable, and showing that as 0% would read as "bone dry" and
// invite watering a plant whose sensor simply fell out.
const describeMoisture = (status) => {
  if (!status) return { text: '—', hint: 'no data yet' }
  // No scale to read on: no soil profile, or one missing a sensor reading.
  // Said before the probe check, because it is the likelier cause and the
  // planter knows exactly which step is missing.
  if (status.scale_problem) {
    return { text: 'no reading', hint: status.scale_problem, warn: true }
  }
  if (status.moisture_percent == null || status.moisture_percent < 0) {
    return { text: 'no reading', hint: 'probe unplugged or unreadable', warn: true }
  }
  // Soil water: the share of the soil's available water that is left, 100%
  // just watered and 0% at wilting point. The target is on the same scale, so
  // the two read against each other directly.
  const text = `Soil water: ${status.moisture_percent.toFixed(0)}%`
  // Below a full window the loop will not water, so say so rather than show a
  // number that looks actionable.
  if (status.window_size && status.sample_count < status.window_size) {
    return {
      text,
      hint: `gathering history, ${status.sample_count}/${status.window_size}`,
    }
  }
  const level = status.moisture_level ? `${status.moisture_level} · ` : ''
  return {
    text,
    hint: `${level}waters at ${status.target_available}%`,
    dry: status.thirsty,
  }
}

// What the pot's moisture probe made of its last watering. The probe can take
// most of an hour to show a dose, so "waiting" is normal, not a fault.
const describeSoak = (soak) => {
  if (!soak) return null
  const minutes = (n) => (n === 1 ? '1 min' : `${n} min`)
  switch (soak.state) {
    case 'pending':
      return { text: `Last watering: waiting for it to show on the probe, ${minutes(soak.minutes)} so far` }
    case 'soaked':
      return { text: 'Last watering: showed up on the probe' }
    case 'missed':
      return {
        text:
          'Last watering: never showed up on the probe. Check the reservoir, ' +
          'that the nozzle lines up with the pot, and that the probe is in the soil.',
        warn: true,
      }
    case 'unknown':
      return { text: 'Last watering: could not be confirmed, the probe stopped reporting', warn: true }
    case 'skipped':
      return { text: 'Last watering: not checked (no scale, or the soil was already wet)' }
    default:
      return null
  }
}

// How close two plants have to be before capturing one looks like a mix-up.
// Pots on a meter of rail sit hundreds of millimeters apart, so anything this
// near an already-configured plant almost certainly means the carriage was
// parked over that plant and the button pressed on the wrong card.
const CONFUSION_MARGIN_MM = 50

// The Soil Profile summary on a card, the counterpart of the Plant Profile
// line. A name the library no longer has is still shown, and said to be
// missing: the pot keeps the name until it is given another.
const describeSoil = (soil, name) => {
  if (!soil) {
    return (
      <>
        <strong>{name}</strong> — no longer in the soil profiles. Clear it and
        choose another.
      </>
    )
  }
  // Wilting point is estimated when the soil profile has no reading of its
  // own. Field capacity is said under it by PotFieldCapacity, since a pot can
  // have its own.
  const wilting =
    soil.wilting_point_raw ??
    (soil.wilting_fraction != null ? 'estimated' : 'not set')
  return (
    <>
      <strong>{soil.name}</strong> — wilting point reading {wilting}.
    </>
  )
}

// The jog row under the position fields, the same steps as Controls.
const JOG_STEPS = [
  ['Move Left 50', -50],
  ['Move Left 10', -10],
  ['Move Right 10', 10],
  ['Move Right 50', 50],
]

export function PlantsPanel({
  plants,
  onSave,
  status,
  movement,
  profiles,
  onLoadProfile,
  onClearProfile,
  soils,
  // Whether the pot list has arrived yet, so an empty one can say so rather
  // than leave a bare heading.
  loaded = true,
  onMove,
  onRefresh,
}) {
  // Klipper refuses every move until the axis is homed, so the jog row is
  // disabled rather than left to fail. Undefined counts as not ready, so the
  // buttons do not flicker enabled before the first poll answers.
  const motionReady = movement?.ok !== false && movement?.homed === true
  const clock24h = useClock24h()

  const [drafts, setDrafts] = useState({})
  // Which plant profile each card has picked, keyed by plant so one card's
  // choice cannot load onto another.
  const [picked, setPicked] = useState({})
  const [expandedPlantIds, setExpandedPlantIds] = useState([])
  // Keyed by plant so a warning about one card cannot appear under another.
  const [captureNote, setCaptureNote] = useState({})

  // Why this pot's save has not gone out, kept apart from captureNote above:
  // they are written by different things at different times, and sharing one
  // slot had the save clearing the capture button's clash warning 700ms after
  // it was raised.
  const [holdNote, setHoldNote] = useState({})

  // One pending save per pot, keyed the same way: editing two cards at once
  // must not have one card's timer cancel the other's write.
  const saveTimers = useRef({})
  useEffect(() => {
    const timers = saveTimers.current
    return () => Object.values(timers).forEach(clearTimeout)
  }, [])

  const scheduleSave = (plant, draft) => {
    clearTimeout(saveTimers.current[plant.plant_id])
    saveTimers.current[plant.plant_id] = setTimeout(async () => {
      // Cleared before the write rather than after it, so a keystroke that
      // lands while the request is in flight registers as pending again and
      // the refresh below cannot overwrite it.
      delete saveTimers.current[plant.plant_id]
      const held = reasonToHold(draft, plant)
      setHoldNote((current) => ({ ...current, [plant.plant_id]: held }))
      if (held) return
      // A refused save keeps its note, and with it the draft (see the resync
      // below), so the card goes on showing what was typed and why it did not
      // go through rather than quietly reverting.
      const refused = await onSave({ ...plant, ...draft })
      if (refused) setHoldNote((current) => ({ ...current, [plant.plant_id]: refused }))
    }, SAVE_DEBOUNCE_MS)
  }

  const capturePosition = async (plant, field = 'position_mm') => {
    const say = (text) =>
      setCaptureNote((current) => ({ ...current, [plant.plant_id]: text }))

    // Asked of the planter now, not taken from the last dashboard load: that
    // can be seconds old, and an automatic move since -- the hourly patrol, a
    // watering -- would have this capture somewhere the carriage no longer is.
    let live
    try {
      const response = await fetch(`${API_BASE}/gantry/position`)
      live = await response.json()
    } catch (error) {
      say(`Could not ask the planter where the carriage is: ${error.message}`)
      return
    }
    if (live?.ok === false) {
      say('The motion board is not answering, so there is no position to use.')
      return
    }
    // An unhomed axis reports a position relative to wherever it happened to
    // power up, which is a meaningless number that looks like a real one.
    if (!live?.homed) {
      say('Home the gantry first — until then its position is not a real measurement.')
      return
    }
    if (live.moving) {
      say('The carriage is still moving. Wait for it to stop, then press again.')
      return
    }
    // Checked before converting: Number(null) is 0, which is finite, so a
    // board reporting nothing would otherwise sail through this and quietly
    // set the plant's position to the left end of the rail.
    const raw = live.position
    if (raw === null || raw === undefined || raw === '' || !Number.isFinite(Number(raw))) {
      say('No position reported. Is the motion board connected?')
      return
    }
    const here = Number(raw)
    const limit = Number(movement?.max_x)
    if (Number.isFinite(limit) && (here < 0 || here > limit)) {
      say(`${here} mm is outside the usable rail (0 to ${limit} mm).`)
      return
    }
    // The carriage is over some other plant's stretch of rail, which is the
    // wrong-card mistake caught outright rather than saved and then refused.
    const out = outsideZone(plant, Math.round(here))
    if (out) {
      say(`${out} The carriage is over another plant — jog over this one and try again.`)
      return
    }

    // The mistake this is guarding: jog to one pot, press the button on a
    // different plant's card. The captured value then lands on top of a plant
    // that is already configured there.
    // Only for the watering spot. Two pots' spots landing on top of each
    // other is a mistake; a sweep edge sitting close to the neighboring pot
    // is not, because a wide pot's span can reasonably reach most of the way
    // there -- warning about it would train the warning away.
    const clash =
      field === 'position_mm'
        ? plants.find(
            (other) =>
              other.plant_id !== plant.plant_id &&
              Math.abs(Number(other.position_mm) - here) < CONFUSION_MARGIN_MM,
          )
        : null
    const what = CAPTURE_LABELS[field]
    updateDraft(plant, field, String(Math.round(here)))
    say(
      clash
        ? `Set the ${what} for ${plant.name} to ${Math.round(here)} mm and ` +
          `saving it — but that is within ${CONFUSION_MARGIN_MM} mm of ` +
          `${clash.name}, so check this is the right card. Jog over the right ` +
          'pot and press again to correct it.'
        : `Set the ${what} for ${plant.name} to ${Math.round(here)} mm. ` +
          'Saving it now.',
    )
  }

  // Drafts mirror the plants prop, and resyncing them during render rather than
  // in an effect means the inputs never paint one frame of stale values after
  // a save. React re-runs this component immediately, before touching the DOM.
  //
  // A card with a save still pending keeps its draft. Every save ends in a
  // dashboard refresh, which lands a moment later: taking the server's copy
  // then would delete whatever was typed in the meantime. So does a card whose
  // edit was held back or refused: its note says why it was not saved, and
  // putting the old value back under that note would leave it pointing at a
  // number that is no longer on screen.
  const [syncedPlants, setSyncedPlants] = useState(null)
  if (plants !== syncedPlants) {
    setSyncedPlants(plants)
    setDrafts((current) =>
      Object.fromEntries(
        plants.map((plant) => [
          plant.plant_id,
          saveTimers.current[plant.plant_id] || holdNote[plant.plant_id]
            ? current[plant.plant_id] ?? draftFrom(plant)
            : draftFrom(plant),
        ]),
      ),
    )
  }

  const profileGroups = groupByCategory(profiles)
  const soilList = soils ?? []

  // Turning a pot off or on. switching holds the value being sent, per plant,
  // until the refresh after it lands.
  const [switching, setSwitching] = useState({})
  const [switchNote, setSwitchNote] = useState({})
  const setEnabled = async (plant, enabled) => {
    const note = (text) => setSwitchNote((current) => ({ ...current, [plant.plant_id]: text }))
    setSwitching((current) => ({ ...current, [plant.plant_id]: enabled }))
    note('')
    try {
      const response = await fetch(`${API_BASE}/plants/${plant.plant_id}/enabled`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ enabled }),
      })
      const data = await response.json().catch(() => ({}))
      if (!response.ok) {
        note(data.error || `Could not save (HTTP ${response.status})`)
        return
      }
      await onRefresh?.()
    } catch (error) {
      note(`Could not save: ${error.message}`)
    } finally {
      setSwitching((current) => {
        const next = { ...current }
        delete next[plant.plant_id]
        return next
      })
    }
  }

  const togglePlantExpanded = (plantId) => {
    setExpandedPlantIds((current) =>
      current.includes(plantId)
        ? current.filter((id) => id !== plantId)
        : [...current, plantId],
    )
  }

  // Takes the whole plant rather than its id: saving needs the pot's other
  // fields, and reading them back off the plants prop at write time would use
  // whatever the last refresh brought instead of what is on screen.
  const updateDraft = (plant, field, value) => {
    const next = { ...(drafts[plant.plant_id] ?? draftFrom(plant)), [field]: value }
    setDrafts((current) => ({ ...current, [plant.plant_id]: next }))
    scheduleSave(plant, next)
  }

  return (
    <section className="panel-section">
      <h2>Active Plants</h2>
      {!plants.length && !loaded && <p className="field-hint">Loading pots…</p>}
      <div className="cards">
        {plants.map((plant) => {
          const draft = drafts[plant.plant_id] || draftFrom(plant)
          const isExpanded = expandedPlantIds.includes(plant.plant_id)
          const plantStatus = status?.find((item) => item.plant_id === plant.plant_id)
          const off = plant.enabled === false
          // The toggle's own state while a change is on its way, so it moves
          // the moment it is pressed; the card follows once the planter answers.
          const shownOff =
            plant.plant_id in switching ? switching[plant.plant_id] === false : off
          const reading = off
            ? { text: 'Off', hint: 'Not read or watered' }
            : describeMoisture(plantStatus)
          const lastSoak = off ? null : describeSoak(plantStatus?.last_soak)

          return (
            <div key={plant.plant_id} className={`plant-card${off ? ' off' : ''}`}>
              <button
                type="button"
                className="plant-header"
                onClick={() => togglePlantExpanded(plant.plant_id)}
                aria-expanded={isExpanded}
              >
                <span>{cardTitle(plant)}</span>
                <span className="plant-reading">
                  <strong className={reading.warn ? 'warn' : reading.dry ? 'dry' : undefined}>
                    {reading.text}
                  </strong>
                  {reading.hint && <small>{reading.hint}</small>}
                </span>
                <span className="plant-chevron">{isExpanded ? '−' : '+'}</span>
              </button>

              {/* Shown collapsed too: a watering that never arrived is worth
                  seeing without opening the card. */}
              {lastSoak && (isExpanded || lastSoak.warn) && (
                <p className={`field-hint${lastSoak.warn ? ' warning' : ''}`}>{lastSoak.text}</p>
              )}

              {isExpanded && (
                <>
                  {/* Read-only: what this pot is currently set up to want.
                      It is edited in the Plant Profile Editor below, which
                      keeps one place for a plant and one for a pot. */}
                  <h3 className="card-group-title">Plant Profile</h3>
                  {/* Until a plant profile is loaded, the care settings are the
                      code's placeholders. Showing them as a summary made them
                      look chosen. */}
                  {plant.profile ? (
                    <p className="field-hint">
                      <strong>{plant.name}</strong> — waters{' '}
                      {plant.watering_volume_ml} mL at {plant.target_available}% soil water
                      {plant.water_level ? ` (${plant.water_level})` : ''}. Lights{' '}
                      {describeLighting(
                        plant.light_start_time,
                        plant.light_hours,
                        plant.light_brightness,
                        clock24h,
                      )}.
                      {plant.preferred_soil ? ` Prefers ${plant.preferred_soil}.` : ''}
                    </p>
                  ) : (
                    <p className="field-hint warning">
                      No plant profile loaded. Load one from the drop down or
                      create a new one in the Plant Profile Editor below the
                      plant cards.
                    </p>
                  )}
                  {plant.notes && <p className="field-hint">Notes: {plant.notes}</p>}

                  {/* Directly under Plant Profile because that is the block it
                      replaces: loading a plant profile rewrites those three
                      lines and touches nothing below. Only one of the two at
                      a time: the picker while the pot has no plant profile, and
                      a way to take it off once it has one. */}
                  <div className="plant-actions-row">
                    {plant.profile ? (
                      <button
                        type="button"
                        onClick={() => {
                          setPicked((current) => ({ ...current, [plant.plant_id]: '' }))
                          onClearProfile(plant.plant_id)
                        }}
                      >
                        Clear plant profile
                      </button>
                    ) : (
                      <div className="load-profile-row">
                        <select
                          aria-label={`Plant profile to load onto ${plant.name}`}
                          value={picked[plant.plant_id] ?? ''}
                          onChange={(event) =>
                            setPicked((current) => ({
                              ...current,
                              [plant.plant_id]: event.target.value,
                            }))
                          }
                        >
                          <option value="">
                            {profileGroups.length ? 'Load a plant profile…' : 'No plant profiles yet'}
                          </option>
                          {profileGroups.map(([category, members]) => (
                            <optgroup key={category} label={category}>
                              {members.map((profile) => (
                                <option key={profile.name} value={profile.name}>
                                  {profile.name}
                                </option>
                              ))}
                            </optgroup>
                          ))}
                        </select>
                        <button
                          type="button"
                          disabled={!picked[plant.plant_id]}
                          onClick={() => onLoadProfile(plant.plant_id, picked[plant.plant_id])}
                        >
                          Load
                        </button>
                      </div>
                    )}
                  </div>

                  {/* The pot's own, not the plant profile's: loading a profile
                      leaves it alone, which is why it sits outside the read-only
                      summary above. */}
                  <h3 className="card-group-title">Lights</h3>
                  <PotLightColor plant={plant} onSaved={onRefresh} />

                  <h3 className="card-group-title">Soil Profile</h3>
                  <div className="field-grid">
                    {/* The same shape as Plant Profile: the picker only while
                        the pot has no soil profile, and a summary with a way
                        to take it off once it has one. Driven by the draft, so
                        it switches the moment a choice is made; the save
                        follows a moment later like every other pot field. */}
                    {draft.soil ? (
                      <>
                        <p className="field-hint">
                          {describeSoil(soilList.find((soil) => soil.name === draft.soil), draft.soil)}
                        </p>
                        {/* Only once the soil choice is saved: the pot's own
                            reading belongs to the mix on the planter, and a
                            change still on its way would clear it. */}
                        {plant.soil === draft.soil && (
                          <PotFieldCapacity
                            plant={plant}
                            soil={soilList.find((soil) => soil.name === plant.soil)}
                            onSaved={onRefresh}
                          />
                        )}
                        {/* The plant asked for a different mix: say so, with
                            a way to switch rather than only a complaint. */}
                        {plant.preferred_soil && plant.preferred_soil !== draft.soil && (
                          <p className="field-hint warning">
                            {plant.name} prefers {plant.preferred_soil}.
                          </p>
                        )}
                        <div className="plant-actions-row">
                          {plant.preferred_soil && plant.preferred_soil !== draft.soil &&
                            soilList.some((soil) => soil.name === plant.preferred_soil) && (
                              <button
                                type="button"
                                onClick={() => updateDraft(plant, 'soil', plant.preferred_soil)}
                              >
                                Use preferred soil
                              </button>
                            )}
                          <button
                            type="button"
                            onClick={() => updateDraft(plant, 'soil', '')}
                          >
                            Clear soil profile
                          </button>
                        </div>
                      </>
                    ) : (
                      <>
                        <p className="field-hint warning">
                          No soil profile set. Choose one from the drop down or
                          create a new one in the Soil Profile Editor below the
                          plant cards.
                        </p>
                        <div className="plant-actions-row">
                          <div className="load-profile-row">
                            <select
                              aria-label={`Soil profile for ${plant.name}`}
                              value=""
                              onChange={(event) =>
                                updateDraft(plant, 'soil', event.target.value)
                              }
                            >
                              <option value="">
                                {soilList.length ? 'Choose a soil profile…' : 'No soil profiles yet'}
                              </option>
                              {soilList.map((soil) => (
                                <option key={soil.name} value={soil.name}>
                                  {soil.name}
                                </option>
                              ))}
                            </select>
                          </div>
                        </div>
                      </>
                    )}
                  </div>

                  <h3 className="card-group-title">Watering</h3>
                  <div className="field-grid">
                    <label>
                      Watering mode
                      <select
                        value={draft.watering_mode}
                        onChange={(event) =>
                          updateDraft(plant, 'watering_mode', event.target.value)
                        }
                      >
                        <option value="point">Fixed Position</option>
                        <option value="sweep">Sweep Range</option>
                      </select>
                    </label>

                    {/* Same container as the sweep edges, so the field and its
                        button are laid out the same in either mode. */}
                    {draft.watering_mode === 'point' && (
                      <div className="position-fields">
                        <label>
                          Watering position (mm){rangeSuffix(plant)}
                          <input
                            type="number"
                            step="1"
                            value={draft.position_mm}
                            min={zoneOf(plant)?.low}
                            max={zoneOf(plant)?.high}
                            onChange={(event) =>
                              updateDraft(plant, 'position_mm', event.target.value)
                            }
                          />
                          {/* No field argument: this one captures the watering
                              position, and that is also the only field whose
                              capture checks for a neighboring pot. */}
                          <button type="button" onClick={() => capturePosition(plant)}>
                            Use current position
                          </button>
                        </label>
                      </div>
                    )}

                    {draft.watering_mode === 'sweep' && (
                      <div className="position-fields">
                        <label>
                          Left edge (mm){rangeSuffix(plant, 'left')}
                          <input
                            type="number"
                            step="1"
                            value={draft.sweep_min_mm}
                            min={rangeOf(plant, 'left')?.low}
                            max={rangeOf(plant, 'left')?.high}
                            onChange={(event) =>
                              updateDraft(plant, 'sweep_min_mm', event.target.value)
                            }
                          />
                          <button
                            type="button"
                            onClick={() => capturePosition(plant, 'sweep_min_mm')}
                          >
                            Use current position
                          </button>
                        </label>
                        <label>
                          Right edge (mm){rangeSuffix(plant, 'right')}
                          <input
                            type="number"
                            step="1"
                            value={draft.sweep_max_mm}
                            min={rangeOf(plant, 'right')?.low}
                            max={rangeOf(plant, 'right')?.high}
                            onChange={(event) =>
                              updateDraft(plant, 'sweep_max_mm', event.target.value)
                            }
                          />
                          <button
                            type="button"
                            onClick={() => capturePosition(plant, 'sweep_max_mm')}
                          >
                            Use current position
                          </button>
                        </label>
                      </div>
                    )}

                    {/* Nudge the carriage over the pot without leaving the
                        card for Controls, then capture where it landed. Every
                        move reloads the dashboard, so the capture buttons
                        read the new position rather than the old one. */}
                    <div className="jog-row">
                      {JOG_STEPS.map(([label, distance]) => (
                        <button
                          key={label}
                          type="button"
                          disabled={!motionReady}
                          onClick={() => onMove(distance)}
                        >
                          {label}
                        </button>
                      ))}
                    </div>
                    {movement?.ok === false && (
                      <p className="field-hint">
                        The motion board is not responding, so the gantry cannot be moved.
                      </p>
                    )}

                    {/* What the capture buttons and the saves actually did.
                        Kept here, beside the buttons, because unlike the
                        how-to these change with what just happened. */}
                    {captureNote[plant.plant_id] && (
                      <p className="field-hint warning">{captureNote[plant.plant_id]}</p>
                    )}
                    {holdNote[plant.plant_id] && (
                      <p className="field-hint warning">{holdNote[plant.plant_id]}</p>
                    )}
                  </div>

                  {/* Last on the card: it is about the pot as a whole, not one
                      of the groups above. No hold to confirm, since turning a
                      pot back on loses nothing. Shows the choice the moment
                      it is made, before the planter answers. */}
                  <h3 className="card-group-title">Pot</h3>
                  <OnOff
                    label={`Whether ${plant.name} is in use`}
                    value={!shownOff}
                    onChange={(on) => setEnabled(plant, on)}
                  />
                  <p className="field-hint">
                    {shownOff
                      ? 'Off: its probe is not read, it is left out of the hourly patrol and its schedule lights stay dark. Manual lighting still reaches it, and its settings can still be changed.'
                      : 'Switch it off for an empty spot or a probe you have taken out: it stops being read, watered and lit on the schedule.'}
                  </p>
                  {switchNote[plant.plant_id] && (
                    <p className="field-hint warning">{switchNote[plant.plant_id]}</p>
                  )}
                </>
              )}
            </div>
          )
        })}
      </div>
    </section>
  )
}
