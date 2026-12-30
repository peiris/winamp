import bookmarks from '../../mac/Assets/Bookmarks.json'
import { makeTrack, Queue, type Track } from './model'
import songs from './songs.json'

export const scales = [1, 1.25, 1.5, 2]
export const barFalls = [0.25, 0.5, 1, 1.4, 2.7]
export const peakFalls = [0.25, 0.5, 1, 2, 3.2]

export const defaults = () => ({
  queue: Queue.from({ tracks: songs }),
  bookmarks: (bookmarks as { title: string; url: string }[]).map(({ title, url }) => makeTrack(url, title)),
  library: [] as Track[],
  recent: [] as Track[],
  counts: {} as Record<string, number>,
  resume: null as number | null,
  volume: 55,
  muted: false,
  remaining: false,
  showLibrary: true,
  showPlaylist: false,
  showEQ: false,
  scale: 1,
  // How much smaller the windows are drawn so that all of them fit where they start out.
  fit: 1,
  // The key of an installed skin or the name of a built-in theme.
  skin: '',
  skinSizes: {} as Record<string, [number, number]>,
  skinSounds: true,
  evenVolume: false,
  manualAdvance: false,
  notifications: false,
  milkdrop: false,
  closedVideo: false,
  lyrics: false,
  scene: 0,
  classic: null as string | null,
  analyzerColors: '',
  scopeStyle: '',
  thinBands: false,
  hidePeaks: false,
  barFall: 2,
  peakFall: 2,
  eq: false,
  autoEQ: false,
  gains: new Array<number>(11).fill(0),
  presets: {} as Record<string, number[]>,
  byTrack: {} as Record<string, number[]>,
  balance: 0,
  crossfade: false,
  fadeSeconds: 3,
  visual: 0,
  scrollTitle: true,
  // Places relative to the top left corner of the page, with sizes before scaling.
  frames: {} as Record<string, { x: number; y: number; w: number; h: number }>,
})
export type Settings = ReturnType<typeof defaults>
