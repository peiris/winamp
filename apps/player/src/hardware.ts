import { cg, deviceRect, isVisible, makeCanvas, rounded, saved, white } from './gfx'
import { rect, type R } from './geometry'
import { theme, type ArtMatch, type SkinPart, type State } from './theme'

export type HardwareKind =
  | 'transport' | 'key' | 'windowKey' | 'slider' | 'socket' | 'bezel' | 'channel' | 'trim' | 'casing' | 'dimple'
  | 'glass' | 'panelKey' | 'linkTray' | 'linkSocket' | 'linkCap' | 'searchBezel' | 'ledOn' | 'ledOff'

interface Look {
  id?: string | null
  family?: string
  radius?: number
  down?: boolean
  on?: boolean
  hot?: boolean
  off?: boolean
  sunk?: boolean
  material?: SkinPart
  state?: () => State
}

interface Model {
  kind: HardwareKind
  material?: SkinPart
  width: number
  height: number
  radius: number
  down: boolean
  hot: boolean
}

// The name and colors a skin uses for each part.
const entries: Record<HardwareKind, [string, SkinPart[]] | null> = {
  transport: ['transport', ['key', 'hover', 'keyInk', 'active']],
  key: ['key', ['key', 'hover', 'keyInk']],
  panelKey: ['panelKey', ['key', 'hover', 'keyInk']],
  linkCap: ['cap', ['key', 'hover', 'keyInk', 'active']],
  windowKey: ['windowKey', ['trim']],
  slider: ['thumb', ['key', 'hover']],
  socket: ['socket', ['body']],
  linkSocket: ['capSocket', ['body']],
  channel: ['groove', ['body', 'progress']],
  trim: ['trim', ['trim']],
  casing: ['casing', []],
  glass: ['casing', []],
  dimple: ['dimple', ['shelf']],
  linkTray: ['tray', ['body']],
  searchBezel: ['miniDisplay', ['display', 'digits']],
  ledOn: ['lamp', ['led', 'glow']],
  ledOff: ['lamp', ['led', 'glow']],
  bezel: null,
}
const scrollEntry: [string, SkinPart[]] = ['scrollKey', ['scroll', 'keyInk']]
const fittings = ['lamp', 'trim', 'dimple', 'socket', 'capSocket', 'tray', 'casing']

const cache = new Map<string, HTMLCanvasElement>()

export function hardware(kind: HardwareKind, r: R, look: Look = {}): ArtMatch {
  if (r.w <= 0 || r.h <= 0 || !isVisible(r)) return 'none'
  const entry = kind === 'key' && look.material === 'scroll' ? scrollEntry : entries[kind]
  if (entry) {
    const [family, colors] = entry
    const match = theme.paint(look.family ?? family, look.id, r, {
      down: look.down,
      on: look.on || kind === 'ledOn',
      hot: look.hot,
      off: look.off,
      colors,
      ink: colors.includes('keyInk') ? theme.color(0, 'keyInk') : undefined,
      state: look.state,
    })
    const isKept = match === 'family' && fittings.includes(family) && theme.isScripted(family)
    if (match !== 'none' && !isKept) return match
  }
  const model: Model = {
    kind,
    material: look.material,
    width: r.w,
    height: r.h,
    radius: Math.min(look.radius ?? 100, r.w / 2, r.h / 2),
    down: !!(look.down || look.sunk),
    hot: !!look.hot,
  }
  const m = cg.getTransform()
  const isUpright = m.b === 0 && m.c === 0 && m.a > 0 && m.d > 0
  const scaleX = isUpright ? m.a : Math.hypot(m.a, m.b)
  const scaleY = isUpright ? m.d : Math.hypot(m.c, m.d)
  const place = deviceRect(r, m)
  const left = isUpright ? Math.floor(place.x) : 0
  const top = isUpright ? Math.floor(place.y) : 0
  // Eighths of a pixel are finer than anyone can see and let equal parts share a picture.
  const offsetX = isUpright ? Math.round((place.x - left) * 8) / 8 : 0
  const offsetY = isUpright ? Math.round((place.y - top) * 8) / 8 : 0
  const key = [
    theme.id, kind, model.material, r.w.toFixed(3), r.h.toFixed(3), model.radius.toFixed(3), +model.down, +model.hot,
    scaleX.toFixed(4), scaleY.toFixed(4), offsetX, offsetY,
  ].join()
  let picture = cache.get(key)
  if (picture) cache.delete(key)
  else picture = render(model, scaleX, scaleY, offsetX, offsetY)
  cache.set(key, picture)
  if (cache.size > 500) cache.delete(cache.keys().next().value!)
  saved(() => {
    // The rolled edge darkens the existing case finish all the way to the rim.
    if (kind === 'casing') cg.globalCompositeOperation = 'multiply'
    if (isUpright) {
      cg.setTransform(1, 0, 0, 1, 0, 0)
      cg.drawImage(picture, left, top)
    } else {
      cg.imageSmoothingQuality = 'high'
      cg.drawImage(picture, r.x, r.y, picture.width / scaleX, picture.height / scaleY)
    }
  })
  return 'none'
}

