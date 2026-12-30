import { columnName, columns } from './catalog'
import { SmartListDialog } from './dialogs'
import type { Menu, MenuItem } from './popup'
import { scales } from './settings'
import { app } from './state'
import { installed, theme } from './theme'
import { sceneNames, VisualView } from './visual/view'

const falls = ['Slowest', 'Slow', 'Medium', 'Fast', 'Fastest']

export function menu(name: string): Menu {
  const { prefs, catalog, library, playlist, player, current, popup } = app
  const { store } = catalog
  const table = app.activeTable
  const result: Menu = []
  const item = (title: string, id: string, how: Pick<MenuItem, 'on' | 'enabled'> = {}) => void result.push({ title, id, ...how })
  const sub = (title: string, menu = title) => void result.push({ title, menu })
  const line = () => void result.push(null)
  if (name.startsWith('Smart:') && popup.owner instanceof SmartListDialog) return popup.owner.options(name)
  switch (name) {
    case 'System':
      for (const title of ['File', 'Play', 'Options', 'View', 'Help']) sub(title)
      line()
      item('Exit', 'quit')
      break
    case 'File':
    case 'Library.File':
      item('Play File...', 'open')
      item('Play Folder...', 'folder')
      item('Play URL...', 'url')
      item('Search YouTube', 'search')
      sub('Play Bookmark')
      line()
      item('Add Files to Library...', 'addFiles')
      sub('Watch Folders')
      item('Add Podcast...', 'newPodcast')
      item('Open Playlist...', 'load')
      item('Save Playlist...', 'save')
      line()
      item('Close Window', 'close')
      break
    case 'Watch Folders':
      item('Add Folder to Watch...', 'watchFolder')
      item('Check for New Songs', 'rescan', { enabled: store.folders.length > 0 })
      if (store.folders.length) line()
      store.folders.forEach((folder, i) => item('Stop Watching ' + folder.name, 'unwatch:' + i))
      break
    case 'Play Bookmark':
      item('Add current as bookmark', 'bookmarkCurrent', { enabled: !!current })
      item('Manage Bookmarks', 'bookmarks')
      line()
      prefs.bookmarks.forEach((track, i) => item(track.title, 'bm:' + i))
      break
    case 'Play':
      for (const id of ['previous', 'play', 'pause', 'stop', 'next']) item(id[0].toUpperCase() + id.slice(1), id)
      line()
      item('Back 5 Seconds', 'back')
      item('Forward 5 Seconds', 'forward')
      item('Jump to Time...', 'jumpTime')
      item('Jump to File...', 'jump')
      item('Stop After Current', 'after', { on: app.stopAfter })
      item('Stop After Every Song', 'manual', { on: prefs.manualAdvance })
      line()
      item('Shuffle', 'shuffle', { on: prefs.queue.shuffle })
      item('Repeat Playlist', 'all', { on: prefs.queue.loop === 1 })
      item('Repeat Track', 'one', { on: prefs.queue.loop === 2 })
      item('Mute', 'mute', { on: prefs.muted })
      break
    case 'View':
    case 'Library.View':
      item('Media Library', 'ml', { on: app.lib.visible })
      item('Playlist Editor', 'pl', { on: app.list.visible })
      item('Video / Visualization', 'video', { on: app.video.visible })
      item('Configuration Drawer', 'config', { on: prefs.showEQ && player.canOpenDrawer, enabled: player.canOpenDrawer })
      item('Windowshade', 'shade', { on: player.shaded })
      item('Fullscreen', 'fullscreen', { on: app.fullscreen !== null })
      item('Bookmarks', 'bookmarks')
      line()
      item('Artists and Albums', 'browsing', { on: store.browsing })
      item('Song Details', 'details', { on: store.details })
      sub('Library Columns', 'Columns')
      line()
      item('File Info...', 'info', { enabled: !!current || table.selectedTracks.length > 0 })
      item('Arrange Windows', 'arrange')
      break
    case 'Columns':
      for (const column of columns) {
        const on = store.columns.some(shown => shown.column === column)
        item(columnName(column), 'column:' + column, { on, enabled: column !== 'title' })
      }
      break
    case 'Nav': {
      const target = library.navTarget
      const isSmart = target.startsWith('smart:')
      if (isSmart || target.startsWith('playlist:')) {
        item('Play', 'navPlay')
        item('Enqueue', 'navEnqueue')
        line()
        item(isSmart ? 'Edit...' : 'Rename...', 'navRename')
        item(isSmart ? 'Delete Smart List' : 'Delete Playlist', 'navDelete')
        line()
      } else if (target.startsWith('podcast:')) {
        item('Unsubscribe', 'navDelete')
        line()
      }
      item('New Playlist...', 'newPlaylist')
      item('New Smart List...', 'newSmart')
      item('Add Podcast...', 'newPodcast')
      item('Update Podcasts', 'updatePodcasts', { enabled: store.podcasts.length > 0 })
      sub('Watch Folders')
      break
    }
    case 'Options':
      item('Autoscroll Title', 'ticker', { on: prefs.scrollTitle })
      item('Time Remaining', 'time', { on: prefs.remaining })
      item('Even Volume', 'evenVolume', { on: prefs.evenVolume })
      item('Song Notifications', 'notifications', { on: prefs.notifications })
      sub('Skins')
      sub('Scaling')
      sub('Visualization')
      sub('Equalizer Presets', 'Presets')
      break
    case 'Skins':
      item('Winamp Modern', 'skin:', { on: theme.name === 'Winamp Modern' && !theme.isInstalled })
      for (const skin of [...installed].sort((a, b) => a.name.localeCompare(b.name))) {
        item(skin.name, 'skin:' + skin.key, { on: theme.key === skin.key })
      }
      line()
      item('Install Skin...', 'installSkin')
      if (app.skins.isOwn(theme)) item('Remove This Skin...', 'removeSkin')
      item('Pick a Part', 'pickPart', { on: app.inspector.isOn })
      if (theme.content.sounds.size) item('Skin Sounds', 'skinSounds', { on: prefs.skinSounds })
      break
    case 'Scaling':
      scales.forEach((value, i) => item(value * 100 + '%', 'scale' + i, { on: prefs.scale === value }))
      break
    case 'Visualization': {
      app.visualizationNames.forEach((name, i) => item(name, 'vis' + i, { on: prefs.visual === i }))
      sub('Analyzer Options')
      sub('Oscilloscope Options')
      if (VisualView.isAvailable) {
        const own = theme.content.visualizers
        if (own.length) line()
        own.forEach((visual, i) => item(visual.name, 'skinScene:' + i, { on: app.skinScene === i }))
        line()
        sub('Winamp Classics')
        item('Milkdrop', 'milkdrop', { on: prefs.milkdrop && !app.skinVisual })
        item('Next Scene', 'nextScene', { enabled: app.wantsVisuals || app.fullscreen !== null })
        sub('Scenes')
      }
      item('Fullscreen', 'fullscreen', { on: app.fullscreen !== null })
      break
    }
    case 'Analyzer Options':
      for (const [title, id] of [['Normal', ''], ['Fire', 'fire'], ['Line', 'line']]) {
        item(title, 'analyzerColors:' + id, { on: prefs.analyzerColors === id })
      }
      line()
      item('Thin Bands', 'thinBands', { on: prefs.thinBands })
      item('Peaks', 'peaks', { on: !prefs.hidePeaks })
      line()
      sub('Bar Falloff')
      sub('Peak Falloff')
      break
    case 'Bar Falloff':
    case 'Peak Falloff': {
      const key = name === 'Bar Falloff' ? 'barFall' : 'peakFall'
      falls.forEach((title, i) => item(title, `${key}:${i}`, { on: prefs[key] === i }))
      break
    }
    case 'Oscilloscope Options':
      for (const [title, id] of [['Lines', ''], ['Dots', 'dots'], ['Solid', 'solid']]) {
        item(title, 'scopeStyle:' + id, { on: prefs.scopeStyle === id })
      }
      break
    case 'Winamp Classics':
      app.classics.forEach((visual, i) => item(visual.name, 'classic:' + i, { on: app.skinVisual === visual }))
      break
    case 'Scenes':
      sceneNames.forEach((scene, i) => item(scene, 'scene:' + i, { on: !app.skinVisual && prefs.scene === i }))
      break
    case 'Presets':
    case 'Load Preset':
      if (name === 'Presets') {
        item('Save Preset...', 'saveEQ')
        item('Load from EQF File...', 'loadEQF')
        item('Save as EQF File...', 'saveEQF')
        line()
      }
      for (const [name, gains] of Object.entries(app.presets).sort(([a], [b]) => a.localeCompare(b))) {
        item(name, 'preset:' + name, { on: gains.every((gain, i) => gain === prefs.gains[i]) })
      }
      break
    case 'Help':
      item('Keyboard Shortcuts', 'help')
      item('WinAmp Basics', 'guide')
      item('About Winamp', 'about')
      break
    case 'Playlist':
      sub('Add')
      sub('Remove', 'Rem')
      sub('Select', 'Sel')
      sub('Manage')
      break
    case 'libraryMenu':
      item('New Playlist...', 'newPlaylist')
      item('New Smart List...', 'newSmart')
      item('Add Podcast...', 'newPodcast')
      sub('Watch Folders')
      line()
      item('Add Files...', 'addFiles')
      item('Add Folder...', 'addFolder')
      item('Add URL...', 'addURL')
      item('Open Playlist...', 'load')
      break
    case 'Add':
      item('Add Files...', 'addFiles')
      item('Add Folder...', 'addFolder')
      item('Add URL...', 'addURL')
      item('Search YouTube', 'searchQueue')
      item('Open Playlist...', 'load')
      break
    case 'Rem':
      item('Remove Selected', 'delete')
      item('Remove Unselected', 'crop')
      item('Remove All', 'clear')
      break
    case 'Sel':
      item('Select All', 'selectAll')
      item('Select None', 'none')
      item('Invert Selection', 'invert')
      break
    case 'Misc':
      sub('Sort')
      item('Jump to File...', 'jump')
      item('File Info', 'info')
      break
    case 'Sort':
      item('Sort by Title', 'sortTitle')
      item('Sort by Filename', 'sortFile')
      item('Sort by Path', 'sortPath')
      item('Reverse', 'reverse')
      item('Randomize', 'random')
      break
    case 'Manage': {
      const enabled = prefs.queue.tracks.length > 0
      item('New Playlist', 'clear')
      item('Open Playlist...', 'load')
      item('Save Playlist...', 'save')
      item('Save as Web Page...', 'saveWeb', { enabled })
      line()
      item('Save to Library...', 'saveToLibrary', { enabled })
      if (store.playlists.length) sub('Open from Library')
      break
    }
    case 'Open from Library':
      for (const list of store.playlists) item(list.name, 'openList:' + list.id)
      break
    case 'Add to Playlist':
      item('New Playlist...', 'listFromSelection')
      if (store.playlists.length) line()
      for (const list of store.playlists) item(list.name, 'addTo:' + list.id)
      break
    case 'Rate': {
      const [track] = table.selectedTracks
      for (let stars = 5; stars >= 0; stars--) {
        item(stars ? '★'.repeat(stars) : 'No Rating', 'stars:' + stars, { on: !!track && catalog.rating(track) === stars })
      }
      break
    }
    case 'Rows':
      if (table === library && library.section === 'Podcasts') {
        item(library.podcastResults ? 'Subscribe' : 'Open', 'playSelection')
        if (!library.podcastResults) item('Unsubscribe', 'delete')
        break
      }
      item('Play', 'playSelection')
      item('Enqueue', 'enqueue')
      item('Bookmark', 'bookmark')
      if (table === library && library.section === 'Bookmarks') item('Edit...', 'edit')
      sub('Add to Playlist')
      line()
      sub('Rate')
      item('Song Details...', 'info')
      item('Copy Location', 'copyURL')
      item('Remove', 'delete', { enabled: table === playlist || !library.isDirectory })
  }
  return result
}
