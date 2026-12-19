// Run with Playwright and its Chromium installed: node --test Browser/test.cjs
// No account, browser profile, native host or network access needed.
const { test } = require('node:test')
const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')
const { join } = require('node:path')
const { runInNewContext } = require('node:vm')
const id = 'a'.repeat(32)
const other = 'b'.repeat(32)

test('only visible unread cards under Your Bots are published', async t => {
  const browser = await require('playwright').chromium.launch()
  t.after(() => browser.close())
  const page = await browser.newPage()
  await page.route('**/*', route => route.fulfill({ contentType: 'text/html', body: `
    <h2>Other bots</h2>
    <a href="/bots/${other}">Outside <img alt="Unread"></a>
    <section>
      <div><h2>Your Bots</h2><a href="/bots">View all</a></div>
      <div id="list">
        <div><a href="/bots/${id}"><div>Alpha</div><div>Check this</div></a>
          <img alt="Unread"></div>
        <a href="/bots/${other}"><span><span>Beta</span><span>Review this</span></span>
          <svg width="10" height="10"><title>Unread</title></svg></a>
        <a href="/bots/${'c'.repeat(32)}">Gamma <img aria-label="Unread"></a>
        <a href="/bots/${'d'.repeat(32)}">Read <img hidden alt="Unread"></a>
        <a hidden href="/bots/${'e'.repeat(32)}">Hidden <img alt="Unread"></a>
        <a href="/bots/invalid">Invalid <img alt="Unread"></a>
        <a href="https://example.org/bots/${'f'.repeat(32)}">External <img alt="Unread"></a>
      </div>
    </section>
    <a href="/bots/${'0'.repeat(32)}">Outside <img alt="Unread"></a>
  ` }))
  await page.goto('https://app.devin.ai/org/example')
  await page.evaluate(() => {
    window.messages = []
    window.cardReads = 0
    const link = document.querySelector('#list a')
    const get = Object.getOwnPropertyDescriptor(HTMLElement.prototype, 'innerText').get
    Object.defineProperty(link, 'innerText', {
      get() { window.cardReads++; return get.call(this) }
    })
    window.chrome ??= {}
    window.chrome.runtime = {
      id: 'fixture',
      connect: () => ({
        onMessage: { addListener(fn) { window.command = fn } },
        onDisconnect: { addListener() {} },
        postMessage: ({ bots }) => messages.push(bots),
        disconnect: () => messages.push('disconnected')
      })
    }
  })
  await page.addScriptTag({ path: join(__dirname, 'Orbita', 'bots.js') })
  assert.deepEqual(await page.evaluate(() => [messages, cardReads]), [[null], 0])
  await page.evaluate(() => command({ enabled: true }))
  await page.waitForFunction(() => messages.at(-1)?.length === 3)
  assert.deepEqual(await page.evaluate(() => messages.at(-1)), [
    { id, name: 'Alpha', preview: 'Check this' },
    { id: other, name: 'Beta', preview: 'Review this' },
    { id: 'c'.repeat(32), name: 'Gamma', preview: '' }
  ])
  const count = await page.evaluate(() => {
    command({ enabled: false })
    return cardReads
  })
  await page.waitForFunction(() => messages.at(-1) === null)
  assert.equal(await page.evaluate(() => cardReads), count)
  await page.evaluate(() => command({ enabled: true }))
  await page.waitForFunction(() => messages.at(-1)?.length === 3)
  await page.evaluate(() => {
    document.querySelector('#list').innerHTML = Array.from({length: 35}, (_, i) =>
      `<a href="/bots/${String(i).padStart(32,'0')}"><div>${'🌙'.repeat(81)}</div><div>${'⭐'.repeat(201)}</div><img alt="Unread"></a>`
    ).join('')
  })
  await page.waitForFunction(() => messages.at(-1)?.length === 32)
  assert.deepEqual(await page.evaluate(() => messages.at(-1)[0]), {
    id: '0'.repeat(32), name: '🌙'.repeat(80), preview: '⭐'.repeat(200)
  })
  await page.evaluate(() => document.querySelector('#list').replaceChildren())
  await page.waitForFunction(() => messages.at(-1)?.length === 0)
  await page.evaluate(() => history.pushState({}, '', '/bots/' + 'a'.repeat(32)))
  await page.waitForFunction(() => messages.at(-1) === 'disconnected')
  await page.evaluate(() => history.pushState({}, '', '/'))
  await page.waitForFunction(() => messages.at(-1) === null)
  await page.evaluate(() => command({ enabled: true }))
  await page.waitForFunction(() => messages.at(-1)?.length === 0)
  await page.evaluate(() => document.querySelector('section').remove())
  await page.waitForFunction(() => messages.at(-1) === 'disconnected')
})

