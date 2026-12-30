import type { VisualHost } from './view'

type Motion = 'none' | 'swirl' | 'tunnel' | 'ripple' | 'flow' | 'petals'
type Wave = 'circle' | 'scope' | 'twin' | 'stereo' | 'burst' | 'spiral' | 'polygon'
export interface Scene {
  name: string
  zoom: number
  rotation: number
  warp: number
  warpScale: number
  speed: number
  decay: number
  motion: Motion
  amount: number
  hue: number
  spread: number
  saturation: number
  echo: number
  fold: number
  shiftX: number
  shiftY: number
  glow: number
  wave: Wave
  size: number
}

const motions: Motion[] = ['none', 'swirl', 'tunnel', 'ripple', 'flow', 'petals']
const standard: Scene = {
  name: '', zoom: 1.01, rotation: 0, warp: 1, warpScale: 1, speed: 1, decay: 0.97, motion: 'none', amount: 1, hue: 0.6,
  spread: 0.3, saturation: 0.8, echo: 0, fold: 0, shiftX: 0, shiftY: 0, glow: 1.3, wave: 'circle', size: 0.3,
}

export const scenes: Scene[] = ([
  { name: 'Blue Whirlpool', rotation: 0.012, motion: 'swirl', amount: 2, hue: 0.58, spread: 0.16 },
  {
    name: 'Warp Speed', zoom: 1.035, warp: 0.3, decay: 0.965, motion: 'tunnel', amount: 2, hue: 0.62, spread: 0.5, wave: 'burst',
    size: 0.14,
  },
  {
    name: 'Lava Lamp', zoom: 1.003, warp: 3.4, warpScale: 0.6, speed: 0.6, decay: 0.982, motion: 'flow', amount: 1.6, hue: 0.02,
    spread: 0.12, saturation: 0.95, wave: 'scope',
  },
  {
    name: 'Kaleidoscope', zoom: 1.012, rotation: -0.006, warp: 1.6, motion: 'petals', hue: 0.8, spread: 0.6, fold: 6, wave: 'twin',
  },
  {
    name: 'Aurora', zoom: 1.002, warp: 2.2, warpScale: 0.5, speed: 0.5, decay: 0.985, motion: 'flow', amount: 1, hue: 0.42,
    spread: 0.3, shiftY: -1.6, glow: 1.1, wave: 'scope', size: 0.2,
  },
  {
    name: 'Ripple Tank', zoom: 1.008, warp: 0.4, decay: 0.972, motion: 'ripple', amount: 2.4, hue: 0.52, spread: 0.12, echo: 0.3,
    wave: 'circle', size: 0.16,
  },
  {
    name: 'Neon Web', zoom: 0.988, rotation: 0.01, warp: 0.8, decay: 0.968, motion: 'petals', amount: 1.5, hue: 0.88, spread: 0.45,
    echo: 0.4, wave: 'stereo', size: 0.4,
  },
  {
    name: 'Solar Flare', zoom: 1.024, warp: 1.8, warpScale: 1.4, decay: 0.96, motion: 'tunnel', amount: 1, hue: 0.08, spread: 0.08,
    saturation: 0.95, glow: 1.6, wave: 'burst', size: 0.2,
  },
  {
    name: 'Deep Sea', zoom: 1.004, warp: 2.8, warpScale: 0.8, speed: 0.7, decay: 0.98, motion: 'flow', amount: 2, hue: 0.5,
    spread: 0.1, saturation: 0.7, wave: 'spiral', size: 0.3,
  },
  {
    name: 'Crystal Cave', zoom: 1.016, rotation: 0.004, warp: 0.6, motion: 'swirl', amount: -2, hue: 0.7, spread: 0.25,
    saturation: 0.6, echo: 0.5, fold: 8, wave: 'polygon', size: 0.24,
  },
  {
    name: 'Rainbow Road', zoom: 1.02, warp: 0.5, decay: 0.975, motion: 'none', hue: 0, spread: 1, saturation: 0.9, shiftY: 2.4,
    wave: 'scope', size: 0.3,
  },
  {
    name: 'Black Hole', zoom: 0.975, rotation: 0.03, warp: 0.6, decay: 0.97, motion: 'swirl', amount: 3, hue: 0.72, spread: 0.2,
    glow: 1.5, wave: 'circle', size: 0.44,
  },
  {
    name: 'Flower Machine', zoom: 1.01, rotation: 0.008, warp: 1, decay: 0.972, motion: 'petals', amount: 3, hue: 0.92, spread: 0.3,
    fold: 5, wave: 'spiral', size: 0.34,
  },
  {
    name: 'Green Machine', zoom: 1.014, warp: 1.2, warpScale: 2, decay: 0.966, motion: 'ripple', amount: 1, hue: 0.33, spread: 0.08,
    echo: 0.35, wave: 'twin', size: 0.3,
  },
  {
    name: 'Smoke Rings', zoom: 1.018, warp: 2, warpScale: 0.7, speed: 0.8, decay: 0.98, motion: 'flow', amount: 1, hue: 0.6,
    spread: 0.05, saturation: 0.18, glow: 1, wave: 'circle', size: 0.2,
  },
  {
    name: 'Spinning Gem', zoom: 1.006, rotation: 0.02, warp: 0.3, decay: 0.965, motion: 'tunnel', amount: -1, hue: 0.14, spread: 0.7,
    echo: 0.3, wave: 'polygon', size: 0.32,
  },
] satisfies (Partial<Scene> & { name: string })[]).map(scene => ({ ...standard, ...scene }))

