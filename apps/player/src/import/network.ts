import weightsUrl from '../../../mac/Assets/SkinEnhancer.bin?url'
import { unxz } from './xz'

// The network is Real-ESRGAN's RealESRGAN_x4plus_anime_6B, trained further by Winamp for the Mac.
// See apps/mac/Assets/Real-ESRGAN-License.txt.
// The file holds its layers in order: a 16 bit scale for each output, 8 bit weights, then 16 bit biases.
const unpackedSize = 4_479_116
export const side = 256
const strip = 128
const blocks = 6

interface Layer {
  inputs: number
  outputs: number
  weights: number
  biases: number
}
interface Area {
  top: number
  rows: number
}
interface Step {
  pipeline: GPUComputePipeline
  group: GPUBindGroup
  size: [number, number, number]
}
interface Style {
  same?: boolean
  double?: boolean
  bend?: boolean
  base?: boolean
  fromFloat?: boolean
  toFloat?: boolean
}

function fromHalf(value: number) {
  const sign = value & 0x8000 ? -1 : 1
  const power = (value >> 10) & 31
  const part = value & 1023
  return power === 0 ? sign * part * 2 ** -24 : sign * (1 + part / 1024) * 2 ** (power - 15)
}

const range = (count: number) => Array.from({ length: count }, (_, i) => i)
const grid = (rows: number, columns: number, line: (row: number, column: number) => string) =>
  range(rows).flatMap(row => range(columns).map(column => line(row, column))).join('\n')

// How many pixels one step handles at once, and how many steps share a group: across, down and in groups of
// four channels. An Apple GPU runs the network in a third of the time it takes with smaller groups.
const across = 4
const down = 2
const group = [4, 4, 8]

const convolution = (half: boolean, { same, double, bend, base, fromFloat, toFloat }: Style) => `
${half ? 'enable f16;' : ''}
alias F = ${half ? 'f16' : 'f32'};
alias V = vec4<F>;
struct Facts {
  width: u32, height: u32,
  inputs: u32, outputs: u32,
  inStride: u32, outStride: u32,
  outOffset: u32, weights: u32,
  biases: u32, inTop: u32,
  outTop: u32, rows: u32,
}
@group(0) @binding(0) var<uniform> facts: Facts;
@group(0) @binding(1) var<storage, read> weights: array<mat4x4<F>>;
@group(0) @binding(2) var<storage, read> biases: array<V>;
@group(0) @binding(3) var<storage, read_write> made: array<${toFloat ? 'vec4<f32>' : 'V'}>;
${same ? '' : `@group(0) @binding(4) var<storage, read> source: array<${fromFloat ? 'vec4<f32>' : 'V'}>;`}
${base ? '@group(0) @binding(5) var<storage, read> under: array<V>;' : ''}

@compute @workgroup_size(${group.join()})
fn main(@builtin(global_invocation_id) id: vec3u) {
  let left = i32(id.x * ${across});
  let top = i32(id.y * ${down} + facts.outTop);
  if (id.y * ${down} >= facts.rows || id.x * ${across} >= facts.width || id.z >= facts.outputs) { return; }
  let width = i32(facts.width);
  let height = i32(facts.height);
  ${range(across + 2).map(column => `
  let x${column} = left + ${column - 1};
  let sx${column} = u32(clamp(x${column}, 0, width - 1))${double ? ' / 2' : ''};`).join('')}
  ${range(down + 2).map(row => `
  let y${row} = top + ${row - 1};
  let sy${row} = (u32(clamp(y${row}, 0, height - 1))${double ? ' / 2' : ''} - facts.inTop) * facts.width${
    double ? ' / 2' : ''};`).join('')}
  ${grid(down + 2, across + 2, (row, column) => `
  let place${row}${column} = (sy${row} + sx${column}) * facts.inStride;
  let share${row}${column} = select(F(0), F(1),
    x${column} >= 0 && x${column} < width && y${row} >= 0 && y${row} < height);`)}
  ${grid(down, across, (row, column) => `var sum${row}${column} = V(0);`)}
  let start = facts.weights + id.z * facts.inputs * 9;
  for (var i = 0u; i < facts.inputs; i++) {
    ${grid(down + 2, across + 2, (row, column) =>
      `let v${row}${column} = V(${same ? 'made' : 'source'}[place${row}${column} + i]) * share${row}${column};`)}
    ${grid(3, 3, (y, x) => `
    let w${y}${x} = weights[start + i * 9 + ${y * 3 + x}];
    ${grid(down, across, (row, column) => `sum${row}${column} += w${y}${x} * v${row + y}${column + x};`)}`)}
  }
  let bias = biases[facts.biases + id.z];
  ${grid(down, across, (row, column) => `
  if (id.y * ${down} + ${row} < facts.rows) {
    var value = sum${row}${column} + bias;
    ${bend ? 'value = select(value * F(0.2), value, value > V(0));' : ''}
    let pixel = (id.y * ${down} + ${row}) * facts.width + id.x * ${across} + ${column};
    ${base ? 'value = under[pixel * facts.inStride + id.z] + value * F(0.2);' : ''}
    made[pixel * facts.outStride + facts.outOffset + id.z] = ${toFloat ? 'vec4<f32>(value)' : 'value'};
  }`)}
}`