function render(m: Model, scaleX: number, scaleY: number, offsetX: number, offsetY: number) {
  const width = Math.ceil(m.width * scaleX + offsetX)
  const height = Math.ceil(m.height * scaleY + offsetY)
  const fine = width * height > 160_000 ? 1 : scaleX < 1.5 ? 3 : 2
  const across = width * fine
  const pixels = new Float32Array(across * height * fine * 4)
  raster(m, pixels, across, height * fine, scaleX * fine, scaleY * fine, offsetX * fine, offsetY * fine)
  const canvas = makeCanvas(width, height)
  const context = canvas.getContext('2d')!
  const image = context.createImageData(width, height)
  const out = image.data
  const area = fine * fine
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      let r = 0
      let g = 0
      let b = 0
      let a = 0
      for (let v = 0; v < fine; v++) {
        let i = ((y * fine + v) * across + x * fine) * 4
        for (let u = 0; u < fine; u++, i += 4) {
          r += pixels[i]
          g += pixels[i + 1]
          b += pixels[i + 2]
          a += pixels[i + 3]
        }
      }
      if (!a) continue
      const o = (y * width + x) * 4
      out[o] = r / a + 0.5
      out[o + 1] = g / a + 0.5
      out[o + 2] = b / a + 0.5
      out[o + 3] = (a / area) * 255
    }
  }
  context.putImageData(image, 0, 0)
  const edge = m.kind === 'linkCap' ? 0.12 : 0.28
  const mask = rounded(rect(edge, edge, m.width - 2 * edge, m.height - 2 * edge), Math.max(0, m.radius - edge))
  context.setTransform(scaleX, 0, 0, scaleY, offsetX, offsetY)
  context.globalCompositeOperation = 'destination-in'
  context.fillStyle = white.css
  context.fill(mask.shape)
  return canvas
}

