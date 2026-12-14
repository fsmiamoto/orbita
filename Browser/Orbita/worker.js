// One extension, two independent native channels. A missing player or a
// closed home tab must never disconnect the other widget.
function channel(name, onCommand, onReconnect, onDisconnect) {
  let host, retry
  let backoff = 1000
  return {
    send(state) {
      if (retry) return
      if (!host) {
        const port = chrome.runtime.connectNative(name)
        host = port
        port.onMessage.addListener(command => {
          if (host === port) onCommand(command)
        })
        port.onDisconnect.addListener(() => {
          void chrome.runtime.lastError
          if (host !== port) return
          host = null
          onDisconnect?.()
          retry = setTimeout(() => {
            retry = null
            onReconnect()
          }, backoff)
          backoff = Math.min(backoff * 2, 20000)
        })
      }
      host.postMessage(state)
    },
    close() {
      clearTimeout(retry)
      retry = null
      const port = host
      host = null
      port?.disconnect()
      backoff = 1000
    }
  }
}

// Prefer the most recently started player. Paused tabs remain controllable.
const players = new Map()
let player
const refresh = () => player?.postMessage({ action: 'refresh' })
const music = channel('app.orbita.youtube_music', command => {
  if (player && command?.token === players.get(player).token) player.postMessage(command)
}, refresh)

function updatePlayer(port, state) {
  const previous = players.get(port)
  if (!state.current) players.delete(port)
  else {
    if (state.playing && !previous?.playing) players.delete(port)
    players.set(port, state)
  }

  const ranked = Array.from(players.keys()).reverse()
  const next = ranked.find(p => players.get(p).playing) ?? ranked[0]
  if (next === player && port !== player) return
  player = next
  if (!player) return music.close()
  if (player !== port) return refresh()
  music.send(state)
}

// Only a page displaying Your Bots contributes. Keep the most recently
// focused home when the user switches to another tab.
const homes = new Map()
let home
let devinEnabled = false

function setDevinEnabled(enabled) {
  devinEnabled = enabled
  for (const [port, state] of homes) {
    if (!enabled) state.bots = null
    port.postMessage({ enabled })
  }
}

async function openBot(id) {
  if (typeof id !== 'string' || !/^[0-9a-f]{32}$/.test(id)) return
  if (!homes.get(home)?.bots?.some(bot => bot.id === id)) return
  const windowId = home.sender.tab.windowId
  const url = 'https://app.devin.ai/bots/' + id
  const tab = await chrome.tabs.create({ url, windowId, active: true })
  await chrome.windows.update(tab.windowId, { focused: true })
}

const devin = channel('app.orbita.devin', command => {
  if (typeof command?.enabled === 'boolean') return setDevinEnabled(command.enabled)
  openBot(command?.open).catch(() => {}) // The window may have closed.
}, publishHome, () => setDevinEnabled(false))

function publishHome() {
  if (home) devin.send(homes.get(home))
  else {
    devinEnabled = false
    devin.close()
  }
}

chrome.runtime.onConnect.addListener(port => {
  const sender = port.sender
  if (sender.frameId !== 0 || !sender.tab) return
  if (sender.origin === 'https://music.youtube.com') {
    port.onMessage.addListener(state => updatePlayer(port, state))
    port.onDisconnect.addListener(() => updatePlayer(port, { current: null }))
    return
  }
  if (sender.origin !== 'https://app.devin.ai') return
  port.onMessage.addListener(({ bots, foreground }) => {
    if (!homes.has(port) && devinEnabled) port.postMessage({ enabled: true })
    if (foreground) homes.delete(port)
    homes.set(port, { bots: devinEnabled && Array.isArray(bots) ? bots : null })
    if (!home || foreground) home = port
    if (port === home) publishHome()
  })
  port.onDisconnect.addListener(() => {
    homes.delete(port)
    if (port !== home) return
    home = Array.from(homes.keys()).at(-1)
    publishHome()
  })
})
