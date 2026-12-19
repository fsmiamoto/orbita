const player = () => document.querySelector('ytmusic-player-bar, ytmusic-miniplayer')
const video = () => document.querySelector('video.html5-main-video')
const like = () => player()?.querySelector(
  '.like-button-wrapper button[aria-pressed], like-button-view-model button[aria-pressed]'
)

function track(row) {
  const src = row.querySelector('img')?.src
  return {
    title: row.querySelector('.song-title')?.textContent.trim() ?? '',
    artist: row.querySelector('.byline')?.textContent.trim() ?? '',
    artwork: src?.startsWith('https://') ? src : ''
  }
}

// Keep queue messages and thumbnail downloads bounded.
const queueLimit = 12

// A command belongs to exactly one document, track and upcoming queue.
// Read again before accepting a click, even if a DOM update hasn't flushed yet.
let identity, token
function read() {
  const media = video()
  const rows = [...document.querySelectorAll('ytmusic-player-queue-item')]
  const index = rows.findIndex(row => row.hasAttribute('selected'))
  const current = index >= 0 && track(rows[index])
  if (!media || !current?.title || media.closest('.ad-showing')) {
    identity = null
    return { state: { current: null } }
  }

  const upcoming = rows.slice(index + 1, index + 1 + queueLimit)
  const queue = upcoming.map(track)
  const key = JSON.stringify([media.currentSrc, index, current, queue])
  if (key !== identity) {
    identity = key
    token = crypto.randomUUID()
  }
  const pressed = like()?.getAttribute('aria-pressed')
  const liked = document.querySelector('#sign-in-button') || !['true', 'false'].includes(pressed)
    ? null : pressed === 'true'
  return {
    upcoming, media,
    state: {
      token, current, queue, liked, playing: !media.paused && !media.ended,
      elapsed: media.currentTime, duration: Number.isFinite(media.duration) ? media.duration : 0
    }
  }
}

let port, lastState, pending, reconnect
let backoff = 1000
function publish(force = false) {
  clearTimeout(pending)
  const { state } = read()
  // Swift advances the playhead locally. Send position only on media events.
  const signature = JSON.stringify([state.token, state.liked, state.playing, state.duration])
  if (!force && signature === lastState) return
  if (!port && !reconnect && state.current && chrome.runtime.id) {
    port = chrome.runtime.connect()
    port.onMessage.addListener(command)
    port.onDisconnect.addListener(() => {
      void chrome.runtime.lastError
      port = null
      if (!chrome.runtime.id) return
      reconnect = setTimeout(() => {
        reconnect = null
        publish(true)
      }, backoff)
      backoff = Math.min(20000, backoff * 2)
    })
  }
  if (port) {
    port.postMessage(state)
    lastState = signature
  }
}

function command({ action, token, value }) {
  backoff = 1000
  if (action === 'refresh') return publish(true)
  const { state, media, upcoming } = read()
  if (!state.current || state.token !== token) return publish(true)
  switch (action) {
    case 'toggle':
      player()?.querySelector('.play-pause-button button')?.click()
      break
    case 'previous':
    case 'next':
      player()?.querySelector(`.${action}-button button`)?.click()
      break
    case 'like':
      if (state.liked !== null) like()?.click()
      break
    case 'seek':
      if (Number.isFinite(value) && value >= 0 && value <= state.duration) media.currentTime = value
      break
    case 'select':
      if (Number.isInteger(value)) upcoming[value]?.querySelector('#play-button')?.click()
      break
  }
}

function schedule() {
  clearTimeout(pending)
  pending = setTimeout(() => publish(), 40)
}

const observer = new MutationObserver(schedule)
function bind() {
  observer.disconnect()
  const queue = document.querySelector('ytmusic-player-queue')
  if (queue) observer.observe(queue, {
    subtree: true, childList: true, characterData: true, attributeFilter: ['selected', 'src']
  })
  const bar = player()
  if (bar) observer.observe(bar, { subtree: true, attributeFilter: ['aria-pressed'] })
  const movie = video()?.closest('#movie_player')
  if (movie) observer.observe(movie, { attributeFilter: ['class'] })
  publish(true)
}

for (const event of ['playing', 'pause', 'ended', 'seeked', 'durationchange', 'loadedmetadata']) {
  document.addEventListener(event, e => {
    if (e.target === video()) bind()
  }, true)
}
document.addEventListener('yt-navigate-finish', bind)
bind()
