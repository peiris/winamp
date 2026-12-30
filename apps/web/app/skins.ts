import { themes } from './themes'

const generated = [
  'Severance',
  'Beige PC',
  'Calculator Watch',
  'Deck 97',
  'Gray Handheld',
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
  'Boombox',
  'Capybara Spa',
  'Cassette Walkman',
  'Chunky Sneaker',
  'Crypto Wallet',
  'Dial-Up Modem',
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

const named = (name: string) => ({ name, picture: `/assets/skins/${encodeURIComponent(name)}.webp` })
export const madeWithAI = generated.length
const [modern, ...colors] = themes.map(theme => named(theme.name))

export interface Skin {
  name: string
  picture: string
  file?: string
}
export const groups: { title: string; skins: Skin[] }[] = [
  { title: 'Built in', skins: [modern, named('Winamp Classic')] },
  {
    title: 'New skins',
    skins: generated.map(name => ({ ...named(name), file: `/skins/${encodeURIComponent(name)}.wampskin` })),
  },
  { title: 'Winamp Modern colors', skins: colors },
]
export const skins = groups.flatMap(group => group.skins)
export const colorCount = colors.length
export const skinCount = skins.length - colorCount
