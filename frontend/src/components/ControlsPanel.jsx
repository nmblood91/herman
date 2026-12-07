import { useEffect, useRef, useState } from 'react'
import { API_BASE } from '../api'

// A slider fires a change per pixel of drag. Lighting applies on the spot here
// rather than behind a save button, so the writes are coalesced instead.
const APPLY_DEBOUNCE_MS = 250

// Three of the rows below are built from a list the API supplies, so when the
// API does not answer they render as a heading with nothing under it -- which
// reads as a UI that has lost those controls rather than a planter that has
// not answered yet. The jog buttons above have the better behavior: they stay
// where they are and gray out. These do the same, with a disabled placeholder
// holding the row open and a hint saying what is missing.
const WAITING_HINT =
  'Waiting on the planter for this list. If the bar at the top says the ' +
  'connection failed, these fill themselves in once it answers.'

// Both plant rows come from the same list, so the reason is given once rather
// than identically under each of them.
const NO_PLANTS_HINT =
  'Waiting on the planter for the plant list, so this row and Water Plant ' +
  'below have nothing to name. If the bar at the top says the connection ' +
  'failed, both fill themselves in once it answers.'

const UI_MODE_BY_BACKEND = {
  schedule: 'schedule',
  manual: 'manual',
  rainbow: 'rainbow',
  off: 'off',
}

const BACKEND_MODE_BY_UI = {
  schedule: 'schedule',
  manual: 'manual',
  rainbow: 'rainbow',
  off: 'off',
}

// Mirrors rainbow_cycle_seconds in greenthumb/hardware/lighting.py, so the
// label follows the slider while it is dragged rather than after the save.
// 0 holds the rainbow still.
const DEFAULT_RAINBOW_SPEED = 82
const describeCycle = (speed) => {
  if (speed <= 0) return 'Paused'
  const seconds = 120 * (2 / 120) ** ((Math.min(Math.max(speed, 1), 100) - 1) / 99)
  if (seconds >= 60) {
    const minutes = Math.floor(seconds / 60)
    const rest = Math.round(seconds % 60)
    return rest ? `${minutes} min ${rest} s a cycle` : `${minutes} min a cycle`
  }
  return `${seconds < 10 ? seconds.toFixed(1) : Math.round(seconds)} s a cycle`
}

// A zone's manual brightness and color as the controls hold them.
const lookFrom = (zone) => ({
  brightness: zone.manual_brightness ?? 75,
  color: toHexColor(zone.manual_color),
})

const toHexColor = (value) => {
  if (Array.isArray(value)) {
    const [r, g, b] = value
    return `#${[r, g, b].map((channel) => channel.toString(16).padStart(2, '0')).join('')}`
  }
  return value || '#ffffff'
}

const parseHexColor = (hex) => {
  const clean = hex.replace('#', '')
  const full = clean.length === 3 ? clean.split('').map((char) => char + char).join('') : clean
  const numeric = Number.parseInt(full, 16)
  return { r: (numeric >> 16) & 255, g: (numeric >> 8) & 255, b: numeric & 255 }
}