test('one native connection, foreground priority and scoped open commands', async () => {
  const signal = () => ({ addListener(fn) { this.fire = fn } })
  const runtime = { onConnect: signal() }
  const calls = []
  const native = {
    onMessage: signal(), onDisconnect: signal(),
    postMessage: snapshot => calls.push(snapshot.bots === null ? null : snapshot.bots[0]?.id),
    disconnect: () => calls.push('closed')
  }
  runtime.connectNative = name => { calls.push(name); return native }
  const chrome = {
    runtime,
    tabs: { create: async ({url, windowId}) => { calls.push(url); return {windowId} } },
    windows: { update: (id, {focused}) => { if (focused) calls.push(id) } }
  }
  runInNewContext(readFileSync(join(__dirname, 'Orbita', 'worker.js'), 'utf8'), { chrome, setTimeout, clearTimeout })
  function home(windowId) {
    const sender = { origin: 'https://app.devin.ai', frameId: 0, tab: { windowId } }
    const port = {
      sender, onMessage: signal(), onDisconnect: signal(),
      postMessage({ enabled }) { this.enabled = enabled }
    }
    runtime.onConnect.fire(port)
    return port
  }
  const a = home(1), b = home(2)
  a.onMessage.fire({ bots: null, foreground: true })
  native.onMessage.fire({ enabled: true })
  assert.equal(a.enabled, true)
  a.onMessage.fire({ bots: [{id}], foreground: true })
  b.onMessage.fire({ bots: null, foreground: false })
  assert.equal(b.enabled, true)
  b.onMessage.fire({ bots: [{id: other}], foreground: true })
  native.onMessage.fire({open: id})
  native.onMessage.fire({open: '../../invalid'})
  native.onMessage.fire({open: other})
  await new Promise(resolve => setImmediate(resolve))
  b.onDisconnect.fire()
  a.onMessage.fire({bots: []})
  native.onMessage.fire({open: id})
  a.onDisconnect.fire()
  assert.deepEqual(calls, [
    'app.orbita.devin', null, id, other, 'https://app.devin.ai/bots/' + other, 2, id, undefined, 'closed'
  ])
})

