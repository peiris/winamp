import { MetalError, Translation } from './metal/translate'

export const largestPoints = 200_000

export interface SkinVisualizer {
  name: string
  file: string
  source: string
  images: ImageBitmap[]
  points: number
  shape: 'points' | 'lines' | 'triangles'
  blend: 'add' | 'over' | 'solid'
  layer: 'canvas' | 'screen'
}

// "lines" leads from a line of the code to the line of the skin's file it came from.
export interface Stage {
  code: string
  lines: number[]
}
export interface ShaderCode {
  picture: [Stage, Stage]
  show: [Stage, Stage]
  dots: [Stage, Stage] | null
}

export const historyRows = 512
export const historyRate = 40
export const soundSize = 84

const start = `
struct Dot { float4 place; float4 color = float4(1); float size = 4; float2 uv = float2(0); };
constexpr sampler smooth(filter::linear, address::mirrored_repeat);
inline float band(constant Sound &sound, float x) {
  float at = clamp(x, 0.0, 1.0) * 19;
  int low = min(18, int(at));
  return mix(sound.levels[low], sound.levels[low + 1], at - low);
}
inline float wave(constant Sound &sound, float x) {
  float at = clamp(x, 0.0, 1.0) * 255;
  int low = min(254, int(at));
  return mix(sound.wave[low], sound.wave[low + 1], at - low);
}
inline float3 color(constant Sound &sound, float x) {
  float at = clamp(x, 0.0, 1.0) * 5;
  int low = min(4, int(at));
  return mix(sound.colors[low].rgb, sound.colors[low + 1].rgb, at - low);
}
inline float3 hue(float x) { return clamp(abs(fract(x + float3(0, 2, 1) / 3) * 6 - 3) - 1, 0.0, 1.0); }
`
const extras = `
constexpr sampler skinRing(filter::linear, s_address::clamp_to_edge, t_address::repeat);
inline float4 skinPast(constant Sound &sound, Pictures from, float x, float seconds) {
  float back = 1 + clamp(seconds, 0.0, 12.6) * ${historyRate};
  float2 at = float2((clamp(x, 0.0, 1.0) * 255 + 0.5) / 256, (sound.newest - back + 0.5) / ${historyRows});
  return from.history.sample(skinRing, at, level(0));
}
inline float2 past(constant Sound &sound, Pictures from, float x, float seconds) { return skinPast(sound, from, x, seconds).rg; }
inline float2 pastWave(constant Sound &sound, Pictures from, float x, float seconds) { return skinPast(sound, from, x, seconds).ba; }
inline float4 camera(constant Sound &sound, float3 at, float3 eye, float3 target) {
  float3 z = normalize(target - eye), x = normalize(cross(float3(0, 1, 0), z)), y = cross(z, x);
  float3 p = float3(dot(at - eye, x), dot(at - eye, y), dot(at - eye, z));
  return float4(p.x * 1.7 / sound.aspect, p.y * 1.7, (p.z - 0.05) * 1.0005, p.z);
}
inline float random(float n) { return fract(sin(n * 12.9898 + 4.1414) * 43758.5453); }
`