const sum = (half: boolean) => `
${half ? 'enable f16;' : ''}
alias F = ${half ? 'f16' : 'f32'};
struct Facts { count: u32, stride: u32, width: u32, share: f32 }
@group(0) @binding(0) var<uniform> facts: Facts;
@group(0) @binding(1) var<storage, read_write> made: array<vec4<F>>;
@group(0) @binding(2) var<storage, read_write> kept: array<vec4<F>>;
@compute @workgroup_size(16, 16)
fn main(@builtin(global_invocation_id) id: vec3u) {
  let pixel = id.y * facts.width + id.x;
  for (var i = 0u; i < 16; i++) {
    let value = kept[pixel * 16 + i] + made[pixel * facts.stride + i] * F(facts.share);
    kept[pixel * 16 + i] = value;
    made[pixel * facts.stride + i] = value;
  }
}`

export class Network {
  private steps: Step[][] = []
  private pipelines = new Map<string, GPUComputePipeline>()
  private isBroken = false

  private constructor(
    private readonly device: GPUDevice,
    private readonly half: boolean,
    private readonly input: GPUBuffer,
    private readonly output: GPUBuffer,
    private readonly result: GPUBuffer,
  ) {}

  static async open(): Promise<Network | null> {
    const adapter = await navigator.gpu?.requestAdapter({ powerPreference: 'high-performance' })
    if (!adapter || adapter.info?.isFallbackAdapter) return null
    const half = adapter.features.has('shader-f16') && typeof Float16Array !== 'undefined'
    const device = await adapter.requestDevice({ requiredFeatures: half ? ['shader-f16'] : [] })
    try {
      const response = await fetch(weightsUrl)
      if (!response.ok) throw new Error('The network could not be loaded')
      const data = unxz(new Uint8Array(await response.arrayBuffer()), unpackedSize)
      const { STORAGE, COPY_DST, COPY_SRC, MAP_READ } = GPUBufferUsage
      const large = side * 4
      const input = device.createBuffer({ size: side * side * 16, usage: STORAGE | COPY_DST })
      const output = device.createBuffer({ size: large * large * 16, usage: STORAGE | COPY_SRC })
      const result = device.createBuffer({ size: large * large * 16, usage: MAP_READ | COPY_DST })
      const network = new Network(device, half, input, output, result)
      void device.lost.then(() => (network.isBroken = true))
      device.pushErrorScope('out-of-memory')
      device.pushErrorScope('validation')
      await network.build(data)
      const invalid = await device.popErrorScope()
      const full = await device.popErrorScope()
      if (invalid || full) throw new Error((invalid ?? full)!.message)
      return network
    } catch (error) {
      device.destroy()
      throw error
    }
  }
  close() {
    this.device.destroy()
  }