export function ControlsPanel({
  plants,
  quiet,
  onRefresh,
  gantryPosition,
  overview,
  onHome,
  onMove,
  onMoveToEnd,
  onMoveToPlant,
  onWaterPlant,
}) {
  const lighting = overview?.lighting

  // Klipper refuses a jog until the axis has a reference, so an unhomed gantry
  // turns those buttons into a guaranteed failure. Disabled rather than left
  // to fail, since the error arrives a second later in a status bar the user
  // may not be looking at.
  //
  // Undefined overview counts as not ready, so the buttons stay disabled until
  // the first poll answers rather than flickering enabled for a moment.
  const movement = overview?.movement
  const boardDown = movement?.ok === false
  const motionReady = !boardDown && movement?.homed === true
  // Nothing homes until the motor direction test on the Calibration tab has
  // passed, so the button is locked rather than left to fail. Undefined counts
  // as untested, like movement above.
  const directionChecked = overview?.motor_direction?.checked === true
  // Moving to a pot or a rail end, and watering, home first by themselves when
  // the motor is idle, so they only need a board that answers and a motor that
  // may home. The jogs still need a home: a jog from an unknown place means
  // nothing, and Klipper refuses it.
  const canHomeAndGo = Boolean(movement) && !boardDown && directionChecked

  // Defaulted here rather than at each use: a failed dashboard load leaves the
  // prop an empty array today, but a crash on undefined would take the whole
  // panel down, jog buttons included.
  const plantList = plants ?? []

  const [ledMode, setLedMode] = useState('schedule')
  const [brightness, setBrightness] = useState(75)
  const [rainbowSpeed, setRainbowSpeed] = useState(DEFAULT_RAINBOW_SPEED)
  const [color, setColor] = useState('#ffffff')
  // Manual lights the whole strip one way, or each pot's zone its own way. The
  // zone's own pair is held apart from the strip-wide one, so flipping between
  // the two never carries one zone's look onto the whole strip.
  const [manualScope, setManualScope] = useState('all')
  const [zoneId, setZoneId] = useState('')
  // Every zone's own look, held here rather than read from the overview when a
  // zone is picked: the overview is only as fresh as the last dashboard load,
  // and editing the lights does not trigger one, so a zone changed and then
  // revisited used to come back showing its old values.
  const [zoneLooks, setZoneLooks] = useState({})
  // Zones with an edit not yet confirmed by the planter. Their local look is
  // kept through a refresh, which could otherwise land between the edit and
  // its save and put the old values back.
  const [unsavedZones, setUnsavedZones] = useState({})
  const [lightingError, setLightingError] = useState('')
  const [quietStatus, setQuietStatus] = useState('')
  // Strip-wide settings with a drag still waiting to be sent. A refresh that
  // lands in that gap must not snap the slider back to the old value.
  const [pendingKeys, setPendingKeys] = useState({})
  const [dances, setDances] = useState([])
  const [dancing, setDancing] = useState('')
  const [danceStatus, setDanceStatus] = useState('')

  // Follows the server during render rather than in an effect, so the controls
  // never paint one frame of stale values after a refresh. Keyed on the
  // lighting values rather than the overview object, which the page re-reads
  // every few seconds: a refresh between a slider drag and its save would
  // otherwise snap the slider back.
  const servedLighting = JSON.stringify(lighting ?? null)
  const [syncedLighting, setSyncedLighting] = useState(null)
  if (servedLighting !== syncedLighting) {
    setSyncedLighting(servedLighting)
    setLedMode(UI_MODE_BY_BACKEND[lighting?.mode] ?? ledMode)
    if (!pendingKeys.brightness) setBrightness(lighting?.brightness ?? brightness)
    if (!pendingKeys.rainbowSpeed) setRainbowSpeed(lighting?.rainbow_speed ?? rainbowSpeed)
    if (!pendingKeys.color) setColor(toHexColor(lighting?.color || color))
    setManualScope(lighting?.manual_scope ?? manualScope)
    const served = lighting?.zones ?? []
    if (served.length) {
      setZoneLooks((current) =>
        Object.fromEntries(
          served.map((zone) => [
            zone.plant_id,
            unsavedZones[zone.plant_id] && current[zone.plant_id]
              ? current[zone.plant_id]
              : lookFrom(zone),
          ]),
        ),
      )
      if (!served.some((zone) => zone.plant_id === zoneId)) setZoneId(served[0].plant_id)
    }
  }

  const timers = useRef({})
  useEffect(() => {
    const pending = timers.current
    return () => Object.values(pending).forEach(clearTimeout)
  }, [])

  const post = async (path, body) => {
    try {
      const response = await fetch(`${API_BASE}${path}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      })
      if (!response.ok) {
        const data = await response.json().catch(() => ({}))
        setLightingError(data.error || `Request failed (HTTP ${response.status})`)
        return
      }
      setLightingError('')
    } catch (error) {
      setLightingError(`Could not reach the controller: ${error.message}`)
    }
  }

  // Keyed so a brightness drag and a color drag do not cancel each other.
  const postDebounced = (key, path, body) => {
    clearTimeout(timers.current[key])
    setPendingKeys((current) => ({ ...current, [key]: true }))
    timers.current[key] = setTimeout(async () => {
      delete timers.current[key]
      await post(path, body)
      if (!timers.current[key]) setPendingKeys((current) => ({ ...current, [key]: false }))
    }, APPLY_DEBOUNCE_MS)
  }

  const changeMode = (value) => {
    setLedMode(value)
    post('/lights/mode', { mode: BACKEND_MODE_BY_UI[value] || 'schedule' })
    if (value === 'manual') {
      const { r, g, b } = parseHexColor(color)
      post('/lights/color', { r, g, b })
    }
  }

  const zones = lighting?.zones ?? []
  const byZone = ledMode === 'manual' && manualScope === 'zones'

  const changeScope = (value) => {
    setManualScope(value)
    post('/lights/manual-scope', { scope: value })
  }

  const zoneLook = zoneLooks[zoneId] ?? { brightness: 75, color: '#ffffff' }

  // Shows the edit at once, and marks the zone unsaved until the planter has
  // it. Cleared only if no newer edit to the same zone is waiting behind it.
  const editZone = (field, value, body) => {
    const id = zoneId
    const key = `zone-${field}-${id}`
    setZoneLooks((current) => ({ ...current, [id]: { ...(current[id] ?? zoneLook), [field]: value } }))
    setUnsavedZones((current) => ({ ...current, [id]: true }))
    clearTimeout(timers.current[key])
    timers.current[key] = setTimeout(async () => {
      delete timers.current[key]
      await post(`/lights/zones/${id}`, body)
      const waiting = Object.keys(timers.current).some((name) => name.endsWith(`-${id}`))
      if (!waiting) setUnsavedZones((current) => ({ ...current, [id]: false }))
    }, APPLY_DEBOUNCE_MS)
  }

  const changeBrightness = (value) => {
    if (byZone) {
      editZone('brightness', value, { brightness: Number(value) })
      return
    }
    setBrightness(value)
    postDebounced('brightness', '/lights/brightness', { brightness: Number(value) })
  }

  const changeRainbowSpeed = (value) => {
    setRainbowSpeed(value)
    postDebounced('rainbowSpeed', '/lights/rainbow-speed', { rainbow_speed: Number(value) })
  }

  const changeColor = (value) => {
    if (byZone) {
      editZone('color', value, parseHexColor(value))
      return
    }
    setColor(value)
    postDebounced('color', '/lights/color', parseHexColor(value))
  }

  const snooze = async (hours) => {
    setQuietStatus('')
    try {
      const path = hours === 0 ? '/quiet/resume' : '/quiet/snooze'
      const response = await fetch(`${API_BASE}${path}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ hours }),
      })
      const data = await response.json().catch(() => ({}))
      if (!response.ok) {
        setQuietStatus(data.error || `Request failed (HTTP ${response.status})`)
        return
      }
      onRefresh?.()
    } catch (error) {
      setQuietStatus(`Could not reach the controller: ${error.message}`)
    }
  }

  useEffect(() => {
    let canceled = false
    async function loadDances() {
      try {
        const response = await fetch(`${API_BASE}/dances`)
        if (!response.ok || canceled) return
        const data = await response.json()
        setDances(data.dances || [])
      } catch {
        // No buttons rather than a broken panel.
      }
    }
    loadDances()
    return () => {
      canceled = true
    }
  }, [])

  const runDance = async (dance) => {
    setDancing(dance.name)
    setDanceStatus(`${dance.title}...`)
    try {
      const response = await fetch(`${API_BASE}/dances/run/${dance.name}`, { method: 'POST' })
      const data = await response.json().catch(() => ({}))
      setDanceStatus(
        data.ok ? `${dance.title} done.` : data.error || `Failed (HTTP ${response.status})`,
      )
      onRefresh?.()
    } catch (error) {
      setDanceStatus(`Failed: ${error.message}`)
    } finally {
      setDancing('')
    }
  }

  return (
    <>
      <section className="panel-section">
        <h2>Gantry</h2>

        <div className="position-readout">Position: {gantryPosition}</div>

        <div className="motion-grid">
          <button className="primary" disabled={!directionChecked} onClick={onHome}>
            Home Gantry
          </button>
        </div>

        {overview && !directionChecked && (
          <p className="field-hint warning">
            Test the motor direction on the Calibration tab first. Until then the
            arm won&apos;t home or move.
          </p>
        )}

        {boardDown && (
          <p className="field-hint warning">
            The motion board is not responding, so the gantry cannot be moved.
            Check the USB lead to the SKR.
          </p>
        )}

        {canHomeAndGo && !motionReady && (
          <p className="field-hint">
            {overview?.motor?.state === 'idle' ? 'Motor idle. ' : ''}
            The jog buttons need a home first. Moving to a pot or an end, or
            watering, homes by itself.
          </p>
        )}

        <div className="motion-grid two-up">
          <button disabled={!motionReady} onClick={() => onMove(-10)}>Move Left 10 mm</button>
          <button disabled={!motionReady} onClick={() => onMove(10)}>Move Right 10 mm</button>
        </div>

        <div className="motion-grid two-up">
          <button disabled={!motionReady} onClick={() => onMove(-50)}>Move Left 50 mm</button>
          <button disabled={!motionReady} onClick={() => onMove(50)}>Move Right 50 mm</button>
        </div>

        {/* The far end is resolved by the API from Klipper's axis_maximum, so
            this does not need to know how long the rail is. */}
        <div className="motion-grid two-up">
          <button disabled={!canHomeAndGo} onClick={() => onMoveToEnd('left')}>
            All the way left
          </button>
          <button disabled={!canHomeAndGo} onClick={() => onMoveToEnd('right')}>
            All the way right
          </button>
        </div>

        <div className="subsection">
          <h3>Dances</h3>
          <div className="plant-actions-grid">
            {dances.length ? (
              dances.map((dance) => (
                <button
                  key={dance.name}
                  title={dance.description}
                  className={dancing === dance.name ? 'working' : undefined}
                  disabled={Boolean(dancing)}
                  onClick={() => runDance(dance)}
                >
                  {dance.title}
                </button>
              ))
            ) : (
              <button disabled>No routines loaded</button>
            )}
          </div>
          {danceStatus && <p className="field-hint">{danceStatus}</p>}
          {!dances.length && <p className="field-hint warning">{WAITING_HINT}</p>}
        </div>

        <div className="subsection">
          <h3>Move to Plant</h3>
          <div className="plant-actions-grid">
            {plantList.length ? (
              plantList.map((plant) => (
                <button
                  key={plant.plant_id}
                  disabled={!canHomeAndGo}
                  onClick={() => onMoveToPlant(plant.plant_id)}
                >
                  {plant.name}
                </button>
              ))
            ) : (
              <button disabled>No plants loaded</button>
            )}
          </div>
          {!plantList.length && <p className="field-hint warning">{NO_PLANTS_HINT}</p>}
        </div>

        <div className="subsection">
          <h3>Water Plant</h3>
          <div className="plant-actions-grid">
            {plantList.length ? (
              plantList.map((plant) => (
                <button
                  key={plant.plant_id}
                  disabled={!canHomeAndGo || plant.enabled === false}
                  title={plant.enabled === false ? 'Turned off' : undefined}
                  onClick={() => onWaterPlant(plant.plant_id)}
                >
                  {plant.name}
                </button>
              ))
            ) : (
              <button disabled>No plants loaded</button>
            )}
          </div>
        </div>
      </section>

      <section className="panel-section">
        <h2>Lighting</h2>

        <div className="general-settings-form">
          <div className="field-row">
            <label>
              LED mode
              <select value={ledMode} onChange={(event) => changeMode(event.target.value)}>
                <option value="schedule">Zone Schedule</option>
                <option value="manual">Manual</option>
                <option value="rainbow">Rainbow</option>
                <option value="off">Off</option>
              </select>
            </label>
          </div>

          {/* In Zone Schedule each pot's stretch of strip runs in its own
              color, at the brightness in its plant profile, so one slider for
              the whole strip would do nothing there. */}
          {ledMode === 'schedule' && (
            <p className="field-hint">Each pot&apos;s color is set on its card.</p>
          )}

          {ledMode === 'manual' && (
            <div className="field-row">
              <label>
                Zones
                <select value={manualScope} onChange={(event) => changeScope(event.target.value)}>
                  <option value="all">All zones</option>
                  <option value="zones">Separate</option>
                </select>
              </label>
            </div>
          )}

          {byZone && (
            <div className="field-row">
              <label>
                Zone
                <select
                  value={zoneId}
                  disabled={zones.length === 0}
                  onChange={(event) => setZoneId(event.target.value)}
                >
                  {zones.length === 0 && <option value="">Waiting on the planter…</option>}
                  {zones.map((zone) => (
                    <option key={zone.plant_id} value={zone.plant_id}>
                      {zone.name}
                    </option>
                  ))}
                </select>
              </label>
              {zones.length === 0 && <p className="field-hint">{WAITING_HINT}</p>}
            </div>
          )}
          {ledMode !== 'off' && ledMode !== 'schedule' && (
            <div className="field-row">
              <label>
                Brightness
                <div className="slider-row">
                  <input
                    type="range"
                    min="0"
                    max="100"
                    value={byZone ? zoneLook.brightness : brightness}
                    disabled={byZone && !zoneId}
                    onChange={(event) => changeBrightness(Number(event.target.value))}
                  />
                  <span>{byZone ? zoneLook.brightness : brightness}%</span>
                </div>
              </label>
            </div>
          )}

          {ledMode === 'rainbow' && (
            <div className="field-row">
              <label>
                Rainbow speed
                <div className="slider-row">
                  <input
                    type="range"
                    min="0"
                    max="100"
                    value={rainbowSpeed}
                    onChange={(event) => changeRainbowSpeed(Number(event.target.value))}
                  />
                  <span>{describeCycle(rainbowSpeed)}</span>
                </div>
              </label>
            </div>
          )}

          {ledMode === 'manual' && (
            <div className="field-row">
              <label>
                LED color
                <input
                  type="color"
                  value={byZone ? zoneLook.color : color}
                  disabled={byZone && !zoneId}
                  onChange={(event) => changeColor(event.target.value)}
                />
              </label>
            </div>
          )}

          {lighting && lighting.ready === false && (
            <p className="field-hint warning">
              LED strip unreachable through the motion board
              {lighting.error ? `: ${lighting.error}` : ''}
            </p>
          )}
          {lightingError && <p className="field-hint warning">{lightingError}</p>}
        </div>
      </section>

      <section className="panel-section">
        <h2>Quiet</h2>

        <div className="general-settings-form">
          <div className="field-row">
            <div className="motion-grid">
              {[1, 2, 4].map((hours) => (
                <button key={hours} type="button" onClick={() => snooze(hours)}>
                  Snooze {hours}h
                </button>
              ))}
            </div>
            {quiet?.snooze_until && (
              <div className="motion-grid">
                <button type="button" className="primary" onClick={() => snooze(0)}>
                  Resume watering now
                </button>
              </div>
            )}
            {quiet?.suppressed_because && (
              <p className="field-hint">
                Automatic watering is held: {quiet.suppressed_because}. A plant
                that comes due waits rather than being skipped.
              </p>
            )}
            {quietStatus && <p className="field-hint warning">{quietStatus}</p>}
          </div>
        </div>
      </section>

    </>
  )
}
