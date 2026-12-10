import { useState } from 'react'
import { dismissUpdate, updateDismissed } from '../updateDismissal'

// A quiet line at the top of the Calibration tab when a newer version is
// ready. Not a warning: nothing is wrong, and the planter keeps watering on
// the version it has. The update itself is in Software, at the bottom.
export function UpdateNotice({ update, onDismiss }) {
  const [hidden, setHidden] = useState(false)
  const status = update.status
  const available = status?.available
  if (!available || hidden || update.installing || status.updating) return null
  if (updateDismissed(available)) return null

  const dismiss = () => {
    dismissUpdate(available)
    setHidden(true)
    onDismiss?.()
  }

  const goToUpdate = () => {
    document.getElementById('software-update')?.scrollIntoView({ behavior: 'smooth' })
  }

  return (
    <section className="update-notice" role="status">
      <p>
        Herman {available} is ready to install. You have {status.installed}.
      </p>
      <div className="update-notice-actions">
        <button type="button" onClick={goToUpdate}>
          See the update
        </button>
        <button type="button" className="link-button" onClick={dismiss}>
          Not now
        </button>
      </div>
    </section>
  )
}
