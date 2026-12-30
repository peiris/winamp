import { asset } from './assets'

export const url = 'https://winampformac.com'
export const name = 'Winamp for Mac'
export const description =
  'A free, independent music player for Mac with the Winamp Modern skin. Play local files, YouTube and internet radio with a 10-band EQ and 38 themes.'
export const version = '1.0'
export const download = asset(`/winamp-${version}.dmg`)
export const source = 'https://github.com/peiris/winamp'
export const author = { name: 'Kasun Peiris', url: 'https://x.com/khpeiris' }
export const cover = {
  url: asset('/assets/cover.jpg'),
  width: 1800,
  height: 945,
  alt: 'Winamp for Mac, with one player split by lightning into its two built-in skins, Winamp Modern and Winamp Classic',
}
