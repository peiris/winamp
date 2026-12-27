const screens = Array.from(document.querySelectorAll('.screens img'))
const themes = document.querySelector('.themes')
const previews = new Map()

function loadTheme(name) {
  if (!previews.has(name)) {
    const images = screens.map(screen => {
      const image = new Image()
      image.src = 'assets/screens/' + name + '-' + screen.dataset.view + '.webp'
      return image
    })
    previews.set(name, Promise.all(images.map(image => image.decode())).then(() => images))
  }
  return previews.get(name)
}

let current = 'modern'
async function changeTheme(input) {
  const name = input.value
  try {
    const images = await loadTheme(name)
    if (!input.checked) return
    screens.forEach((screen, i) => { screen.src = images[i].src })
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

// Browsers fade the hidden views out on an uncached load if the transition is always on.
document.querySelector('.views').addEventListener('change', event => {
  event.currentTarget.closest('.stage').classList.add('fade')
}, { once: true })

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
