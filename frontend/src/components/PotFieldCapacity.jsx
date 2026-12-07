import { useEffect, useState } from 'react'
import { API_BASE } from '../api'

const SAMPLE_SECONDS = 20

// This pot's own field capacity reading, over its soil profile's. Probes of
// the same kind still read a soaked pot of the same mix differently, so the
// soil profile's figure can sit off on this pot's probe. Typed in or measured
// with this pot's probe; cleared, the pot goes back to the soil profile's.
// Changing the pot's soil profile clears it on the planter's side.
export function PotFieldCapacity({ plant, soil, onSaved }) {
  const own = plant.own_field_capacity_raw
  const [typed, setTyped] = useState('')
  const [busy, setBusy] = useState('')
  const [note, setNote] = useState(null)
  const [deadline, setDeadline] = useState(null)
  const [remaining, setRemaining] = useState(0)

  // Against a wall-clock deadline, as on the Calibration tab: a background tab
  // throttles timers, and a plain decrement would come back wrong.
  useEffect(() => {
    if (!deadline) return undefined
    const id = setInterval(() => {
      setRemaining(Math.max(0, Math.ceil((deadline - Date.now()) / 1000)))
    }, 250)
    return () => clearInterval(id)
  }, [deadline])

  const post = async (path, body) => {
    const response = await fetch(`${API_BASE}/plants/${plant.plant_id}/${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    })
    const data = await response.json().catch(() => ({}))
    if (!response.ok) throw new Error(data.error || data.detail || `HTTP ${response.status}`)
    return data
  }

  const setRaw = async (raw) => {
    setBusy(raw === null ? 'clear' : 'set')
    setNote(null)
    try {
      await post('field-capacity', { raw })
      setTyped('')
      setNote({
        text:
          raw === null
            ? "Back on the soil profile's field capacity."
            : `This pot now reads against ${Math.round(raw)}.`,
      })
      await onSaved?.()
    } catch (error) {
      setNote({ text: `Not saved: ${error.message}`, warn: true })
    } finally {
      setBusy('')
    }
  }

  const measure = async () => {
    setBusy('measure')
    setNote(null)
    setRemaining(SAMPLE_SECONDS)
    setDeadline(Date.now() + SAMPLE_SECONDS * 1000)
    try {
      const data = await post('field-capacity/measure', { seconds: SAMPLE_SECONDS })
      setNote(
        data.written
          ? { text: `Measured ${data.value}. This pot now reads against it.` }
          : { text: `Not stored: ${data.reason}`, warn: true },
      )
      if (data.written) await onSaved?.()
    } catch (error) {
      setNote({ text: `Measuring failed: ${error.message}`, warn: true })
    } finally {
      setBusy('')
      setDeadline(null)
    }
  }

  const soilFigure = soil?.field_capacity_raw
  const typedNumber = Number(typed)
  const floor = plant.field_capacity_floor
  const typedOk =
    typed.trim() !== '' && Number.isFinite(typedNumber) && (floor == null || typedNumber >= floor)

  return (
    <div className="field-row">
      {own != null ? (
        <p className="field-hint">
          Field capacity for this pot: <strong>{own}</strong>
          {plant.field_capacity_measured_at
            ? `, measured ${plant.field_capacity_measured_at.slice(0, 10)}`
            : ', typed in'}
          . The soil profile&apos;s is {soilFigure ?? 'not set'}.
        </p>
      ) : (
        <p className="field-hint">
          Field capacity for this pot: the soil profile&apos;s
          {soilFigure != null ? <> (<strong>{soilFigure}</strong>)</> : ', which is not set'}.
          If this pot&apos;s probe reads its soaked soil differently, give it its own.
        </p>
      )}
      <div className="plant-actions-row">
        <div className="load-profile-row">
          <input
            type="number"
            inputMode="numeric"
            aria-label={`Field capacity reading for ${plant.name}`}
            placeholder={floor != null ? `${floor} or more` : 'Sensor reading'}
            value={typed}
            disabled={Boolean(busy)}
            onChange={(event) => setTyped(event.target.value)}
          />
          <button
            type="button"
            disabled={Boolean(busy) || !typedOk}
            onClick={() => setRaw(Math.round(typedNumber))}
          >
            {busy === 'set' ? 'Saving…' : 'Use for this pot'}
          </button>
        </div>
        <button
          type="button"
          className={busy === 'measure' ? 'working' : undefined}
          disabled={Boolean(busy)}
          onClick={measure}
        >
          {busy === 'measure'
            ? remaining > 0 ? `Sampling… ${remaining}s` : 'Finishing…'
            : own != null ? 'Measure again' : 'Measure in this pot'}
        </button>
        {own != null && (
          <button type="button" disabled={Boolean(busy)} onClick={() => setRaw(null)}>
            {busy === 'clear' ? 'Saving…' : "Use soil profile's"}
          </button>
        )}
      </div>
      {busy === 'measure' && (
        <p className="field-hint">
          Reading this pot&apos;s probe for {SAMPLE_SECONDS} seconds. The pot should
          be soaked through and drained for a day. Watering is blocked meanwhile.
        </p>
      )}
      {note && <p className={note.warn ? 'field-hint warning' : 'field-hint'}>{note.text}</p>}
    </div>
  )
}
