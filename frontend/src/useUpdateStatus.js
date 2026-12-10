import { useCallback, useEffect, useRef, useState } from 'react'
import { API_BASE } from './api'

// How often to look when nothing is happening: the Pi itself only checks once
// a day, so this just picks up that check without a reload.
const IDLE_POLL_MS = 15 * 60 * 1000
// While a check or an install runs.
const BUSY_POLL_MS = 3000

async function fetchStatus() {
  const response = await fetch(`${API_BASE}/system/update`)
  if (!response.ok) throw new Error(`HTTP ${response.status}`)
  return response.json()
}

async function post(path) {
  const response = await fetch(`${API_BASE}/system/update${path}`, { method: 'POST' })
  const data = await response.json().catch(() => ({}))
  if (!response.ok) {
    throw new Error(data.error || data.detail || `Request failed (HTTP ${response.status})`)
  }
  return data
}

// The update status, shared by the tab bar's dot, the note at the top of the
// Calibration tab and the Update section in Software. One fetch for all three.
//
// An install restarts the API, so for a while every request fails. That is
// expected: `restarting` says so, and once the API answers as the version it
// was updating to, the page reloads, because the web app it serves changed too.
export function useUpdateStatus() {
  const [status, setStatus] = useState(null)
  const [restarting, setRestarting] = useState(false)
  const [installing, setInstalling] = useState(null)
  // Bumped after every answer, which schedules the next look.
  const [polls, setPolls] = useState(0)
  const installingRef = useRef(null)
  // Whether this install has been seen running. Until its unit starts, the
  // status file still describes the last attempt, which may well have failed.
  const sawRunning = useRef(false)

  const accept = useCallback((data) => {
    setRestarting(false)
    setStatus(data)
    const target = installingRef.current
    if (!target) return
    // The new version is running: load the new web app with it.
    if (data.running === target) {
      window.location.reload()
      return
    }
    if (data.updating || data.state === 'running') sawRunning.current = true
    // Ended without getting there: stop waiting, and let the Update section
    // show what went wrong.
    if (sawRunning.current && !data.updating && ['failed', 'interrupted'].includes(data.state)) {
      installingRef.current = null
      sawRunning.current = false
      setInstalling(null)
    }
  }, [])

  const busy = Boolean(status?.checking || status?.updating || installing)

  useEffect(() => {
    let canceled = false
    const delay = polls === 0 ? 0 : busy ? BUSY_POLL_MS : IDLE_POLL_MS
    const timer = window.setTimeout(async () => {
      try {
        const data = await fetchStatus()
        if (!canceled) accept(data)
      } catch {
        // Only worth saying while an install is under way, when the API going
        // away is the update working rather than something broken.
        if (!canceled && installingRef.current) setRestarting(true)
      }
      if (!canceled) setPolls((n) => n + 1)
    }, delay)
    return () => {
      canceled = true
      window.clearTimeout(timer)
    }
  }, [polls, busy, accept])

  const check = useCallback(async () => {
    accept(await post('/check'))
  }, [accept])

  const install = useCallback(async () => {
    const data = await post('')
    installingRef.current = data.updating_to
    sawRunning.current = false
    setInstalling(data.updating_to)
  }, [])

  return { status, restarting, installing, check, install }
}
