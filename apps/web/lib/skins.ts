import remastered from '../../../packages/remastered-skins/skins.json'
import { asset } from './assets'
import { themes } from './themes'

const generated = [
  'Severance',
  'Beige PC',
  'Deck 97',
  'GeForce',
  '3D Printer',
  'iPod',
  'Humanoid Robot',
  'Ironman Suit',
  'Dr Doom',
  'Action Camera',
  'Air Fryer',
  'Big Tumbler',
  'Boba Cup',
  'Capybara Spa',
  'Crypto Wallet',
  'E-Scooter',
  'Espresso Machine',
  'EV Charger',
  'Furry Robot Toy',
  'Golden Gate',
  'Guitar Amp',
  'Handheld Gaming PC',
  'HP-35',
  'Lo-Fi Desk',
  'Loki',
  'Matcha Bar',
  'Mechanical Keyboard',
  'Mixtape',
  'Muscle Car 8-Track',
  'Netflix',
  'Netscape',
  'Pager',
  'Palm Pilot',
  'Photoshop 1.0',
  'Smartwatch',
  'Twitter',
  'Uber',
  'Unbreakable Phone',
  'Virtual Pet Egg',
  'Xerox Alto',
]

export const fileOf = (name: string) => encodeURIComponent(name.replace(/\.$/, ''))
const named = (name: string) => ({ name, picture: asset(`/assets/skins/${fileOf(name)}.webp`) })
export const madeWithAI = generated.length
const [modern, ...colors] = themes.map(theme => named(theme.name))

export interface Skin {
  name: string
  picture: string
  file?: string
}
export interface Group {
  title: string
  skins: Skin[]
  isPaged?: boolean
}
export const groups: Group[] = [
  { title: 'Built in', skins: [modern, named('Winamp Classic')] },
  {
    title: 'New skins',
    skins: generated.map(name => ({ ...named(name), file: asset(`/skins/${encodeURIComponent(name)}.wampskin`) })),
  },
  {
    title: 'Remastered skins',
    isPaged: true,
    skins: remastered.map(name => ({ ...named(name), file: asset(`/skins/remastered/${fileOf(name)}.msz`) })),
  },
]
const [builtIn, fresh] = groups
export const featured: Skin[] = [...builtIn.skins, ...fresh.skins, ...colors]
export const skins = groups.flatMap(group => group.skins)
export const downloadCount = skins.filter(({ file }) => file).length