export const sceneValues = (scene: Scene) => [
  scene.zoom, scene.rotation, scene.warp, scene.warpScale, scene.speed, scene.decay, motions.indexOf(scene.motion), scene.amount,
  scene.hue, scene.spread, scene.saturation, scene.echo, scene.fold, scene.shiftX, scene.shiftY, scene.glow,
]

function paint(hue: number, saturation: number) {
  return [hue, hue + 2 / 3, hue + 1 / 3].map(base => {
    const wheel = Math.min(1, Math.max(0, Math.abs((base - Math.floor(base)) * 6 - 3) - 1))
    return 1 - saturation + wheel * saturation
  })
}

export interface Moment {
  time: number
  bass: number
  mid: number
  beat: number
}

// Each line is a strip of triangles, 7 numbers a corner: x, y, side of the line, color.
export function sceneLines(scene: Scene, host: VisualHost, moment: Moment, aspect: number, strength: number, pixel: number) {
  const count = 256
  const { time, bass, mid, beat } = moment
  const { sin, cos, PI, max, min } = Math
  const sample = (side: number, i: number) => {
    if (!host.isPlaying) return 0
    const data = host.samples?.[side]
    if (!data || data.length < count * 3) return max(-1, min(1, host.sides[side][i] * 1.5))
    const at = data.length - count * 3 + i * 3
    return max(-1, min(1, (data[at] + data[at + 1] + data[at + 2]) * 0.5))
  }
  const list = <T>(length: number, make: (i: number) => T) => Array.from({ length }, (_, i) => make(i))
  const size = scene.size * (1 + bass * 0.35)
  const shapes: Record<Wave, () => [number, number][][]> = {
    circle: () => [
      list(count + 1, i => {
        const k = i % count
        // Fade the end of the wave into its beginning so the circle closes.
        const mix = max(0, (k - count + 40) / 40)
        const reach = size + (sample(0, k) * (1 - mix) + sample(0, 0) * mix) * 0.22
        const angle = (k / count) * 2 * PI + time * 0.3
        return [cos(angle) * reach, sin(angle) * reach]
      }),
    ],
    scope: () => [scope(0, 0.12 * sin(time * 0.4))],
    twin: () => [scope(0, 0.28), scope(1, -0.28)],
    stereo: () => [
      list(count, i => [
        sample(0, i) * size * 1.7 + cos(time * 0.7 + i * 0.012) * 0.2, sample(1, i) * size * 1.7 + sin(time * 0.9 + i * 0.012) * 0.2,
      ]),
    ],
    burst: () => list(20, band => {
      const angle = (band / 20) * 2 * PI + time * 0.25
      return [size * 0.5, size * 0.5 + host.levels[band] * size * 1.8].map(reach => [cos(angle) * reach, sin(angle) * reach])
    }),
    spiral: () => [
      list(count, i => {
        const k = i / count
        const angle = k * 6 * PI - time * 0.8
        const reach = k * size * 1.6 + sample(0, i) * 0.12
        return [cos(angle) * reach, sin(angle) * reach]
      }),
    ],
    polygon: () => list(3, n => {
      const sides = 3 + ((Math.trunc(time / 6) + n) % 4)
      const reach = size * (0.5 + 0.35 * n) * (1 + beat * 0.3)
      return list(sides + 1, i => {
        const angle = (i / sides) * 2 * PI + time * (n % 2 === 0 ? 0.5 : -0.7)
        return [cos(angle) * reach, sin(angle) * reach]
      })
    }),
  }
  const scope = (side: number, base: number) =>
    list(count, i => {
      const x = (i / (count - 1)) * 2 - 1
      return [x * aspect * 1.05, base + sample(side, i) * size * 1.5 * (1 - x * x * 0.5)] as [number, number]
    })
  const energy = host.isPlaying ? 0.35 + 0.65 * min(1, bass + mid * 0.5) : 0.18
  const width = pixel * (3 + beat * 3)
  return shapes[scene.wave]().map(points =>
    new Float32Array(points.flatMap(([x, y], i) => {
      const [ahead, behind] = [points[min(points.length - 1, i + 1)], points[max(0, i - 1)]]
      const [dx, dy] = [ahead[0] - behind[0], ahead[1] - behind[1]]
      const length = max(0.0001, Math.hypot(dx, dy))
      const [sx, sy] = [(-dy / length) * width, (dx / length) * width]
      const k = i / max(1, points.length - 1)
      const color = [
        ...paint(scene.hue + scene.spread * (sin(k * PI * 2 + time * 0.5) * 0.5 + 0.25 * sin(time * 0.21)), scene.saturation),
        energy * strength,
      ]
      return [(x + sx) / aspect, y + sy, 1, ...color, (x - sx) / aspect, y - sy, -1, ...color]
    })))
}