function raster(
  m: Model, out: Float32Array, width: number, height: number, sx: number, sy: number, ox: number, oy: number,
) {
  const rows = mesh(m)
  const columns = rows.columns
  const vertices = rows.vertices
  const count = vertices.length / 5 / columns
  for (let i = 0; i < vertices.length; i += 5) {
    vertices[i] = Math.min(m.width, Math.max(0, vertices[i])) * sx + ox
    vertices[i + 1] = Math.min(m.height, Math.max(0, vertices[i + 1])) * sy + oy
  }
  const triangle = (a: number, b: number, c: number) => {
    const ax = vertices[a]
    const ay = vertices[a + 1]
    const bx = vertices[b]
    const by = vertices[b + 1]
    const cx = vertices[c]
    const cy = vertices[c + 1]
    const size = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
    if (Math.abs(size) < 1e-9) return
    const x0 = Math.max(0, Math.ceil(Math.min(ax, bx, cx) - 0.5))
    const x1 = Math.min(width - 1, Math.floor(Math.max(ax, bx, cx) - 0.5))
    const y0 = Math.max(0, Math.ceil(Math.min(ay, by, cy) - 0.5))
    const y1 = Math.min(height - 1, Math.floor(Math.max(ay, by, cy) - 0.5))
    const ux = (cy - ay) / size
    const uy = (ax - cx) / size
    const vx = (ay - by) / size
    const vy = (bx - ax) / size
    for (let y = y0; y <= y1; y++) {
      let u = (x0 + 0.5 - ax) * ux + (y + 0.5 - ay) * uy
      let v = (x0 + 0.5 - ax) * vx + (y + 0.5 - ay) * vy
      let o = (y * width + x0) * 4
      for (let x = x0; x <= x1; x++, u += ux, v += vx, o += 4) {
        if (u < -1e-6 || v < -1e-6 || u + v > 1.000001) continue
        const w = 1 - u - v
        out[o] = vertices[a + 2] * w + vertices[b + 2] * u + vertices[c + 2] * v
        out[o + 1] = vertices[a + 3] * w + vertices[b + 3] * u + vertices[c + 3] * v
        out[o + 2] = vertices[a + 4] * w + vertices[b + 4] * u + vertices[c + 4] * v
        out[o + 3] = 1
      }
    }
  }
  for (let row = 0; row + 1 < count; row++) {
    for (let column = 0; column + 1 < columns; column++) {
      const a = (row * columns + column) * 5
      const c = a + columns * 5
      triangle(a, a + 5, c)
      triangle(a + 5, c, c + 5)
    }
  }
}

function mesh(m: Model) {
  const slices = Math.max(6, Math.ceil(m.radius * 1.7))
  const columns = 4 * (slices + 1) + 1
  const unit = (x: number, y: number, z: number) => {
    const length = Math.hypot(x, y, z)
    return [x / length, y / length, z / length]
  }
  const light = unit(-0.46, -0.91, 0.85)
  const eye = unit(0, 0.23, 1)
  const half = unit(light[0] + eye[0], light[1] + eye[1], light[2] + eye[2])
  const rings = profile(m)
  const vertices = new Float64Array(rings.length * columns * 5)
  let at = 0
  for (const [inset, z, degrees, color, shine = 0.3] of rings) {
    const tilt = (degrees * Math.PI) / 180
    const part = material(m, inset)
    const tone = part && theme.tones[part]
    const tint = theme.isPreset || m.kind === 'ledOff' ? color : theme.rgb(color)
    const radius = Math.max(0, m.radius - inset)
    const distance = inset + radius
    // Upper-left softbox, broad reflected strip and narrow specular glint.
    for (let column = 0; column < columns; column++) {
      const quadrant = Math.floor(column / (slices + 1)) % 4
      const angle = ((quadrant + (column % (slices + 1)) / slices) * Math.PI) / 2
      const dx = Math.cos(angle)
      const dy = Math.sin(angle)
      const x = (quadrant === 0 || quadrant === 3 ? m.width - distance : distance) + radius * dx
      const y = (quadrant < 2 ? m.height - distance : distance) + radius * dy
      const nx = dx * Math.sin(tilt)
      const ny = dy * Math.sin(tilt)
      const nz = Math.cos(tilt)
      const diffuse = Math.max(0.32, 0.705 + 0.445 * (nx * light[0] + ny * light[1] + nz * light[2]))
      const specular = Math.max(0, nx * half[0] + ny * half[1] + nz * half[2]) ** 42
      const reflectedY = -eye[1] + 2 * (nx * eye[0] + ny * eye[1] + nz * eye[2]) * ny
      const strip = Math.max(0, 1 - Math.abs(reflectedY + 0.51)) ** 6
      const glint = shine * (110 * specular + 43 * strip)
      const r = (tint >> 16) * diffuse + glint
      const g = ((tint >> 8) & 255) * diffuse + glint
      const b = (tint & 255) * diffuse + glint
      vertices[at++] = x
      vertices[at++] = y - z * 0.23
      const c = tone ? tone.apply(r, g, b) : [r, g, b]
      for (let i = 0; i < 3; i++) vertices[at++] = Math.min(255, Math.max(0, c[i]))
    }
  }
  return { columns, vertices }
}

