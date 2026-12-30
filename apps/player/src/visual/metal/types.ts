export type Base = 'bool' | 'char' | 'uchar' | 'short' | 'ushort' | 'int' | 'uint' | 'half' | 'float'

export interface Field {
  name: string
  type: Type
  standard: string | null
}
export interface Struct {
  name: string
  code: string
  fields: Field[]
}
export type Type = { key: string } & (
  | { kind: 'number'; base: Base; size: number }
  | { kind: 'matrix'; columns: number; rows: number }
  | { kind: 'struct'; struct: Struct }
  | { kind: 'array'; of: Type; count: number }
  | { kind: 'pointer'; to: Type }
  | { kind: 'void' | 'texture' | 'pictures' | 'images' | 'sampler' | 'sound' }
)
export type NumberType = Extract<Type, { kind: 'number' }>

const numbers = new Map<string, NumberType>()
export function number(base: Base, size = 1): NumberType {
  const key = base + (size > 1 ? size : '')
  let type = numbers.get(key)
  if (!type) numbers.set(key, (type = { key, kind: 'number', base, size }))
  return type
}
export const matrix = (columns: number, rows: number): Type => ({
  key: `float${columns}x${rows}`,
  kind: 'matrix',
  columns,
  rows,
})
export const array = (of: Type, count: number): Type => ({ key: `${of.key}[${count}]`, kind: 'array', of, count })
export const pointer = (to: Type): Type => ({ key: `${to.key} *`, kind: 'pointer', to })
const plain = <K extends 'void' | 'texture' | 'pictures' | 'images' | 'sampler' | 'sound'>(kind: K, key: string) => ({
  key,
  kind,
})
export const nothing: Type = plain('void', 'void')
export const texture: Type = plain('texture', 'texture2d<float>')
export const pictures: Type = plain('pictures', 'Pictures')
export const images: Type = plain('images', 'array<texture2d<float>, 4>')
export const sampler: Type = plain('sampler', 'sampler')
export const sound: Type = plain('sound', 'Sound')

const aliases: Record<string, Base> = {
  long: 'int',
  ulong: 'uint',
  bfloat: 'half',
  size_t: 'uint',
  ptrdiff_t: 'int',
  int8_t: 'char',
  uint8_t: 'uchar',
  int16_t: 'short',
  uint16_t: 'ushort',
  int32_t: 'int',
  uint32_t: 'uint',
  int64_t: 'int',
  uint64_t: 'uint',
}
const bases = 'bool|char|uchar|short|ushort|int|uint|half|float|long|ulong|bfloat'
const vectorName = new RegExp(`^(?:packed_)?(${bases})([234])?$`)

export function named(name: string): Type | null {
  if (name === 'void') return nothing
  if (name === 'sampler') return sampler
  if (Object.hasOwn(aliases, name)) return number(aliases[name])
  const vector = vectorName.exec(name)
  if (vector) return number(aliases[vector[1]] ?? (vector[1] as Base), Number(vector[2] ?? 1))
  const grid = /^(?:packed_)?(?:float|half)([234])x([234])$/.exec(name)
  return grid ? matrix(Number(grid[1]), Number(grid[2])) : null
}

export const isFloat = (base: Base) => base === 'float' || base === 'half'
export const isUnsigned = (base: Base) => base === 'uint' || base === 'ushort' || base === 'uchar'
export const isNarrow = (base: Base) => ['char', 'uchar', 'short', 'ushort'].includes(base)
export const promoted = (base: Base): Base => (base === 'bool' || isNarrow(base) ? 'int' : base)

export function numberCode({ base, size }: NumberType) {
  const kind = base === 'bool' ? 'b' : isFloat(base) ? '' : isUnsigned(base) ? 'u' : 'i'
  if (size > 1) return `${kind}vec${size}`
  return kind === 'b' ? 'bool' : kind === '' ? 'float' : kind === 'u' ? 'uint' : 'int'
}