const header = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec4 frame[10];
uniform float skinFlip;
uniform float skinTall;
uniform sampler2D skinT0;
in vec2 skinSpot;
out vec4 skinColor;
`

export const sceneWarp = `${header}
vec2 moved(vec2 uv, vec4 a, vec4 b, vec4 d) {
  vec2 shape = vec2(frame[0].y, 1.0);
  vec2 p = (uv - 0.5) * shape;
  float r = length(p), angle = atan(p.y, p.x), t = frame[0].x, k = frame[1].w * 60.0;
  float zoom = 1.0 + (a.x - 1.0 + 0.010 * frame[0].z + 0.010 * frame[1].z) * k;
  float turn = a.y * k, amount = b.w * k;
  int motion = int(b.z + 0.5);
  if (motion == 1) turn += amount * 0.014 * (0.7 - r);
  if (motion == 2) zoom += amount * 0.022 * (r - 0.28);
  if (motion == 3) zoom += amount * 0.010 * sin(r * 26.0 - t * 3.2);
  if (motion == 4) p += amount * 0.0032 * vec2(sin(p.y * 7.0 + t * 0.9), cos(p.x * 7.0 - t * 0.7));
  if (motion == 5) turn += amount * 0.010 * sin(angle * 5.0 + t * 0.6);
  p /= max(zoom, 0.5);
  float c = cos(turn), n = sin(turn);
  p = vec2(c * p.x - n * p.y, n * p.x + c * p.y);
  float w = a.z * k * 0.0024 * (0.6 + frame[0].w), q = a.w, u = t * b.x;
  p.x += w * (sin(u * 0.333 + q * (p.x * 5.8 - p.y * 4.3)) + cos(u * 0.753 - q * (p.x * 3.5 + p.y * 5.1)));
  p.y += w * (cos(u * 0.375 - q * (p.x * 4.7 + p.y * 3.9)) + sin(u * 0.825 + q * (p.x * 4.1 - p.y * 5.4)));
  p += d.yz * k * 0.0016;
  return p / shape + 0.5;
}
void main() {
  vec2 uv = mix(moved(skinSpot, frame[2], frame[3], frame[5]), moved(skinSpot, frame[6], frame[7], frame[9]), frame[1].y);
  float keep = pow(mix(frame[3].y, frame[7].y, frame[1].y), frame[1].w * 60.0);
  vec3 color = textureLod(skinT0, uv, 0.0).rgb * keep - 0.0012;
  skinColor = vec4(clamp(color, 0.0, 6.0), 1.0);
}`

export const waveCorners = `#version 300 es
precision highp float;
uniform float skinFlip;
layout(location = 0) in vec3 place;
layout(location = 1) in vec4 color;
out vec4 ink;
out float edge;
void main() {
  gl_Position = vec4(place.x, place.y * skinFlip, 0.0, 1.0);
  ink = color;
  edge = place.z;
}`
export const waveInk = `#version 300 es
precision highp float;
in vec4 ink;
in float edge;
out vec4 skinColor;
void main() {
  float a = 1.0 - abs(edge);
  skinColor = vec4(ink.rgb, ink.a * a * a * (3.0 - 2.0 * a));
}`

export const sceneShow = `${header}
vec3 look(vec2 uv, vec4 c, vec4 d) {
  vec2 shape = vec2(frame[0].y, 1.0), p = (uv - 0.5) * shape;
  if (d.x > 1.0) {
    float part = 6.2831853 / d.x, angle = atan(p.y, p.x) + frame[0].x * 0.05;
    angle = abs(fract(angle / part) - 0.5) * part;
    p = length(p) * vec2(cos(angle), sin(angle));
  }
  vec2 at = p / shape + 0.5;
  vec3 color = textureLod(skinT0, at, 0.0).rgb;
  if (c.w > 0.0) color = mix(color, textureLod(skinT0, vec2(1.0 - at.x, at.y) * 0.5 + 0.25, 0.0).rgb, c.w);
  return 1.0 - exp(-color * d.w * (1.0 + 0.35 * frame[1].z));
}
void main() {
  vec3 color = mix(look(skinSpot, frame[4], frame[5]), look(skinSpot, frame[8], frame[9]), frame[1].y);
  vec2 p = skinSpot - 0.5;
  color *= 1.0 - dot(p, p) * 0.7;
  vec2 place = vec2(gl_FragCoord.x, skinFlip > 0.0 ? skinTall - gl_FragCoord.y : gl_FragCoord.y);
  float grain = fract(sin(dot(place, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
  color = clamp(color + grain / 255.0, 0.0, 1.0);
  skinColor = vec4(color, max(color.r, max(color.g, color.b)));
}`