function material(m: Model, inset: number): SkinPart | null {
  if (m.material) return m.material
  switch (m.kind) {
    case 'casing':
    case 'ledOff':
      return null
    case 'glass':
      return 'display'
    case 'bezel':
      return inset < 2.88 ? 'body' : 'display'
    case 'searchBezel':
      return inset < 2.4 ? 'body' : 'display'
    case 'dimple':
      return 'shelf'
    case 'ledOn':
      return 'led'
    case 'windowKey':
      return 'trim'
    case 'transport':
      return inset < 3.36 ? 'body' : m.hot ? 'hover' : 'key'
    case 'key':
    case 'slider':
    case 'panelKey':
    case 'linkCap':
      return m.hot ? 'hover' : 'key'
    default:
      return 'body'
  }
}

// Cross sections of the machined parts, in points: inset, height, tilt in degrees, tint and shine.
type Ring = [number, number, number, number, number?]

function profile(m: Model): Ring[] {
  const half = Math.min(m.width, m.height) / 2
  const { down, hot } = m
  switch (m.kind) {
    case 'panelKey': {
      const z = down ? -0.48 : 1.13
      const face = down ? 0xb7c0d2 : hot ? 0xd7e7ff : 0xe4e7ee
      return [
        [0, 0, -12, 0x414b60, 0], [0.52, -0.66, -35, 0x000316, 0], [1.09, -0.96, -10, 0x0a0d19, 0],
        [1.25, z - 0.79, 76, 0x8a94a4, 0.32], [1.75, z - 0.22, 48, 0xd1d6df, 0.45], [2.33, z, 27, 0xf2f4f9, 0.4],
        [3, z + 0.18, 16, face, 0.45], [half * 0.65, z + 0.62, 8, face, 0.2],
        [half, z + 0.83, 0, down ? 0xabb5c8 : 0xeef0f5, 0.12],
      ]
    }
    case 'searchBezel':
      return [
        [0, 0, -8, 0xd9dfea], [0.66, -0.3, -45, 0xbfc8d9], [1.26, -0.98, -55, 0x818b9f],
        [1.61, -1.56, -38, 0x121729, 0], [2.38, -1.85, 0, 0x030b20, 0], [2.94, -1.04, 43, 0x243860, 0.4],
        [half, -0.78, 0, 0x243860, 0],
      ]
    case 'linkTray': {
      const k = half / 12.5
      return [
        [0, 0, 29, 0x8992a5, 0.15], [1.4 * k, 0.3, 34, 0x8c95ab, 0.05], [2 * k, 0.5, 39, 0xc4ccdb, 0.29],
        [2.55 * k, 0.6, 53, 0xe3e8f1, 0.45], [2.85 * k, 0.56, 22, 0xe0e5ed, 0.22], [3.2 * k, 0.24, -18, 0xc7cdda, 0.22],
        [4.1 * k, -0.6, -35, 0xc3cbda, 0.19], [5 * k, -1.2, -31, 0xc9d0db, 0.12], [6.4 * k, -1.56, -26, 0xcbd2df, 0.26],
        [8 * k, -1.8, -28, 0xcbd2df, 0.18], [10 * k, -2.1, -19, 0xcbd2df, 0.05], [half, -2.28, 0, 0xcdd3df, 0],
      ]
    }
    case 'linkSocket': {
      const k = Math.min(half / 8.5, 1.2)
      return [
        [0, 0, -21, 0xbec8db, 0.15], [0.6 * k, -0.18, -36, 0xa5b0c4, 0.13], [0.94 * k, -0.29, -39, 0x7f8aa0, 0.1],
        [1.12 * k, -0.56, -35, 0x0b1022, 0], [1.69 * k, -1.08, -19, 0x020513, 0], [half, -1.14, 0, 0x0a0c17, 0],
      ]
    }
    case 'linkCap': {
      const k = Math.min(half / 6.5, 1.2)
      const z = down ? -0.84 : 0.54
      const rim = down ? 0xa7b2c6 : hot ? 0xe1f2ff : 0xf3f6fc
      const face = down ? 0xb7c3da : hot ? 0xdbeaff : 0xe9edf5
      return [
        [0, 0, -9, 0x808ba2, 0], [0.42 * k, z - 0.34, -19, 0xc0c9d9, 0.18], [0.82 * k, z, 18, 0xebeef7, 0.3],
        [1.3 * k, z + 0.17, 8, rim, 0.32], [1.85 * k, z + 0.26, -3, rim, 0.13], [2.85 * k, z + 0.37, 6, face, 0.25],
        [4.3 * k, z + 0.62, 12, face, 0.18], [half, z + 0.78, 0, face, 0.14],
      ]
    }
    case 'windowKey': {
      const z = down ? -0.38 : 0.86
      const face = down ? 0xb5becc : hot ? 0xe3efff : 0xe0e5ef
      return [
        [0, 0, -30, 0x1f2736, 0], [0.98, -0.6, -20, 0x080e1e, 0], [1.25, z - 0.48, 58, 0x8891a2, 0.15],
        [1.68, z, 36, 0xe5eaf2, 0.14], [2.16, z + 0.1, 11, face, 0.12], [half, z + 0.3, 0, face, 0],
      ]
    }
    case 'glass':
      return [
        [0, 0, 50, 0x040c21, 0], [1.02, 1.08, 35, 0x0c1832, 0.15], [1.92, 1.56, 25, 0x263f6a, 0.22],
        [3.72, 2.1, 13, 0x203866, 0.15], [7.2, 2.52, 0, 0x102651, 0],
      ]
    case 'casing':
      return [
        [0, 0, 65, 0x252938, 0], [1.02, 0.78, 38, 0x828798, 0], [1.92, 1.32, 16, 0xe2e4ea, 0], [4.2, 1.62, 0, 0xffffff, 0],
      ]
    case 'dimple':
      return [
        [0, 0, -8, 0xedf0f6], [half * 0.25, -0.46, -40, 0xd8deea], [half * 0.62, -0.94, -22, 0xe2e6ef],
        [half, -1.1, 0, 0xe9ebf1],
      ]
    case 'trim':
      return [
        [0, 0, -25, 0x526486], [0.84, -0.6, -52, 0x0c1629], [1.2, -0.48, 74, 0x66758d], [1.8, 0.38, 39, 0xa4afc3],
        [2.46, 0.66, 18, hot ? 0xdee3ed : 0x9ba8bf, 0.85], [half, 0.78, 0, hot ? 0xb6c0d1 : 0x6f819e],
      ]
    case 'bezel':
      return [
        [0, 0, -15, 0xdce2ed], [0.72, -0.42, -52, 0xcad1df], [1.62, -1.32, -47, 0x9099ac], [2.04, -1.8, -55, 0x171e30],
        [2.82, -2.4, -45, 0x06102b], [3.12, -2.04, 62, 0x101b42], [4.2, -0.96, 39, 0x263d68, 0.6],
        [5.64, -0.28, 22, 0x39558c, 0.95], [7.56, 0, 10, 0x314e82, 0.6], [9.36, 0.24, 0, 0x314e84, 0],
      ]
    case 'socket':
    case 'channel': {
      const depth = Math.min(half, m.kind === 'channel' ? 5.4 : 3.85)
      return [
        [0, 0, -8, 0xd7deea], [depth * 0.2, -0.42, -45, 0xe0e5f0], [depth * 0.52, -1.68, -53, 0xadb5c6],
        [depth * 0.8, -2.64, -29, 0xa8b1c2], [depth, -2.88, -5, 0xb5becf], [half, -2.94, 0, 0xc0c8d6],
      ]
    }
    case 'ledOn':
    case 'ledOff': {
      const on = m.kind === 'ledOn'
      return [
        [0, 0, -42, 0xd1d9e7], [0.96, -0.72, -35, 0x646f85], [1.2, -0.6, 70, on ? 0x103481 : 0x38404d],
        [1.86, 0.38, 43, on ? 0x1261ed : 0x58606b, 0.8], [2.82, 0.98, 24, on ? 0x409fff : 0x78808d, 1.7],
        [half, 1.32, 0, on ? 0x97deff : 0x9aa4b2],
      ]
    }
    case 'transport': {
      const z = down ? -0.48 : 1.56
      const metal = down ? 0x93a0b6 : hot ? 0xc3dafa : 0xc6ceda
      const crown = down ? 0xa7b3c7 : hot ? 0xd4e6ff : 0xd9dee7
      return [
        [0, 0, -6, 0xb7c0cf, 0], [0.72, -0.6, -43, 0xa4adbf, 0.32], [1.44, -1.2, -44, 0x788399, 0.38],
        [2.4, -1.8, -32, 0x48516a, 0.12], [3.1, -1.98, -15, 0x121626, 0], [3.4, -1.8, 0, 0x131727, 0],
        [3.6, z - 1.92, 74, 0x576073, 0.18], [3.96, z - 1.04, 52, 0x929bad, 0.34], [4.44, z - 0.31, 30, 0xc5cbd8, 0.55],
        [4.92, z, 8, down ? 0xb9c4d7 : 0xeef1f7, 0.45], [5.88, z + 0.22, 17, metal, 0.47],
        [half * 0.46, z + 0.54, 24, metal, 0.52], [half * 0.61, z + 1.1, 19, metal, 0.49],
        [half * 0.82, z + 1.52, 11, crown, 0.4], [half, z + 1.68, 0, crown, 0.18],
      ]
    }
    case 'key':
    case 'slider': {
      const slider = m.kind === 'slider'
      const rim = Math.min(half * 0.36, slider ? 1.15 : 1.82)
      const edge = Math.min(half * 0.31, slider ? 1.2 : 1.68)
      const travel = down ? -0.3 : 1.74
      const face = down ? 0x8a9bb6 : hot ? 0xd6e7ff : 0xd7dbe4
      const top = down ? 0xc2cbdc : hot ? 0xecf6ff : 0xedeff4
      const rows: Ring[] = [
        [0, 0, -15, slider ? 0x535968 : 0xc0c8d7], [rim * 0.32, -0.58, -46, slider ? 0x252839 : 0xa8b0bf],
        [rim * 0.61, -1.2, -40, 0x444d60], [rim * 0.79, -1.5, -28, 0x090e1c, 0], [rim, -1.5, 0, 0x060918, 0],
        [rim + edge * 0.07, travel - 1.26, 84, 0x4a5163, 0.6], [rim + edge * 0.19, travel - 0.7, 70, 0x939baa, 0.7],
        [rim + edge * 0.43, travel - 0.18, 45, 0xb6bece, 0.65],
        [rim + edge * 0.62, travel, 27, down ? 0x69778e : 0xe7ecf6, 0.9],
        [rim + edge * 0.82, travel + 0.1, 9, down ? 0x8b9ab3 : 0xf5f7fd, 0.55], [rim + edge, travel, 19, face, 0.5],
      ]
      const crown = half - rim - edge
      const rise = crown * (slider ? 0.23 : 0.18)
      for (let i = 1; i <= 8; i++) {
        const t = i / 8
        let tint = 0
        for (const shift of [0, 8, 16]) {
          const a = (face >> shift) & 255
          const b = (top >> shift) & 255
          tint |= (a + Math.trunc((b - a) * t * (2 - t))) << shift
        }
        rows.push([
          rim + edge + crown * t, travel + rise * t * (2 - t), (Math.atan((2 * rise * (1 - t)) / crown) * 180) / Math.PI,
          tint, 0.32,
        ])
      }
      return rows
    }
  }
}
