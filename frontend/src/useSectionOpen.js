import { useState } from 'react'

// A panel's heading that opens and closes its body, for the library editors
// that are only needed now and then. Closed until opened, and the choice is
// remembered per browser like the chart's temperature unit: it is a display
// preference, not something to store on the Pi. localStorage can throw in a
// private window, so it never breaks the panel.
//
// The panel keeps its own state while closed: only its body leaves the page,
// so a half-filled form is still there when it is opened again.
export function useSectionOpen(key) {
  const storageKey = `greenthumb.open.${key}`
  const [open, setOpen] = useState(() => {
    try {
      return localStorage.getItem(storageKey) === '1'
    } catch {
      return false
    }
  })
  const toggle = () => {
    setOpen((current) => {
      const next = !current
      try {
        localStorage.setItem(storageKey, next ? '1' : '0')
      } catch {
        // Not remembered, but the panel still opens.
      }
      return next
    })
  }
  return [open, toggle]
}