  private numbers(values: Float32Array<ArrayBuffer>) {
    const data = this.half ? new Float16Array(values) : values
    const buffer = this.device.createBuffer({
      size: data.byteLength, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST,
    })
    this.device.queue.writeBuffer(buffer, 0, data)
    return buffer
  }

  private async build(data: Uint8Array) {
    const { device, half } = this
    const view = new DataView(data.buffer)
    const layers: Layer[] = []
    const matrices = new Float32Array(data.length + 4096)
    const offsets = new Float32Array(8192)
    let [at, weightEnd, biasEnd] = [0, 0, 0]
    const read = (from: number, to: number) => {
      const inputs = Math.ceil(from / 4)
      const outputs = Math.ceil(to / 4)
      const layer = { inputs, outputs, weights: weightEnd / 16, biases: biasEnd / 4 }
      const steps = at + to * 2
      for (let o = 0; o < to; o++) {
        const scale = fromHalf(view.getUint16(at + o * 2, true))
        for (let i = 0; i < from; i++) {
          for (let k = 0; k < 9; k++) {
            const matrix = ((o >> 2) * inputs + (i >> 2)) * 9 + k
            matrices[weightEnd + matrix * 16 + (i & 3) * 4 + (o & 3)] =
              view.getInt8(steps + (o * from + i) * 9 + k) * scale
          }
        }
        offsets[biasEnd + o] = fromHalf(view.getUint16(steps + to * from * 9 + o * 2, true))
      }
      at = steps + to * from * 9 + to * 2
      weightEnd += inputs * outputs * 9 * 16
      biasEnd += outputs * 4
      layers.push(layer)
    }
    read(3, 64)
    for (let i = 0; i < blocks * 3; i++) for (let n = 0; n < 5; n++) read(64 + 32 * n, n < 4 ? 32 : 64)
    for (let i = 0; i < 4; i++) read(64, 64)
    read(64, 3)
    if (at !== data.length) throw new Error('The network does not fit its file')
    const weights = this.numbers(matrices.slice(0, weightEnd))
    const biases = this.numbers(offsets.slice(0, biasEnd))

    const vector = half ? 8 : 16
    const store = (pixels: number, channels: number) =>
      device.createBuffer({ size: pixels * channels * vector, usage: GPUBufferUsage.STORAGE })
    const uniform = (values: number[], share?: number) => {
      const bytes = new DataView(new ArrayBuffer(Math.ceil(values.length / 4) * 16))
      values.forEach((value, i) => bytes.setUint32(i * 4, value, true))
      if (share !== undefined) bytes.setFloat32(12, share, true)
      const buffer = device.createBuffer({
        size: bytes.byteLength, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
      })
      device.queue.writeBuffer(buffer, 0, bytes)
      return buffer
    }
    const whole = side * side
    const pair = [store(whole, 48), store(whole, 48)]
    const kept = store(whole, 16)
    const first = store(whole, 16)
    const doubled = store(whole * 4, 16)
    const strips = [store(side * 4 * (strip + 4), 16), store(side * 4 * (strip + 2), 16)]

    const pipeline = async (key: string, code: string) => {
      const found = this.pipelines.get(key)
      if (found) return found
      const module = device.createShaderModule({ code })
      const made = await device.createComputePipelineAsync({ layout: 'auto', compute: { module, entryPoint: 'main' } })
      this.pipelines.set(key, made)
      return made
    }
    const all: Area = { top: 0, rows: side }
    const convolve = async (
      layer: Layer, source: GPUBuffer, target: GPUBuffer, style: Style,
      { inStride = 16, outStride = 16, outOffset = 0, width = side, from = all, to = all } = {},
    ): Promise<Step> => {
      const made = await pipeline(JSON.stringify(style), convolution(half, style))
      const facts = uniform([
        width, width, layer.inputs, layer.outputs, inStride, outStride, outOffset, layer.weights, layer.biases,
        from.top, to.top, to.rows,
      ])
      const buffers: [number, GPUBuffer][] = [[0, facts], [1, weights], [2, biases], [3, target]]
      if (!style.same) buffers.push([4, source])
      if (style.base) buffers.push([5, source])
      return {
        pipeline: made,
        group: device.createBindGroup({
          layout: made.getBindGroupLayout(0),
          entries: buffers.map(([binding, buffer]) => ({ binding, resource: { buffer } })),
        }),
        size: [
          Math.ceil(width / across / group[0]), Math.ceil(to.rows / down / group[1]),
          Math.ceil(layer.outputs / group[2]),
        ],
      }
    }
    const add = async (made: GPUBuffer, base: GPUBuffer, stride: number, share: number): Promise<Step> => {
      const adder = await pipeline('sum', sum(half))
      const facts = uniform([side * side, stride, side, 0], share)
      return {
        pipeline: adder,
        group: device.createBindGroup({
          layout: adder.getBindGroupLayout(0),
          entries: [facts, made, base].map((buffer, binding) => ({ binding, resource: { buffer } })),
        }),
        size: [side / 16, side / 16, 1],
      }
    }

    let next = 0
    const take = () => layers[next++]
    const start = take()
    this.steps.push([
      await convolve(start, this.input, first, { fromFloat: true }, { inStride: 1 }),
      await convolve(start, this.input, kept, { fromFloat: true }, { inStride: 1 }),
      await convolve(start, this.input, pair[0], { fromFloat: true }, { inStride: 1, outStride: 48 }),
    ])
    let current = 0
    for (let block = 0; block < blocks; block++) {
      for (let part = 0; part < 3; part++) {
        const now = pair[current]
        const steps: Step[] = []
        for (let i = 0; i < 4; i++) {
          steps.push(await convolve(
            take(), now, now, { same: true, bend: true },
            { inStride: 48, outStride: 48, outOffset: 16 + 8 * i },
          ))
        }
        current = 1 - current
        steps.push(await convolve(take(), now, pair[current], { base: true }, { inStride: 48, outStride: 48 }))
        if (part === 2) steps.push(await add(pair[current], kept, 48, 0.2))
        this.steps.push(steps)
      }
    }
    this.steps.push([
      await convolve(take(), pair[current], kept, {}, { inStride: 48 }),
      await add(kept, first, 16, 1),
      await convolve(
        take(), kept, doubled, { double: true, bend: true }, { width: side * 2, to: { top: 0, rows: side * 2 } },
      ),
    ])
    const [up, last, final] = [take(), take(), take()]
    const large = side * 4
    for (let top = 0; top < large; top += strip) {
      const grown = (by: number): Area => {
        const start = Math.max(0, top - by)
        return { top: start, rows: Math.min(large, top + strip + by) - start }
      }
      const [wide, near, own] = [grown(2), grown(1), grown(0)]
      this.steps.push([
        await convolve(
          up, doubled, strips[0], { double: true, bend: true },
          { width: large, from: { top: 0, rows: side * 2 }, to: wide },
        ),
        await convolve(last, strips[0], strips[1], { bend: true }, { width: large, from: wide, to: near }),
        await convolve(
          final, strips[1], this.output, { toFloat: true },
          { width: large, outStride: 1, outOffset: top * large, from: near, to: own },
        ),
      ])
    }
  }

  async run(pixels: Float32Array<ArrayBuffer>): Promise<Float32Array | null> {
    if (this.isBroken) return null
    const { device, output, result } = this
    device.queue.writeBuffer(this.input, 0, pixels)
    for (const steps of this.steps) {
      const encoder = device.createCommandEncoder()
      const pass = encoder.beginComputePass()
      for (const { pipeline, group, size } of steps) {
        pass.setPipeline(pipeline)
        pass.setBindGroup(0, group)
        pass.dispatchWorkgroups(...size)
      }
      pass.end()
      device.queue.submit([encoder.finish()])
    }
    const encoder = device.createCommandEncoder()
    encoder.copyBufferToBuffer(output, 0, result, 0, result.size)
    device.queue.submit([encoder.finish()])
    try {
      await result.mapAsync(GPUMapMode.READ)
    } catch {
      this.isBroken = true
      return null
    }
    const values = new Float32Array(result.getMappedRange().slice(0))
    result.unmap()
    return values
  }
}
