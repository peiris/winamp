import { rect, type R } from './geometry'
import { cg, Color, ramp, sample, saved } from './gfx'
import { bands as allBands } from './spectrum'
import { app } from './state'
import { skin, theme } from './theme'

export function drawScope(r: R, style?: number, color: number | null = null) {
  const { prefs } = app
  if (prefs.visual === 2) return
  const isWave = (style ?? prefs.visual) === 1
  const art = theme.paint('spectrum', null, r, { colors: ['spectrum'], state: () => ({ mode: isWave ? 'wave' : 'bars' }) })
  if (!theme.keepsStandard(art, 'spectrum')) return
  if (isWave) drawWave(r, color)
  else drawBars(r, color)
}

const inkOf = (color: number | null, standard: number) => (color === null ? skin(standard, 'spectrum') : Color.hex(color)).css

function drawWave(r: R, color: number | null) {
  const { wave } = app.spectrum
  const ink = inkOf(color, 0xffffff)
  const style = app.prefs.scopeStyle
  if (!style) {
    cg.beginPath()
    wave.forEach((sample, i) => cg.lineTo(r.x + (i * r.w) / (wave.length - 1), r.midY - (sample * r.h) / 2))
    cg.lineWidth = 1
    cg.lineJoin = 'round'
    cg.strokeStyle = ink
    cg.stroke()
    return
  }
  const width = r.h > 40 ? 1.5 : 1
  const count = Math.max(2, Math.floor(r.w / (width * (style === 'dots' ? 1.5 : 1))))
  cg.fillStyle = ink
  for (let i = 0; i < count; i++) {
    const sample = wave[Math.floor((i * (wave.length - 1)) / (count - 1))]
    const x = r.x + (i * (r.w - width)) / (count - 1)
    const y = r.midY - (sample * r.h) / 2
    if (style === 'dots') cg.fillRect(x, Math.min(r.maxY - width, y - width / 2), width, width)
    else cg.fillRect(x, Math.min(y, r.midY) - 0.25, width, Math.abs(y - r.midY) + 0.5)
  }
}

const strongest = (values: Float32Array, from: number, to: number) => {
  let most = 0
  for (let i = Math.floor(from); i < Math.floor(to); i++) most = Math.max(most, values[i])
  return most
}

function drawBars(r: R, color: number | null) {
  const { prefs, spectrum } = app
  const thin = !!prefs.thinBands
  const compact = r.h === 30
  const gap = thin || r.h <= 40 ? 1 : 1.5
  const bands = thin ? Math.min(75, Math.floor((r.w + 1) / 2)) : compact ? 18 : allBands
  const source = thin ? spectrum.fine[0].map((v, i) => Math.max(v, spectrum.fine[1][i])) : spectrum.levels
  const tops = thin ? spectrum.finePeaks : spectrum.peaks
  const step = (r.w + gap) / bands
  const pitch = compact ? 2.5 : Math.max(2, Math.floor(r.h / 36))
  const rows = Math.floor(r.h / pitch) - (pitch >= 3 ? 1 : 0)
  const coloring = color === null && prefs.analyzerColors
  const body = new Path2D()
  const markers = new Path2D()
  const bars: [R, number][] = []
  for (let column = 0; column < bands; column++) {
    // The compact display has 18 columns. Include all 20 bands even here.
    const from = Math.floor((column * source.length) / bands)
    const to = Math.floor(((column + 1) * source.length) / bands)
    let x = r.x + column * step
    let width = Math.max(1, step - gap)
    if (thin) [x, width] = [Math.round(x), Math.floor(width)]
    const count = Math.round(rows * strongest(source, from, to))
    if (coloring && count > 0) bars.push([rect(x, r.maxY - count * pitch, width, count * pitch), count / Math.max(1, rows)])
    for (let j = 0; j < count; j++) body.rect(x, r.maxY - pitch + 1 - j * pitch, width, pitch - 1)
    const peak = Math.round(rows * strongest(tops, from, to))
    if (peak > 0 && !prefs.hidePeaks) markers.rect(x, r.maxY - pitch + 1 - peak * pitch, width, pitch - 1)
  }
  const standard = color === null ? theme.content.meter : []
  const meter = (standard.length || !coloring ? standard : [0xed1e00, 0xe9a600, 0xf4e800, 0x53e600, 0x00e000]).map(c =>
    Color.hex(c))
  if (coloring && meter.length) {
    saved(() => {
      cg.clip(body)
      for (const [bar, level] of bars) {
        cg.fillStyle = coloring === 'fire' ? ramp(rect(bar.x, bar.y, bar.w, r.h), meter) : sample(meter, 1 - level).css
        cg.fillRect(bar.x, bar.y, bar.w, bar.h)
      }
    })
  } else {
    // Keep the gradient fixed to the meter so each level has the same
    // color as bars rise and fall, in both the player and visualizer.
    cg.fillStyle = meter.length ? ramp(r, meter) : inkOf(color, 0xd6e6ff)
    cg.fill(body)
  }
  cg.fillStyle = inkOf(color, 0xffffff)
  cg.fill(markers)
}
