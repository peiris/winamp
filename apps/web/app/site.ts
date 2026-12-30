import { asset } from './assets'

export const url = 'https://winampformac.com'
export const name = 'Winamp for Mac'
export const description =
  'The classic player, rebuilt for Mac. Play your music, YouTube and internet radio for free.'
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
