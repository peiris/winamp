// Use the system font when the LCD sheet lacks a character.
function useMatrix(value) {
  return /^[\x20-\x7eÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝŠŽČ–—−’‘•]*$/i.test(value)
    && !/[\\^`{}]/.test(value)
}

function displayLine(name, value, windowName = 'player') {
  const lcd = useMatrix(value)
  const alternate = name === 'title' ? 'text.songAlt' : name + 'Alt'
  part(name, windowName).opacity(lcd ? 1 : 0)
  part(alternate, windowName).opacity(lcd ? 0 : 1)
}

function updateDisplay() {
  displayLine('text.artist', player.artist)
  displayLine('text.song', player.title)
  displayLine('text.song', player.title, 'video')
  displayLine('title', player.song, 'windowshade')
  part('text.song').text(player.song ? '{title}' : 'NO DISC')
  const digits = String(player.index + 1).length
  const height = Math.min(14, 39 / digits)
  part('text.index').set({
    text: player.song && digits === 1 ? '0{index}' : '{index}',
    y: 58 - height / 2,
    height
  })
}

player.on('start', updateDisplay)
player.on('track', updateDisplay)