test('Devin and music keep separate connections and route only matching commands', () => {
  const signal = () => ({ addListener(fn) { this.fire = fn } })
  const hosts = new Map()
  const runtime = {
    onConnect: signal(),
    connectNative(name) {
      const host = {
        onMessage: signal(), onDisconnect: signal(),
        postMessage(data) { this.state = data },
        disconnect() { hosts.delete(name) }
      }
      hosts.set(name, host)
      return host
    }
  }
  const commands = []
  function page(origin, frameId = 0) {
    const port = {
      sender: { origin, frameId, tab: { windowId: 1 } },
      onMessage: signal(), onDisconnect: signal(),
      postMessage: command => commands.push(command)
    }
    runtime.onConnect.fire(port)
    return port
  }
  const script = readFileSync(join(__dirname, 'Orbita', 'worker.js'), 'utf8')
  let retry
  runInNewContext(script, { chrome: { runtime }, setTimeout: fn => { retry = fn; return 1 }, clearTimeout })
  assert.equal(page('https://app.devin.ai.example.org').onMessage.fire, undefined)
  assert.equal(page('https://music.youtube.com', 1).onMessage.fire, undefined)
  const home = page('https://app.devin.ai')
  const player = page('https://music.youtube.com')
  const song = { token: 'now', current: { title: 'Track' }, playing: true }
  home.onMessage.fire({ bots: [{id}], foreground: true })
  player.onMessage.fire(song)
  const music = hosts.get('app.orbita.youtube_music')
  const devin = hosts.get('app.orbita.devin')
  assert.equal(devin.state.bots, null)
  devin.onMessage.fire({ enabled: false })
  assert.equal(commands.shift().enabled, false)
  devin.onMessage.fire({ enabled: true })
  assert.equal(commands.shift().enabled, true)
  home.onMessage.fire({ bots: [{id}], foreground: true })
  assert.equal(devin.state.bots[0].id, id)
  assert.equal(music.state, song)
  const seek = { token: 'now', action: 'seek', value: 5 }
  devin.onMessage.fire(seek)
  music.onMessage.fire({ ...seek, token: 'old' })
  music.onMessage.fire(seek)
  assert.deepEqual(commands, [seek])
  devin.onDisconnect.fire()
  assert.equal(commands.pop().enabled, false)
  retry()
  const replacement = hosts.get('app.orbita.devin')
  assert.equal(replacement.state.bots, null)
  replacement.onMessage.fire({ enabled: true })
  assert.equal(commands.pop().enabled, true)
  home.onMessage.fire({ bots: [{id}], foreground: true })
  assert.equal(replacement.state.bots[0].id, id)
  home.onDisconnect.fire()
  assert.equal(hosts.size, 1)
  assert.equal(hosts.get('app.orbita.youtube_music'), music)
  player.onDisconnect.fire()
  assert.equal(hosts.size, 0)
})

test('YouTube Music publishes and selects up to twelve upcoming tracks', () => {
  const messages = []
  let sendCommand, selectedRow
  const rows = Array.from({ length: 17 }, (_, index) => ({
    hasAttribute: name => name === 'selected' && index === 0,
    querySelector(selector) {
      if (selector === 'img') return { src: `https://i.ytimg.com/vi/${index}/hqdefault.jpg` }
      if (selector === '.song-title') return { textContent: `Queue ${index}` }
      if (selector === '.byline') return { textContent: `Artist ${index}` }
      if (selector === '#play-button') return { click: () => { selectedRow = index } }
      return null
    }
  }))
  const video = {
    currentSrc: 'https://example.test/current', paused: false, ended: false,
    currentTime: 3, duration: 100, closest: () => null
  }
  const playerBar = { querySelector: () => null }
  const document = {
    querySelector(selector) {
      if (selector === 'ytmusic-player-bar, ytmusic-miniplayer') return playerBar
      if (selector === 'video.html5-main-video') return video
      if (selector === 'ytmusic-player-queue') return {}
      return null
    },
    querySelectorAll: () => rows,
    addEventListener() {}
  }
  const port = {
    onMessage: { addListener: fn => { sendCommand = fn } },
    onDisconnect: { addListener() {} },
    postMessage: state => messages.push(state)
  }
  runInNewContext(readFileSync(join(__dirname, 'Orbita', 'player.js'), 'utf8'), {
    document, chrome: { runtime: { id: 'fixture', connect: () => port } },
    crypto: { randomUUID: () => 'queue-token' },
    MutationObserver: class { disconnect() {} observe() {} },
    setTimeout, clearTimeout
  })
  const state = messages.at(-1)
  assert.equal(state.queue.length, 12)
  assert.equal(state.queue[0].title, 'Queue 1')
  assert.equal(state.queue.at(-1).title, 'Queue 12')
  sendCommand({ action: 'select', token: 'stale', value: 11 })
  sendCommand({ action: 'select', token: state.token, value: 12 })
  sendCommand({ action: 'select', token: state.token, value: -1 })
  assert.equal(selectedRow, undefined)
  sendCommand({ action: 'select', token: state.token, value: 11 })
  assert.equal(selectedRow, 12)
})
