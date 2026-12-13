const headings = 'h1,h2,h3,h4,h5,h6,[role="heading"]'
const botURL = /^https:\/\/app\.devin\.ai\/bots\/([a-f0-9]{32})$/
const visible = el => !el.closest('[hidden],[aria-hidden="true"]') &&
  el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })

function unread(link, section) {
  // A badge may be inside the link or positioned beside it. Never borrow
  // one from a container shared with another card.
  let card = link
  while (card.parentElement !== section &&
         card.parentElement.querySelectorAll('a[href]').length === 1) {
    card = card.parentElement
  }
  for (const el of card.querySelectorAll('[alt="Unread" i],[aria-label="Unread" i],svg title')) {
    if (el.localName === 'title') {
      if (/^unread$/i.test(el.textContent.trim()) && visible(el.closest('svg'))) return true
    } else if (visible(el)) return true
  }
  return false
}

function text(value, limit) {
  return Array.from(value.trim().replace(/\s+/g, ' ').toWellFormed()).slice(0, limit).join('')
}

function describe(link) {
  // The title and last message are normally separate rendered lines. Inline
  // spans need a fallback when innerText concatenates both without a break.
  let lines = link.innerText.split('\n').map(s => s.trim()).filter(Boolean)
  if (lines.length === 1) {
    let row = link
    while (row.children.length) {
      const parts = Array.from(row.children).filter(el => visible(el) && el.innerText?.trim())
      if (parts.length !== 1 || parts[0].innerText.trim() !== lines[0]) {
        if (parts.length > 1) lines = parts.map(el => el.innerText.trim())
        break
      }
      row = parts[0]
    }
  }
  const [name = '', ...preview] = lines
  return { name: text(name, 80), preview: text(preview.join(' '), 200) }
}

function homeTitle() {
  if (!/^\/(?:org\/[^/]+\/?)?$/.test(location.pathname)) return null
  return Array.from(document.querySelectorAll(headings))
    .find(h => !h.closest('a') && visible(h) && h.innerText?.trim() === 'Your Bots')
}

function read(title) {
  const bots = []
  // Find the smallest container with both the heading and its list. Stop
  // before the next section, ignoring headings inside bot links.
  for (let section = title.parentElement; section; section = section.parentElement) {
    let found = false
    for (const el of section.querySelectorAll(headings + ',a[href]')) {
      if (!(title.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING)) continue
      if (el.localName !== 'a') {
        if (!el.closest('a') && visible(el)) return bots
        continue
      }
      const id = botURL.exec(el.href)?.[1]
      if (!id || !visible(el)) continue
      found = true
      if (!unread(el, section) || bots.some(bot => bot.id === id)) continue
      const { name, preview } = describe(el)
      if (name) bots.push({ id, name, preview })
      if (bots.length === 32) return bots
    }
    if (found || section.matches('section,[role="region"]')) break
  }
  return bots
}

let port, previous, pending, retry
let enabled = false
function publish() {
  pending = null
  const title = homeTitle()
  if (!title) {
    port?.disconnect()
    enabled = false
    port = previous = null
    return
  }
  if (!chrome.runtime.id || retry) return
  if (!port) {
    port = chrome.runtime.connect()
    port.onMessage.addListener(command => {
      enabled = command?.enabled === true
      if (!enabled) previous = null
      schedule()
    })
    port.onDisconnect.addListener(() => {
      void chrome.runtime.lastError
      enabled = false
      port = previous = null
      if (chrome.runtime.id) retry = setTimeout(() => {
        retry = null
        schedule()
      }, 1000)
    })
  }
  const bots = enabled ? read(title) : null
  const state = { bots, foreground: document.visibilityState === 'visible' && document.hasFocus() }
  const signature = JSON.stringify(state)
  if (signature !== previous) port.postMessage(state)
  previous = signature
}

function schedule() {
  if (!pending) pending = setTimeout(publish, 150)
}

const observer = new MutationObserver(schedule)
observer.observe(document, {
  childList: true, subtree: true, characterData: true,
  attributeFilter: ['href', 'alt', 'aria-label', 'hidden', 'aria-hidden', 'class', 'style', 'role']
})
window.navigation?.addEventListener('currententrychange', schedule)
for (const event of ['focus', 'blur', 'pageshow', 'visibilitychange']) {
  window.addEventListener(event, schedule)
}
publish()