const header = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec4 skinData[${soundSize}];
uniform float skinFlip;
uniform float skinTall;
${Array.from({ length: 7 }, (_, i) => `uniform sampler2D skinT${i};`).join('\n')}
`
// Canvases are drawn upside down, so their first row is the top one as in Metal.
export const corners = `#version 300 es
precision highp float;
uniform float skinFlip;
out vec2 skinSpot;
void main() {
  vec2 uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
  skinSpot = uv;
  gl_Position = vec4(uv.x * 2.0 - 1.0, (1.0 - uv.y * 2.0) * skinFlip, 0.0, 1.0);
}`
const place = 'vec2(gl_FragCoord.x, skinFlip > 0.0 ? skinTall - gl_FragCoord.y : gl_FragCoord.y)'

// The Mac app refuses the same words, because its compiler could read files with them.
function reachesFiles(source: string) {
  const joined = source.replace(/\r/g, '\n').replace(/(\\|\?\?\/)[ \t\v\f]*\n+/g, '')
  return /\b(include|include_next|import|embed|module|__has_include|__has_include_next|__has_embed)\b|(#|%:|\?\?=)\s*line\b/.test(
    joined,
  )
}

export function translate(visual: SkinVisualizer): ShaderCode {
  const { file, source, points, shape } = visual
  if (reachesFiles(source)) {
    throw new Error(`${file} can’t use #include, #import, #embed or #line, or those words in a comment`)
  }
  const code = source.replace(/\/\/[^\n]*|\/\*[\s\S]*?\*\//g, ' ')
  const has = (type: string, name: string) => new RegExp(`\\b${type}\\s+${name}\\s*\\(`).test(code)
  // Skins from before these names existed may use them for something else.
  const isNew = /\bPictures\b/.test(code)
  const finishes = isNew && has('float4', 'finish')
  const paints = isNew && has('float4', 'paint')
  if (points && !(isNew && has('Dot', 'point'))) {
    throw new Error(`${file} needs a function Dot point(uint i, constant Sound &sound, Pictures from)`)
  }
  const inputs = 'constant Sound &sound, Pictures from'
  const end = `
float4 skinPicture(float2 uv, ${inputs}) {
  float4 result = float4(visual(uv, sound, ${isNew ? 'from' : 'from.last'}));
  result = select(result, float4(0), isnan(result));
  return ${finishes ? 'clamp(result, -60000.0, 60000.0)' : 'float4(clamp(result.rgb, 0.0, 64.0), 1)'};
}
float4 skinShow(float2 uv, float2 place, ${inputs}) {
  float4 result = ${finishes ? 'float4(finish(uv, sound, from))' : 'float4(from.last.sample(smooth, uv).rgb, 1)'};
  float grain = fract(sin(dot(place, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
  float3 color = clamp(result.rgb + grain / 255, 0.0, 1.0);
  return float4(color, max(max(color.r, max(color.g, color.b)), clamp(result.a - 1, 0.0, 1.0)));
}
${points ? `Dot skinDot(uint i, ${inputs}) { return point(i, sound, from); }` : ''}
${points && paints ? `float4 skinPaint(Dot dot, ${inputs}) { return float4(paint(dot, sound, from)); }` : ''}
`
  let isSkin = true
  try {
    const translation = new Translation()
    translation.add(start + (isNew ? extras : ''), true)
    translation.add(source)
    isSkin = false
    translation.add(end)
    const stage = (entry: string | null, rest: string, main: (name: string) => string): Stage => {
      const made = entry ? translation.write(entry) : { name: '', lines: [] }
      const head = (header + rest).trimEnd().split('\n')
      return {
        code: [...head, ...made.lines.map(({ text }) => text), main(made.name)].join('\n'),
        lines: [...head.map(() => 0), ...made.lines.map(({ line }) => line)],
      }
    }
    const fill = (entry: string, input: string): [Stage, Stage] => [
      { code: corners, lines: [] },
      stage(
        entry,
        'in vec2 skinSpot;\nout vec4 skinColor;',
        name => `void main() {\n  skinBegin();\n  skinColor = ${name}(${input});\n}`,
      ),
    ]
    const picture = fill('skinPicture', 'skinSpot')
    const show = fill('skinShow', `skinSpot, ${place}`)
    if (!points) return { picture, show, dots: null }
    const dot = translation.nameOf('Dot')
    const isRound = shape === 'points'
    const paint = `${dot}(vec4(${place}, gl_FragCoord.zw), dotColor, dotWide, ${isRound ? 'spot' : 'dotSpot'})`
    return {
      picture,
      show,
      dots: [
        stage(
          'skinDot',
          'out vec4 dotColor;\nout vec2 dotSpot;\nout float dotWide;',
          name => `void main() {
  skinBegin();
  ${dot} one = ${name}(uint(gl_VertexID));
  vec4 place = one.f_place;
  if (any(isnan(place)) || isnan(one.f_size) || one.f_size <= 0.0) place = vec4(2.0, 2.0, 2.0, 1.0);
  dotColor = one.f_color;
  dotSpot = one.f_uv;
  dotWide = clamp(one.f_size, 0.0, 200.0);
  gl_PointSize = max(1.0, dotWide);
  gl_Position = vec4(place.x, place.y * skinFlip, place.z * 2.0 - place.w, place.w);
}`,
        ),
        stage(
          paints ? 'skinPaint' : null,
          'in vec4 dotColor;\nin vec2 dotSpot;\nin float dotWide;\nout vec4 skinColor;',
          name =>
            `void main() {
  ${paints ? 'skinBegin();' : ''}
  vec4 color = dotColor;
${isRound ? '  vec2 spot = vec2(gl_PointCoord.x, skinFlip > 0.0 ? gl_PointCoord.y : 1.0 - gl_PointCoord.y);' : ''}
${
  paints
    ? `  color = ${name}(${paint});`
    : isRound
      ? `  float soft = clamp((length(spot - 0.5) - 0.5) * dotWide + 1.0, 0.0, 1.0);
  color.a *= dotWide < 2.0 ? min(1.0, dotWide) : 1.0 - soft * soft * (3.0 - 2.0 * soft);`
      : ''
}
${isRound ? '  if (color.a <= 0.01) discard;' : ''}
  skinColor = color;
}`,
        ),
      ],
    }
  } catch (error) {
    if (!(error instanceof MetalError)) throw new Error(`${file}: ${error instanceof Error ? error.message : error}`)
    const line = isSkin ? error.line : source.split('\n').length
    throw new Error(line ? `${file} line ${line}: ${error.message}` : `${file}: ${error.message}`)
  }
}

// What the graphics driver says about the translated code, with the line in the skin's file.
export function explain(file: string, log: string, lines: number[]) {
  const match = /ERROR: \d+:(\d+): ([^\n]+)/.exec(log)
  if (!match) return `${file}: ${log.split('\n')[0] || 'the graphics driver can’t run it'}`
  const line = lines[Number(match[1]) - 1]
  return `${file}${line ? ` line ${line}` : ''}: ${match[2].replace(/(\w)_\d+\b/g, '$1')}`
}

export function shaderProblem(visual: SkinVisualizer) {
  try {
    translate(visual)
    return null
  } catch (error) {
    return (error as Error).message
  }
}
