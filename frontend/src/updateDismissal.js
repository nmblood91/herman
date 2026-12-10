const DISMISSED_KEY = 'herman.update.dismissed'

// Whether the owner has already said "Not now" to this version. Per version,
// so the next release asks once more.
export function updateDismissed(version) {
  try {
    return window.localStorage.getItem(DISMISSED_KEY) === version
  } catch {
    return false
  }
}

export function dismissUpdate(version) {
  try {
    window.localStorage.setItem(DISMISSED_KEY, version)
  } catch {
    // Private browsing: it hides for this visit only.
  }
}
