import type { SkinVisualizer } from './shader'
import skin from '../../../mac/Assets/Visualizers/skin.json'

const sources = import.meta.glob<string>('../../../mac/Assets/Visualizers/*.metal', {
  query: '?raw',
  import: 'default',
  eager: true,
})
type Options = { name: string; shader: string } & Partial<Pick<SkinVisualizer, 'points' | 'shape' | 'blend' | 'layer'>>

export const classics = (skin.visualizers as Options[]).map(
  ({ name, shader, points, shape, blend, layer }): SkinVisualizer => ({
    name,
    file: shader,
    source: sources[`../../../mac/Assets/Visualizers/${shader}`],
    images: [],
    points: points ?? 0,
    shape: shape ?? 'points',
    blend: blend ?? 'add',
    layer: layer ?? 'canvas',
  }),
)
