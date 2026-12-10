import { useState } from 'react'
import { formatDateTime, useClock24h } from '../time'
import { useHoldToConfirm } from '../useHoldToConfirm'
import { HoldLabel } from './HoldRing'

// The same hold as Shutdown: an update stops the planter for a minute or two,
// which a stray tap should not do.
const UPDATE_HOLD_MS = 3000

// Checking for and installing a newer version, inside the Software panel. The
// Pi looks once a day by itself; Check looks now. Installing is always a
// choice made here, never automatic.
export function UpdateSection({ update }) {
  const hour24 = useClock24h()
  const [message, setMessage] = useState('')
  const [checking, setChecking] = useState(false)
  const { status, restarting, installing } = update

  const run = async (action) => {
    setMessage('')
    try {
      await action()
    } catch (error) {
      setMessage(error.message)
    }
  }

  const checkNow = async () => {
    setChecking(true)
    await run(update.check)
    setChecking(false)
  }

  const hold = useHoldToConfirm(UPDATE_HOLD_MS, () => run(update.install))

  if (!status) return null
  if (!status.supported) {
    return (
      <div className="field-row" id="software-update">
        <p className="field-hint">{status.detail}</p>
      </div>
    )
  }

  const busy = Boolean(installing || status.updating)
  const looking = checking || status.checking

  let line
  if (busy) {
    line = restarting
      ? 'Installed. Herman is restarting; this page reloads by itself in a minute or two.'
      : `Updating to ${installing || status.available || 'the new version'}. ` +
        'Herman pauses watering while it installs, then restarts. Leave this page open.'
  } else if (looking) {
    line = 'Looking for updates…'
  } else if (status.available) {
    line = `Herman ${status.available} is ready to install. You have ${status.installed}.`
  } else if (status.check_failed) {
    line = 'Could not reach the update server. Herman keeps working on the version it has.'
  } else if (status.checked_at) {
    line = `Up to date (${status.installed}). Last checked ${formatDateTime(status.checked_at, hour24)}.`
  } else {
    line = `Version ${status.installed}. Not checked for updates yet.`
  }

  const failed = !busy && ['failed', 'interrupted'].includes(status.state)

  return (
    <div className="field-row update-section" id="software-update">
      <h3>Update</h3>
      <p className="field-hint">{line}</p>
      {failed && (
        <p className="field-hint warning">
          {status.state === 'interrupted'
            ? 'The last update stopped before it finished, perhaps from a power cut. '
            : 'The last update did not install. '}
          Herman is still on {status.installed} and keeps watering. Try again, or send the details
          below with a support request.
        </p>
      )}
      {failed && status.log_tail?.length > 0 && (
        <details className="update-log">
          <summary>Details</summary>
          <pre>{status.log_tail.join('\n')}</pre>
        </details>
      )}
      <div className="motion-grid two-up">
        <button type="button" onClick={checkNow} disabled={busy || looking}>
          {looking ? 'Checking…' : 'Check for updates'}
        </button>
        {status.available && (
          <button
            type="button"
            className={hold.progress > 0 ? 'hold-delete holding' : 'hold-delete'}
            disabled={busy || looking}
            {...hold.handlers}
          >
            <HoldLabel
              progress={hold.progress}
              idle={busy ? 'Updating…' : 'Hold to update'}
              busy="Updating…"
            />
          </button>
        )}
      </div>
      {message && <p className="field-hint warning">{message}</p>}
    </div>
  )
}
