import { youtube } from './model'
import { app } from './state'

// The keyboard's media keys and the system's own player controls.
export class MediaSessionKeys {
  private shown = ''
  private place = 0
  connect() {
    const { mediaSession: session } = navigator
    if (!session) return
    const bind = (name: MediaSessionAction, body: MediaSessionActionHandler) => {
      try {
        session.setActionHandler(name, body)
      } catch {}
    }
    bind('play', () => {
      if (app.status !== 'playing') app.play()
    })
    bind('pause', () => {
      if (app.status === 'playing' || app.status === 'loading') app.pause()
    })
    bind('stop', () => app.stop())
    bind('previoustrack', () => app.next(-1))
    bind('nexttrack', () => app.next(1))
    bind('seekbackward', ({ seekOffset }) => app.seek(app.elapsed - (seekOffset ?? 5)))
    bind('seekforward', ({ seekOffset }) => app.seek(app.elapsed + (seekOffset ?? 5)))
    bind('seekto', ({ seekTime }) => app.seek(seekTime ?? 0))
  }
  refresh() {
    this.shown = ''
    this.update()
  }
  update(isMoved = false) {
    const { mediaSession: session } = navigator
    if (!session) return
    const { current, status, duration, elapsed } = app
    if (!current || status === 'stopped') {
      if (this.shown) {
        this.shown = ''
        session.metadata = null
        session.playbackState = 'none'
      }
      return
    }
    session.playbackState = status === 'playing' ? 'playing' : 'paused'
    const [artist, title] = app.artistAndTitle
    const key = [current.url, artist, title].join('\n')
    if (key !== this.shown) {
      this.shown = key
      session.metadata = new MediaMetadata({
        title, artist, album: app.catalog.tags(current).album ?? '', artwork: this.artwork(),
      })
    } else if (!isMoved && Math.abs(performance.now() - this.place) < 5000) {
      return
    }
    this.place = performance.now()
    try {
      session.setPositionState(duration > 0 ? { duration, position: Math.min(elapsed, duration), playbackRate: 1 } : undefined)
    } catch {}
  }
  private artwork(): MediaImage[] {
    const track = app.current!
    const video = youtube(track.url)?.video
    if (video) return [{ src: `https://i.ytimg.com/vi/${video}/hqdefault.jpg` }]
    const art = app.catalog.art(track)
    if (!art) return []
    const canvas = document.createElement('canvas')
    canvas.width = canvas.height = 256
    canvas.getContext('2d')!.drawImage(art, 0, 0, 256, 256)
    try {
      return [{ src: canvas.toDataURL('image/jpeg', 0.85), sizes: '256x256', type: 'image/jpeg' }]
    } catch {
      return []
    }
  }
}
