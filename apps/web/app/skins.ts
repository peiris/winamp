import { themes } from './themes'

const generated = [
  '3D Printer',
  'Action Camera',
  'Air Fryer',
  'Beige PC',
  'Big Tumbler',
  'Boba Cup',
  'Boombox',
  'Calculator Watch',
  'Capybara Spa',
  'Cassette Walkman',
  'Chunky Sneaker',
  'Crypto Wallet',
  'Deck 97',
  'Dial-Up Modem',
  'Digital Camera',
  'Dr Doom',
  'E-Scooter',
  'Espresso Machine',
  'EV Charger',
  'Furry Robot Toy',
  'GeForce',
  'Golden Gate',
  'Gray Handheld',
  'Guitar Amp',
  'Handheld Gaming PC',
  'HP-35',
  'Humanoid Robot',
  'iPod',
  'Ironman Suit',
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
  'Severance',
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
