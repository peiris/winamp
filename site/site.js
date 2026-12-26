const shots = Array.from(document.querySelectorAll('.shot'))
const themes = document.querySelector('.themes')
const gallery = document.getElementById('screens')
const views = Array.from(gallery.querySelectorAll('[data-panel]'))
const frame = gallery.querySelector('.screen-frame')

// Decode all three native captures before replacing a theme, even on rapid key repeats.
const previews = new Map()
function loadTheme(name) {
  if (!previews.has(name)) {
    const screens = shots.map(button => {
      const screen = button.querySelector('img').cloneNode()
      screen.src = 'assets/screens/' + name + '-' + button.dataset.view + '.webp'
      return screen
    })
    previews.set(name, Promise.all(screens.map(image => image.decode())).then(() => screens))
  }
  return previews.get(name)
}

let current = 'modern'
async function changeTheme(input) {
  const name = input.value
  try {
    const screens = await loadTheme(name)
    if (!input.checked) return
    shots.forEach((button, i) => button.replaceChildren(screens[i]))
    current = name
  } catch {
    previews.delete(name)
    if (input.checked) {
      themes.querySelector('[value="' + current + '"]').checked = true
      document.querySelector('[role="status"]').textContent = 'The theme could not load. Please try again.'
    }
  }
}
themes.addEventListener('change', event => changeTheme(event.target))

// README theme links can open a specific preview. Only accept existing options.
const requestedTheme = new URLSearchParams(location.search).get('theme')
const selectedTheme = Array.from(themes.elements).find(input => input.value === requestedTheme)
if (selectedTheme) {
  selectedTheme.checked = true
  changeTheme(selectedTheme)
}
window.addEventListener('pageshow', event => {
  if (selectedTheme && !event.persisted) return
  const input = themes.querySelector(':checked')
  if (input.value !== current) changeTheme(input)
})

function showView(selected) {
  const image = shots.find(shot => shot.dataset.view === selected).querySelector('img').cloneNode()
  image.className = selected
  frame.replaceChildren(image)
  for (const view of views) view.setAttribute('aria-pressed', view.dataset.panel === selected)
}
for (const shot of shots) {
  shot.addEventListener('click', () => {
    showView(shot.dataset.view)
    gallery.showModal()
  })
}
for (const view of views) view.addEventListener('click', () => showView(view.dataset.panel))
gallery.addEventListener('keydown', event => {
  if (!['ArrowLeft', 'ArrowRight'].includes(event.key)) return
  event.preventDefault()
  const index = views.findIndex(button => button.getAttribute('aria-pressed') === 'true')
  const step = event.key === 'ArrowLeft' ? -1 : 1
  const next = views[(index + step + views.length) % views.length]
  showView(next.dataset.panel)
  next.focus()
})

gallery.addEventListener('click', event => {
  if (event.target !== gallery) return
  const rect = gallery.getBoundingClientRect()
  if (event.clientX < rect.left || event.clientX > rect.right ||
      event.clientY < rect.top || event.clientY > rect.bottom) gallery.close()
})
