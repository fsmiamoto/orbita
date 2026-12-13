// Keep a single native connection, even with multiple YouTube Music tabs.
// Prefer the most recently started player. Paused tabs remain controllable.
const players = new Map()
let target, host, retry
let backoff = 1000

function connect() {
  if (host || retry || !target) return
  const port = chrome.runtime.connectNative('app.orbita.youtube_music')
  host = port
  port.onMessage.addListener(command => {
    if (command?.token === players.get(target)?.token && target) target.postMessage(command)
  })
  port.onDisconnect.addListener(() => {
    void chrome.runtime.lastError
    if (host !== port) return
    host = null
    if (!target) return
    retry = setTimeout(() => {
      retry = null
      connect()
      target?.postMessage({ action: 'refresh' })
    }, backoff)
    backoff = Math.min(backoff * 2, 20000)
  })
}

function update(port, state) {
  const previous = players.get(port)
  if (!state.current) players.delete(port)
  else if (!previous || (!previous.playing && state.playing)) {
    players.delete(port)
    players.set(port, state)
  } else players.set(port, state)

  const ranked = Array.from(players.keys()).reverse()
  const next = ranked.find(p => players.get(p).playing) ?? ranked[0]
  if (next === target && port !== target) return
  target = next
  if (!target) {
    clearTimeout(retry)
    retry = null
    host?.postMessage({ current: null })
    host?.disconnect()
    host = null
    backoff = 1000
    return
  }
  // If the active tab closed, request a fresh position from the next one.
  if (target !== port) return target.postMessage({ action: 'refresh' })
  connect()
  host?.postMessage(state)
}

chrome.runtime.onConnect.addListener(port => {
  if (port.sender.origin !== 'https://music.youtube.com' || port.sender.frameId !== 0) return
  port.onMessage.addListener(state => update(port, state))
  port.onDisconnect.addListener(() => update(port, { current: null }))
})
