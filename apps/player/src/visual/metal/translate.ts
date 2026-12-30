import { builtins, constants, helpers, untranslated, wholeConstants } from './builtins'
import { MetalError, numberValue } from './tokens'
import { Syntax, type Declarator, type Expression, type FunctionNode, type Statement, type TypeNode } from './syntax'
import {
  array,
  images,
  isFloat,
  isNarrow,
  isUnsigned,
  matrix,
  named,
  nothing,
  number,
  numberCode,
  pictures,
  pointer,
  promoted,
  sampler,
  sound,
  texture,
  type Base,
  type NumberType,
  type Struct,
  type Type,
} from './types'

export { MetalError } from './tokens'

interface Sampling {
  linear: boolean
  pixels: boolean
  across: string
  down: string
}
type Part = string | { index: string }
interface Value {
  type: Type
  text: string
  isConst?: boolean
  constant?: number
  parts?: Part[]
  isLocked?: boolean
  isGlobal?: boolean
  hasEffects?: boolean
  texture?: number
  sampling?: Sampling
  sound?: { at: number; count: number; isWide: boolean }
  target?: Value
  offset?: Value
  name?: string
}
interface Routine {
  id: number
  node: FunctionNode
  owner: Struct | null
}
interface Line {
  text: string
  line: number
}
interface Made {
  name: string
  result: Type
  lines: Line[]
  uses: Set<Made>
  helpers: Set<string>
  globals: Set<Global>
}
interface Global {
  name: string
  text: string
  first: string | null
  uses: Set<Made>
  helpers: Set<string>
  globals: Set<Global>
}
type Bindings = Map<string, Type | number>

const soundFields = [
  'time',
  'step',
  'aspect',
  'beat',
  'bass',
  'mid',
  'treble',
  'level',
  'width',
  'height',
  'position',
  'duration',
]
const soundLists: Record<string, { at: number; count: number; isWide: boolean }> = {
  levels: { at: 12, count: 20, isWide: false },
  peaks: { at: 32, count: 20, isWide: false },
  wave: { at: 52, count: 256, isWide: false },
  colors: { at: 77, count: 6, isWide: true },
}
const soundEnd = ['newest', 'hasCover', 'points', 'spare']
const pictureNames = ['last', 'history', 'cover']
const float = number('float')
const whole = number('int')
const truth = number('bool')

const letters = 'xyzw'
const ranges: Record<string, [string, string]> = {
  uchar: ['0.0', '255.0'],
  ushort: ['0.0', '65535.0'],
  char: ['-128.0', '127.0'],
  short: ['-32768.0', '32767.0'],
}
const spell = (name: string) => name.replace(/_+/g, '_').replace(/^_|_$/g, '').replace(/^gl_/i, '') || 'x'
const floatText = (value: number) => {
  if (!Number.isFinite(value)) return value > 0 ? 'uintBitsToFloat(0x7F800000u)' : 'uintBitsToFloat(0xFF800000u)'
  const text = String(value)
  return /[.e]/.test(text) ? text : text + '.0'
}
const numberText = (value: number, base: Base) => {
  if (base === 'bool') return value ? 'true' : 'false'
  if (isUnsigned(base)) return `${value >>> 0}u`
  if (!isFloat(base) && value === -2147483648) return '(-2147483647 - 1)'
  const text = isFloat(base) ? floatText(value) : String(value)
  return value < 0 || Object.is(value, -0) ? `(${text})` : text
}
const narrowed = (value: number, base: Base) => {
  if (base === 'bool') return value ? 1 : 0
  if (isFloat(base)) return value
  const cut = Math.trunc(value)
  if (base === 'uchar') return cut & 255
  if (base === 'ushort') return cut & 65535
  if (base === 'char') return (cut << 24) >> 24
  if (base === 'short') return (cut << 16) >> 16
  return base === 'uint' ? cut >>> 0 : cut | 0
}

export class Translation {
  private readonly syntax = new Syntax()
  private readonly aliases = new Map<string, Type>([
    ['Sound', sound],
    ['Pictures', pictures],
  ])
  private readonly structs = new Map<string, Struct>()
  private readonly methods = new Map<Struct, Routine[]>()
  private readonly structCode: string[] = []
  private readonly wrapped = new Map<string, string>()
  private readonly routines = new Map<string, Routine[]>()
  private readonly globals = new Map<string, { value: Value; global: Global | null }>()
  private readonly made = new Map<string, Made | null>()
  private count = 0

  private scopes: Map<string, Value>[] = []
  private lines: Line[] = []
  private bindings: Bindings = new Map()
  private result: Type = nothing
  private self: Struct | null = null
  private loops = 0
  private switches = 0
  private user: Pick<Made, 'uses' | 'helpers' | 'globals'> = { uses: new Set(), helpers: new Set(), globals: new Set() }

  add(source: string, isStart = false) {
    const declarations = this.syntax.read(source)
    const added: Routine[] = []
    for (const declaration of declarations) {
      if (declaration.kind === 'function') added.push(this.register(declaration, null))
      else if (declaration.kind === 'alias') this.aliases.set(declaration.name, this.type(declaration.type))
      else if (declaration.kind === 'struct') this.struct(declaration)
      else if (declaration.kind === 'enum') {
        let value = -1
        for (const item of declaration.items) {
          value = item.value ? this.constant(item.value) : value + 1
          const made = { type: whole, text: numberText(value, 'int'), constant: value, isConst: true }
          this.globals.set(`${declaration.name}::${item.name}`, { value: made, global: null })
          if (!declaration.isScoped) this.globals.set(item.name, { value: made, global: null })
        }
        if (declaration.name) this.aliases.set(declaration.name, whole)
      } else this.global(declaration.type, declaration.names, isStart)
    }
    if (isStart) return
    for (const routine of added) {
      const { node } = routine
      const isLater =
        node.generics.length > 0 ||
        node.inputs.some(
          ({ type, name }) =>
            type.name === 'sampler' ||
            type.name === 'auto' ||
            name.indirect === '*' ||
            (name.sizes.length > 0 && name.indirect !== '&'),
        )
      if (node.body && !isLater) this.make(routine, null, new Map(), node.line)
    }
  }

  private wrong(message: string, line: number): never {
    throw new MetalError(message, line)
  }

  private register(node: FunctionNode, owner: Struct | null) {
    const list = owner ? (this.methods.get(owner) ?? []) : (this.routines.get(node.name) ?? [])
    if (owner) this.methods.set(owner, list)
    else this.routines.set(node.name, list)
    const shape = (routine: FunctionNode) =>
      routine.inputs
        .map(({ type, name }) => {
          const inputs = type.inputs
            .map(input => ('text' in input ? input.text : 'name' in input ? input.name : ''))
            .join()
          const known = this.aliases.get(type.name)?.key ?? named(type.name)?.key ?? type.name
          return `${known}<${inputs}>${name.indirect === '*' || name.sizes.length ? '*' : ''}`
        })
        .join() + routine.generics.length
    const old = list.findIndex(other => other.node.name === node.name && shape(other.node) === shape(node))
    if (old >= 0 && list[old].node.body && node.body) this.wrong(`redefinition of '${node.name}'`, node.line)
    const routine: Routine = { id: ++this.count, node, owner }
    if (old < 0) list.push(routine)
    else if (node.body) {
      list[old].node = node
      return list[old]
    }
    return routine
  }

  private struct(node: {
    name: string
    fields: { type: TypeNode; name: Declarator }[]
    methods: FunctionNode[]
    line: number
  }) {
    if (this.structs.has(node.name)) this.wrong(`redefinition of '${node.name}'`, node.line)
    const struct: Struct = { name: node.name, code: `${spell(node.name)}_${++this.count}`, fields: [] }
    for (const { type, name } of node.fields) {
      if (name.indirect === '*') this.wrong('pointers inside a struct can’t be translated for the web', name.line)
      const fieldType = this.sized(this.type(type), name)
      if (fieldType.kind === 'sampler')
        this.wrong('samplers inside a struct can’t be translated for the web', name.line)
      if (struct.fields.some(field => field.name === name.name))
        this.wrong(`duplicate member '${name.name}'`, name.line)
      const standard = name.first ? this.solid(this.initial(name.first, fieldType), name.line) : null
      struct.fields.push({ name: name.name, type: fieldType, standard })
    }
    this.structs.set(node.name, struct)
    this.aliases.set(node.name, { key: struct.name, kind: 'struct', struct })
    const fields = struct.fields
      .filter(({ type }) => !this.isUnseen(type))
      .map(({ name, type }) => `  ${this.code(type)} ${this.field(name)};`)
    this.structCode.push(`struct ${struct.code} {\n${fields.join('\n') || '  int empty;'}\n};`)
    for (const method of node.methods) this.register(method, struct)
  }

  private isUnseen(type: Type) {
    return type.kind === 'sound' || type.kind === 'pictures' || type.kind === 'images' || type.kind === 'sampler'
  }
  private field(name: string) {
    return 'f_' + spell(name)
  }

  private global(type: TypeNode, names: Declarator[], isStart: boolean) {
    for (const name of names) {
      if (!type.isConst && type.space !== 'constant') {
        this.wrong('program scope variable must reside in constant address space', name.line)
      }
      if (!isStart && this.globals.get(name.name)) this.wrong(`redefinition of '${name.name}'`, name.line)
      const uses = { uses: new Set<Made>(), helpers: new Set<string>(), globals: new Set<Global>() }
      this.user = uses
      const base = this.type(type)
      if (base.kind === 'sampler') {
        this.globals.set(name.name, { value: this.sampler(name.first), global: null })
        continue
      }
      if (name.indirect)
        this.wrong('pointers and references outside a function can’t be translated for the web', name.line)
      if (!name.first) this.wrong(`default initialization of an object of const type 'const ${base.key}'`, name.line)
      const first = this.initial(name.first, this.sized(base, name, name.first))
      const code = `${spell(name.name)}_${++this.count}`
      if (first.constant !== undefined) {
        this.globals.set(name.name, { value: { ...first, isLocked: true }, global: null })
        continue
      }
      const text = this.solid(first, name.line)
      const declared = `${this.code(first.type)} ${code}`
      const global: Global = {
        name: code,
        text: first.isConst ? `const ${declared} = ${text};` : `${declared};`,
        first: first.isConst ? null : text,
        ...uses,
      }
      const value: Value = {
        type: first.type,
        text: code,
        parts: [code],
        isLocked: true,
        isGlobal: true,
        isConst: first.isConst,
        name: name.name,
      }
      this.globals.set(name.name, { value, global })
    }
  }

  // Types

  private type(node: TypeNode): Type {
    const { name, inputs, line } = node
    const bound = this.bindings.get(name)
    if (bound !== undefined && typeof bound !== 'number') return bound
    const known = this.aliases.get(name) ?? named(name)
    if (known) return known
    const inner = (n: number) => {
      const input = inputs[n]
      if (!input || !('inputs' in input) || 'kind' in input) this.wrong(`expected a type in '${name}<…>'`, line)
      return this.type(input)
    }
    const size = (n: number) => {
      const input = inputs[n]
      if (!input) this.wrong(`too few template arguments for '${name}'`, line)
      if ('kind' in input) return this.constant(input)
      const value = this.bindings.get(input.name)
      return typeof value === 'number' ? value : this.wrong(`expected a number in '${name}<…>'`, line)
    }
    if (name === 'texture2d') {
      const kind = inner(0)
      if (kind.kind !== 'number' || !isFloat(kind.base)) {
        this.wrong('only texture2d<float> and texture2d<half> can be translated for the web', line)
      }
      return texture
    }
    if (name === 'vec') {
      const kind = inner(0)
      if (kind.kind !== 'number') this.wrong('invalid vector element type', line)
      return number(kind.base, size(1))
    }
    if (name === 'matrix') return matrix(size(1), size(2))
    if (name === 'array') {
      const kind = inner(0)
      return kind.kind === 'texture' ? images : array(kind, size(1))
    }
    this.wrong(name === 'auto' ? "'auto' is not allowed here" : `unknown type name '${name}'`, line)
  }

  private sized(base: Type, name: Declarator, first: Expression | null = null): Type {
    let type = base
    for (let i = name.sizes.length - 1; i >= 0; i--) {
      const size = name.sizes[i]
      let count = 0
      if (size) count = this.constant(size)
      else if (i === 0 && first?.kind === 'list') count = first.items.length
      else if (i === 0 && first) return this.value(first).type
      if (count < 1) this.wrong(`array '${name.name}' needs a size above 0`, name.line)
      type = array(type, count)
    }
    return type
  }

  private code(type: Type): string {
    switch (type.kind) {
      case 'number':
        return numberCode(type)
      case 'matrix':
        return type.columns === type.rows ? `mat${type.columns}` : `mat${type.columns}x${type.rows}`
      case 'struct':
        return type.struct.code
      case 'array':
        return `${this.element(type.of)}[${type.count}]`
      case 'texture':
        return 'int'
      case 'void':
        return 'void'
      default:
        throw new MetalError(`'${type.key}' can’t be stored`)
    }
  }
  // GLSL ES 3.00 has no arrays of arrays, so an inner array sits in a struct.
  private element(type: Type): string {
    if (type.kind !== 'array') return this.code(type)
    let name = this.wrapped.get(type.key)
    if (!name) {
      const inner = this.code(type)
      name = `row_${++this.count}`
      this.wrapped.set(type.key, name)
      this.structCode.push(`struct ${name} {\n  ${inner} v;\n};`)
    }
    return name
  }
  private same(a: Type, b: Type) {
    return a.key === b.key
  }

  // Values

  private solid(value: Value, line: number): string {
    if (value.type.kind === 'pointer') this.wrong('a pointer can’t be used as a value on the web', line)
    if (value.sound && value.type.kind === 'array') {
      return `${this.code(value.type)}(${Array.from({ length: value.type.count }, (_, i) => this.at(value, i, line).text).join(', ')})`
    }
    if (this.isUnseen(value.type))
      this.wrong(`'${value.type.key}' can’t be copied, pass it on as '${this.advice(value.type)}'`, line)
    return value.text
  }
  private advice(type: Type) {
    return type.kind === 'sound' ? 'constant Sound &sound' : type.kind === 'pictures' ? 'Pictures from' : type.key
  }

  private zero(type: Type, line: number): string {
    if (type.kind === 'number') {
      return type.size > 1 ? `${numberCode(type)}(${numberText(0, type.base)})` : numberText(0, type.base)
    }
    if (type.kind === 'matrix') return `${this.code(type)}(0.0)`
    if (type.kind === 'texture') return '0'
    if (type.kind === 'array') {
      const one = this.wrap(this.zero(type.of, line), type.of)
      return `${this.code(type)}(${Array(type.count).fill(one).join(', ')})`
    }
    if (type.kind === 'struct') return this.fields(type.struct, [], line)
    return this.wrong(`'${type.key}' needs a value`, line)
  }
  private wrap(text: string, type: Type) {
    return type.kind === 'array' ? `${this.element(type)}(${text})` : text
  }
  private hasStandard(type: Type): boolean {
    if (type.kind === 'array') return this.hasStandard(type.of)
    return (
      type.kind === 'struct' &&
      type.struct.fields.some(field => field.standard !== null || this.hasStandard(field.type))
    )
  }
  private fields(struct: Struct, items: Expression[], line: number) {
    if (items.length > struct.fields.length) this.wrong('excess elements in struct initializer', line)
    const texts: string[] = []
    struct.fields.forEach(({ type, standard }, i) => {
      const item = items[i]
      if (this.isUnseen(type)) {
        if (item && !this.same(this.value(item).type, type)) this.wrong(`expected '${type.key}' here`, item.line)
        return
      }
      texts.push(item ? this.solid(this.initial(item, type), item.line) : (standard ?? this.zero(type, line)))
    })
    return `${struct.code}(${texts.join(', ') || '0'})`
  }

  private initial(node: Expression, type: Type): Value {
    if (node.kind !== 'list') return this.convert(this.value(node), type, node.line)
    const { items, line } = node
    if (type.kind === 'array') {
      if (items.length > type.count) this.wrong('excess elements in array initializer', line)
      if (items.length === 1 && items[0].kind !== 'list' && type.of.kind !== 'array') {
        const only = this.value(items[0])
        if (this.same(only.type, type)) return only
      }
      const values = items.map(item => this.initial(item, type.of))
      const zero = values.length < type.count ? this.zero(type.of, line) : ''
      const texts = Array.from({ length: type.count }, (_, i) =>
        this.wrap(values[i] ? this.solid(values[i], line) : zero, type.of),
      )
      return { type, text: `${this.code(type)}(${texts.join(', ')})`, isConst: values.every(value => value.isConst) }
    }
    if (type.kind === 'struct') {
      if (items.length === 1 && items[0].kind !== 'list') {
        const mark = this.lines.length
        const only = this.value(items[0])
        if (this.same(only.type, type)) return only
        this.lines.length = mark
      }
      return { type, text: this.fields(type.struct, items, line) }
    }
    if (!items.length) {
      const base = type.kind === 'number' && type.size === 1 ? { constant: 0 } : {}
      return { type, text: this.zero(type, line), isConst: true, ...base }
    }
    if (items.length === 1) return this.initial(items[0], type)
    return this.build(type, items, line)
  }

  private build(type: Type, items: Expression[], line: number): Value {
    if (type.kind === 'struct') return { type, text: this.fields(type.struct, items, line) }
    if (type.kind === 'array') return this.initial({ kind: 'list', items, line }, type)
    if (type.kind === 'sampler') return this.sampler({ kind: 'list', items, line })
    if (type.kind !== 'number' && type.kind !== 'matrix') this.wrong(`'${type.key}' can’t be made here`, line)
    if (!items.length) return this.initial({ kind: 'list', items, line }, type)
    const values = items.map(item =>
      item.kind === 'list' ? this.wrong('unexpected { } list', item.line) : this.value(item),
    )
    const isConst = values.every(value => value.isConst)
    const failed = () => {
      const from = values.length === 1 ? values[0].type.key : ''
      this.wrong(
        from
          ? `no matching conversion for functional-style cast from '${from}' to '${type.key}'`
          : `no matching constructor for initialization of '${type.key}'`,
        line,
      )
    }
    if (type.kind === 'matrix') {
      if (values.length === 1) {
        const [only] = values
        if (only.type.kind === 'number' && only.type.size === 1) {
          return { type, text: `${this.code(type)}(${this.convert(only, float, line).text})`, isConst }
        }
        return only.type.kind === 'matrix' && this.same(only.type, type) ? only : failed()
      }
      const isColumns = values.length === type.columns
      const texts = values.map(value => {
        const wanted = number('float', isColumns ? type.rows : 1)
        if (value.type.kind !== 'number' || value.type.size !== wanted.size) return failed()
        return this.convert(value, wanted, line).text
      })
      if (!isColumns && values.length !== type.columns * type.rows) failed()
      return { type, text: `${this.code(type)}(${texts.join(', ')})`, isConst }
    }
    if (values.length === 1) {
      const [only] = values
      if (only.type.kind !== 'number' || (only.type.size !== type.size && only.type.size !== 1)) return failed()
      return this.convert(only, type, line)
    }
    let total = 0
    const texts = values.map(value => {
      if (value.type.kind !== 'number') return failed()
      total += value.type.size
      return this.convert(value, number(type.base, value.type.size), line).text
    })
    if (total !== type.size) failed()
    return {
      type,
      text: `${numberCode(type)}(${texts.join(', ')})`,
      isConst,
      hasEffects: values.some(value => value.hasEffects),
    }
  }

  private convert(value: Value, to: Type, line: number): Value {
    const from = value.type
    if (this.same(from, to)) return value
    if (from.kind === 'number' && to.kind === 'number') {
      if (from.size !== to.size && from.size !== 1) {
        this.wrong(`cannot convert '${from.key}' to '${to.key}'`, line)
      }
      const single = this.rebase(value, to.base)
      if (from.size === to.size) return single
      const { isConst, hasEffects } = single
      return { type: to, text: `${numberCode(to)}(${single.text})`, isConst, hasEffects }
    }
    if (from.kind === 'pictures' && to.kind === 'texture') return { type: texture, text: '0', texture: 0 }
    if (from.kind === 'matrix' && to.kind === 'matrix' && from.columns === to.columns && from.rows === to.rows)
      return value
    return this.wrong(`cannot convert '${from.key}' to '${to.key}'`, line)
  }
  private rebase(value: Value, base: Base): Value {
    const from = value.type as NumberType
    if (from.base === base) return value
    const type = number(base, from.size)
    const { isConst, hasEffects } = value
    if (value.constant !== undefined) {
      const range = isFloat(from.base) && Object.hasOwn(ranges, base) ? ranges[base].map(Number) : [-Infinity, Infinity]
      const constant = narrowed(Math.min(range[1], Math.max(range[0], value.constant)), base)
      return { type, text: numberText(constant, base), constant, isConst: true }
    }
    const code = numberCode(type)
    let { text } = value
    // Metal keeps a float that doesn't fit at the nearest whole number that does.
    if (isFloat(from.base) && Object.hasOwn(ranges, base)) {
      const [least, most] = ranges[base]
      return { type, text: `${code}(clamp(${text}, ${least}, ${most}))`, isConst, hasEffects }
    }
    if (numberCode(from) !== code) {
      if (base === 'uint' && isFloat(from.base)) text = `max(${text}, 0.0)`
      text = `${code}(${text})`
    }
    const isFitting =
      from.base === 'bool' ||
      (from.base === 'uchar' && base.endsWith('short')) ||
      (from.base === 'char' && base === 'short')
    if (isNarrow(base) && !isFitting) text = this.cut(text, base)
    return { type, text, isConst, hasEffects }
  }
  private cut(text: string, base: Base) {
    if (base === 'uchar') return `(${text} & 255u)`
    if (base === 'ushort') return `(${text} & 65535u)`
    return base === 'char' ? `((${text} << 24) >> 24)` : `((${text} << 16) >> 16)`
  }

  private constant(node: Expression) {
    const { constant } = this.value(node)
    return constant ?? this.wrong('expression is not an integral constant expression', node.line)
  }

  private find(name: string): Value | null {
    for (let i = this.scopes.length - 1; i >= 0; i--) {
      const found = this.scopes[i].get(name)
      if (found) return found
      if (i === 0 && this.self) {
        const field = this.self.fields.find(item => item.name === name)
        const owner = this.scopes[0].get('*this')
        if (field && owner) return this.member(owner, name, 0)
      }
    }
    const bound = this.bindings.get(name)
    if (typeof bound === 'number')
      return { type: whole, text: numberText(bound, 'int'), constant: bound, isConst: true }
    const known = this.globals.get(name)
    if (!known) return null
    if (known.global) this.user.globals.add(known.global)
    return known.value
  }

  private value(node: Expression): Value {
    const { line } = node
    switch (node.kind) {
      case 'number':
        return this.literal(node.text, line)
      case 'truth':
        return { type: truth, text: String(node.value), constant: node.value ? 1 : 0, isConst: true }
      case 'name':
        return this.named(node.name, node.space, line)
      case 'before':
        return this.before(node.mark, node.of, line)
      case 'after': {
        const value = this.place(this.value(node.of), line)
        if (value.type.kind !== 'number' || value.type.base === 'bool')
          this.wrong(`cannot increment value of type '${value.type.key}'`, line)
        return { type: value.type, text: `(${value.text}${node.mark})`, hasEffects: true }
      }
      case 'both': {
        const a = this.value(node.a)
        const b = this.value(node.b)
        if (node.mark !== ',') return this.both(node.mark, a, b, line)
        if (!a.hasEffects) return b
        return { type: b.type, text: `(${a.text}, ${this.solid(b, line)})`, hasEffects: true }
      }
      case 'assign':
        return this.assign(node.mark, node.a, node.b, line)
      case 'choose':
        return this.choose(this.value(node.test), node.a, node.b, line)
      case 'call':
        return this.call(node)
      case 'make':
        return this.build(this.type(node.type), node.inputs, line)
      case 'cast':
        return this.cast(this.type(node.type), node.of, line)
      case 'bits':
        return this.bits(this.type(node.type), this.value(node.of), line)
      case 'member':
        return this.member(this.value(node.of), node.name, line)
      case 'index':
        return this.at(this.value(node.of), this.value(node.at), line)
      case 'list':
        return this.wrong('unexpected { } list', line)
    }
  }

  private literal(text: string, line: number): Value {
    const value = numberValue(text)
    const isHex = /^0[xb]/i.test(text)
    const suffix = isHex ? (/[uUlL]+$/.exec(text)?.[0] ?? '') : (/[a-zA-Z]+$/.exec(text)?.[0] ?? '')
    if (!Number.isFinite(value) || (suffix && !/^([fFhH]|[uU]?[lL]{0,2}|[lL]{1,2}[uU]|bf|BF)$/.test(suffix))) {
      this.wrong(`invalid number '${text}'`, line)
    }
    const isReal = !isHex && (/[.]|\de/i.test(text) || /^[fFhH]$/.test(suffix))
    if (isReal)
      return {
        type: number(/h/i.test(suffix) ? 'half' : 'float'),
        text: floatText(value),
        constant: value,
        isConst: true,
      }
    const base = /u/i.test(suffix) || value > 2147483647 ? 'uint' : 'int'
    return { type: number(base), text: numberText(value, base), constant: value, isConst: true }
  }

  private named(name: string, space: string, line: number): Value {
    if (space.startsWith('numeric_limits:')) return this.limit(space.slice(15), name, line)
    const local =
      space === '' || space === 'metal'
        ? this.find(name)
        : (this.globals.get(`${space}::${name}`)?.value ?? this.find(name))
    if (local) return local
    if (name === 'this' && this.self)
      this.wrong("'this' can’t be translated for the web, write the member's name alone", line)
    if (Object.hasOwn(constants, name)) return { type: float, text: constants[name], isConst: true }
    if (Object.hasOwn(wholeConstants, name)) {
      const constant = wholeConstants[name]
      const type = number(name === 'UINT_MAX' ? 'uint' : 'int')
      return { type, text: numberText(constant, type.base), constant, isConst: true }
    }
    if (this.routines.has(name) || Object.hasOwn(builtins, name))
      this.wrong(`function '${name}' needs ( ) after its name`, line)
    return this.wrong(`use of undeclared identifier '${name}'`, line)
  }
  private limit(type: string, name: string, line: number): Value {
    const isReal = type === 'float' || type === 'half'
    const known: Record<string, string> = {
      max: type === 'half' ? 'HALF_MAX' : isReal ? 'FLT_MAX' : type === 'uint' ? 'UINT_MAX' : 'INT_MAX',
      min: type === 'half' ? 'HALF_MIN' : isReal ? 'FLT_MIN' : 'INT_MIN',
      epsilon: type === 'half' ? 'HALF_EPSILON' : 'FLT_EPSILON',
      infinity: 'INFINITY',
      quiet_NaN: 'NAN',
    }
    if (name === 'lowest') return this.negative(this.limit(type, 'max', line))
    if (type === 'uint' && name === 'min') return this.literal('0u', line)
    return known[name]
      ? this.named(known[name], '', line)
      : this.wrong(`no member named '${name}' in numeric_limits`, line)
  }
  private negative(value: Value): Value {
    const type = value.type as NumberType
    if (value.constant !== undefined) {
      const constant = narrowed(-value.constant, type.base)
      return { type, text: numberText(constant, type.base), constant, isConst: true }
    }
    return { type, text: `(-${value.text})`, isConst: value.isConst, hasEffects: value.hasEffects }
  }

  private single(value: Value, line: number): Value {
    if (value.type.kind !== 'number' || value.type.size !== 1) {
      this.wrong(`value of type '${value.type.key}' is not contextually convertible to 'bool'`, line)
    }
    return this.rebase(value, 'bool')
  }

  private before(mark: string, of: Expression, line: number): Value {
    const value = this.value(of)
    if (mark === '*') {
      if (value.type.kind === 'array') return this.at(value, 0, line)
      if (value.type.kind !== 'pointer')
        this.wrong(`indirection requires pointer operand ('${value.type.key}' invalid)`, line)
      return this.at(value, 0, line)
    }
    if (mark === '&') {
      if (!value.parts && !value.sound && !this.isUnseen(value.type))
        this.wrong('cannot take the address of an rvalue', line)
      return { type: pointer(value.type), text: '', target: value }
    }
    const { type } = value
    if (mark === '++' || mark === '--') {
      this.place(value, line)
      if (type.kind !== 'number' || type.base === 'bool')
        this.wrong(`cannot increment value of type '${type.key}'`, line)
      return { type, text: `(${mark}${value.text})`, hasEffects: true }
    }
    if (type.kind === 'matrix' && (mark === '-' || mark === '+'))
      return { ...value, parts: undefined, text: `(${mark}${value.text})` }
    if (type.kind !== 'number') this.wrong(`invalid argument type '${type.key}' to unary expression`, line)
    if (mark === '!') {
      const { isConst, hasEffects } = value
      const test = this.rebase(value, 'bool')
      if (test.constant !== undefined)
        return { type: truth, text: String(!test.constant), constant: test.constant ? 0 : 1, isConst }
      return {
        type: number('bool', type.size),
        text: type.size > 1 ? `not(${test.text})` : `(!${test.text})`,
        isConst,
        hasEffects,
      }
    }
    const lifted = this.rebase(value, type.size === 1 || type.base === 'bool' ? promoted(type.base) : type.base)
    if (mark === '-') return this.negative(lifted)
    if (mark === '+') return { ...lifted, parts: undefined }
    if (isFloat(type.base)) this.wrong(`invalid argument type '${type.key}' to unary expression`, line)
    if (lifted.constant !== undefined) {
      const constant = narrowed(~lifted.constant, (lifted.type as NumberType).base)
      return { ...lifted, constant, text: numberText(constant, (lifted.type as NumberType).base) }
    }
    return { type: lifted.type, text: `(~${lifted.text})`, isConst: value.isConst, hasEffects: value.hasEffects }
  }

  private common(values: Value[], line: number, what: string): NumberType {
    let size = 1
    let base: Base | null = null
    let vector: Base | null = null
    const rank = (one: Base) => ['int', 'uint', 'half', 'float'].indexOf(promoted(one))
    for (const { type } of values) {
      if (type.kind !== 'number') this.wrong(what, line)
      if (type.size > 1) {
        if (size > 1 && size !== type.size) this.wrong(what, line)
        size = type.size
        if (!vector || rank(type.base) > rank(vector)) vector = type.base
      }
      if (!base || rank(type.base) > rank(base)) base = type.base
    }
    const highest = promoted(base ?? 'float')
    if (!vector) return number(highest)
    if (isFloat(highest) && !isFloat(vector)) return number(highest, size)
    return number(vector === 'bool' ? highest : vector, size)
  }

  private both(mark: string, a: Value, b: Value, line: number): Value {
    const what = `invalid operands to binary expression ('${a.type.key}' and '${b.type.key}')`
    const isConst = Boolean(a.isConst && b.isConst)
    const hasEffects = a.hasEffects || b.hasEffects
    const pair = { isConst, hasEffects }
    if (a.type.kind === 'array') return this.both(mark, { type: pointer(a.type.of), text: '', target: a }, b, line)
    if (a.type.kind === 'pointer' && b.type.kind === 'number' && (mark === '+' || mark === '-')) {
      const step = mark === '-' ? this.negative(this.convert(b, whole, line)) : this.convert(b, whole, line)
      return { ...a, offset: a.offset ? this.both('+', a.offset, step, line) : step }
    }
    if (a.type.kind === 'matrix' || b.type.kind === 'matrix') return this.grid(mark, a, b, what, line, pair)
    if (a.type.kind !== 'number' || b.type.kind !== 'number') this.wrong(what, line)
    if (mark === '&&' || mark === '||') {
      if (a.type.size === 1 && b.type.size === 1) {
        const [one, two] = [this.single(a, line), this.single(b, line)]
        if (one.constant !== undefined && two.constant !== undefined) {
          const constant = mark === '&&' ? one.constant & two.constant : one.constant | two.constant
          return { type: truth, text: String(Boolean(constant)), constant, isConst: true }
        }
        return { type: truth, text: `(${one.text} ${mark} ${two.text})`, ...pair }
      }
      const type = number('bool', Math.max(a.type.size, b.type.size))
      const helper = mark === '&&' ? 'and' : 'or'
      return {
        type,
        text: this.help(helper, [this.convert(a, type, line).text, this.convert(b, type, line).text]),
        hasEffects,
      }
    }
    const isShift = mark === '<<' || mark === '>>'
    const isWhole = isShift || ['&', '|', '^', '%'].includes(mark)
    if (isWhole && (isFloat(a.type.base) || isFloat(b.type.base))) this.wrong(what, line)
    if (isShift) {
      const kind = a.type.size === 1 ? promoted(a.type.base) : a.type.base
      const one = this.rebase(a, kind)
      const type = number(kind, Math.max(a.type.size, b.type.size))
      if (one.constant !== undefined && b.constant !== undefined) {
        const constant = narrowed(
          mark === '<<'
            ? one.constant << b.constant
            : isUnsigned(kind)
              ? one.constant >>> b.constant
              : one.constant >> b.constant,
          kind,
        )
        return { type, text: numberText(constant, kind), constant, isConst: true }
      }
      const left = this.convert(one, type, line).text
      const text = `(${left} ${mark} ${this.rebase(b, promoted(b.type.base)).text})`
      return { type, text: isNarrow(kind) && mark === '<<' ? this.cut(text, kind) : text, ...pair }
    }
    const isTest = ['==', '!=', '<', '>', '<=', '>='].includes(mark)
    const isBoolean = a.type.base === 'bool' && b.type.base === 'bool' && (mark === '==' || mark === '!=')
    const type = isBoolean ? number('bool', Math.max(a.type.size, b.type.size)) : this.common([a, b], line, what)
    const [one, two] = [this.rebase(a, type.base), this.rebase(b, type.base)]
    if (one.constant !== undefined && two.constant !== undefined && (!isFloat(type.base) || isTest)) {
      const [x, y] = [one.constant, two.constant]
      const results: Record<string, number> = {
        '+': x + y,
        '-': x - y,
        '*': Math.imul(x, y),
        '/': y ? x / y : 0,
        '%': y ? x % y : 0,
        '&': x & y,
        '|': x | y,
        '^': x ^ y,
        '==': Number(x === y),
        '!=': Number(x !== y),
        '<': Number(x < y),
        '>': Number(x > y),
        '<=': Number(x <= y),
        '>=': Number(x >= y),
      }
      const base = isTest ? 'bool' : type.base
      const constant = narrowed(results[mark], base)
      return { type: number(base), text: numberText(constant, base), constant, isConst: true }
    }
    if (isTest) {
      if (type.size === 1) return { type: truth, text: `(${one.text} ${mark} ${two.text})`, ...pair }
      const names: Record<string, string> = {
        '==': 'equal',
        '!=': 'notEqual',
        '<': 'lessThan',
        '>': 'greaterThan',
        '<=': 'lessThanEqual',
        '>=': 'greaterThanEqual',
      }
      const texts = [one, two].map(value => this.convert(value, type, line).text)
      return { type: number('bool', type.size), text: `${names[mark]}(${texts.join(', ')})`, ...pair }
    }
    if (mark === '%' && !isUnsigned(type.base)) {
      return {
        type,
        text: this.help('rem', [this.convert(one, type, line).text, this.convert(two, type, line).text]),
        hasEffects,
      }
    }
    const text = `(${one.text} ${mark} ${two.text})`
    return {
      type,
      text: isNarrow(type.base) && ['+', '-', '*'].includes(mark) ? this.cut(text, type.base) : text,
      ...pair,
    }
  }

  private grid(mark: string, a: Value, b: Value, what: string, line: number, rest: Partial<Value>): Value {
    const [one, two] = [a, b].map(value => (value.type.kind === 'number' ? this.rebase(value, 'float') : value))
    const text = `(${one.text} ${mark} ${two.text})`
    const [x, y] = [one.type, two.type]
    if (x.kind === 'matrix' && y.kind === 'matrix') {
      if (mark === '*' && x.columns === y.rows) return { type: matrix(y.columns, x.rows), text, ...rest }
      if ((mark === '+' || mark === '-') && this.same(x, y)) return { type: x, text, ...rest }
    } else if (x.kind === 'matrix' && y.kind === 'number') {
      if (y.size === 1 && (mark === '*' || mark === '/')) return { type: x, text, ...rest }
      if (mark === '*' && y.size === x.columns) return { type: number('float', x.rows), text, ...rest }
    } else if (x.kind === 'number' && y.kind === 'matrix' && mark === '*') {
      if (x.size === 1) return { type: y, text, ...rest }
      if (x.size === y.rows) return { type: number('float', y.columns), text, ...rest }
    }
    return this.wrong(what, line)
  }

  private place(value: Value, line: number) {
    if (value.isLocked) {
      this.wrong(
        `cannot assign to variable '${value.name ?? value.text}' with const-qualified type 'const ${value.type.key}'`,
        line,
      )
    }
    if (!value.parts) this.wrong('expression is not assignable', line)
    return value
  }

  private assign(mark: string, left: Expression, right: Expression, line: number): Value {
    const target = this.value(left)
    if (target.type.kind === 'pointer')
      this.wrong('pointers that change can’t be translated for the web, use an index', line)
    const a = this.place(target, line)
    const { type } = a
    if (!mark) {
      const b = this.initial(right, type)
      return { type, text: `(${a.text} = ${this.solid(b, line)})`, hasEffects: true, parts: a.parts }
    }
    const b = this.value(right)
    const whole = this.both(mark, a, b, line)
    const isPlain =
      this.same(whole.type, type) && whole.text.startsWith(`(${a.text} ${mark} `) && whole.text.endsWith(')')
    if (isPlain) {
      return {
        type,
        text: `(${a.text} ${mark}= ${whole.text.slice(a.text.length + mark.length + 3, -1)})`,
        hasEffects: true,
        parts: a.parts,
      }
    }
    if (a.hasEffects) this.wrong('this assignment can’t be translated for the web, split it in two', line)
    return { type, text: `(${a.text} = ${this.convert(whole, type, line).text})`, hasEffects: true, parts: a.parts }
  }

  private choose(test: Value, left: Expression, right: Expression, line: number): Value {
    const [a, b] = [this.value(left), this.value(right)]
    const what = `incompatible operand types ('${a.type.key}' and '${b.type.key}')`
    const hasEffects = test.hasEffects || a.hasEffects || b.hasEffects
    if (test.type.kind === 'number' && test.type.size > 1) return this.pick(b, a, test, line)
    const { text, constant } = this.single(test, line)
    if (a.type.kind === 'number' && b.type.kind === 'number') {
      const type = this.same(a.type, b.type) ? a.type : this.common([a, b], line, what)
      if (constant !== undefined && a.constant !== undefined && b.constant !== undefined)
        return this.convert(constant ? a : b, type, line)
      const texts = [a, b].map(value => this.convert(value, type, line).text)
      return { type, text: `(${text} ? ${texts[0]} : ${texts[1]})`, hasEffects }
    }
    const isTexture = [a, b].every(({ type }) => type.kind === 'texture' || type.kind === 'pictures')
    const [one, two] = isTexture ? [this.convert(a, texture, line), this.convert(b, texture, line)] : [a, b]
    if (!this.same(one.type, two.type)) this.wrong(what, line)
    if (this.isUnseen(one.type) && one.type.kind !== 'sampler') return one
    if (one.type.kind === 'array' || one.type.kind === 'pointer' || one.type.kind === 'sampler') {
      this.wrong(`'?' between two of '${one.type.key}' can’t be translated for the web, use 'if'`, line)
    }
    return { type: one.type, text: `(${text} ? ${one.text} : ${two.text})`, hasEffects }
  }
  private pick(a: Value, b: Value, test: Value, line: number): Value {
    if (test.type.kind !== 'number') this.wrong("no matching function for call to 'select'", line)
    const pair =
      a.type.kind === 'number' && this.same(a.type, b.type)
        ? a.type
        : this.common([a, b], line, "no matching function for call to 'select'")
    const size = Math.max(pair.size, test.type.size)
    if (pair.size > 1 && test.type.size > 1 && pair.size !== test.type.size)
      this.wrong("no matching function for call to 'select'", line)
    const type = number(pair.base, size)
    const texts = [a, b].map(value => this.convert(value, type, line).text)
    const hasEffects = a.hasEffects || b.hasEffects || test.hasEffects
    const condition = this.convert(this.rebase(test, 'bool'), number('bool', test.type.size), line).text
    if (test.type.size === 1) return { type, text: `(${condition} ? ${texts[1]} : ${texts[0]})`, hasEffects }
    return { type, text: this.help('pick', [...texts, condition]), hasEffects }
  }

  private cast(type: Type, of: Expression, line: number): Value {
    const value = this.value(of)
    if (type.kind === 'void') return { type, text: value.hasEffects ? value.text : '', hasEffects: value.hasEffects }
    if (
      value.type.kind === 'number' &&
      type.kind === 'number' &&
      value.type.size !== type.size &&
      value.type.size !== 1
    ) {
      this.wrong(`cannot convert '${value.type.key}' to '${type.key}'`, line)
    }
    return { ...this.convert(value, type, line), parts: undefined }
  }
  private bits(type: Type, value: Value, line: number): Value {
    const from = value.type
    if (from.kind === 'number' && type.kind === 'number' && from.size === type.size) {
      const { hasEffects } = value
      if (isFloat(from.base) && from.base === 'float' && ['uint', 'int'].includes(type.base)) {
        return {
          type,
          text: `${type.base === 'uint' ? 'floatBitsToUint' : 'floatBitsToInt'}(${value.text})`,
          hasEffects,
        }
      }
      if (type.base === 'float' && ['uint', 'int'].includes(from.base)) {
        return {
          type,
          text: `${from.base === 'uint' ? 'uintBitsToFloat' : 'intBitsToFloat'}(${value.text})`,
          hasEffects,
        }
      }
      if (from.base === type.base || (['uint', 'int'].includes(from.base) && ['uint', 'int'].includes(type.base))) {
        return this.rebase(value, type.base)
      }
    }
    return this.wrong(`as_type from '${from.key}' to '${type.key}' can’t be translated for the web`, line)
  }

  private member(of: Value, name: string, line: number): Value {
    const value = of.type.kind === 'pointer' ? this.at(of, 0, line) : of
    const { type } = value
    const missing = () => this.wrong(`no member named '${name}' in '${type.key}'`, line)
    if (type.kind === 'sound') {
      const list = Object.hasOwn(soundLists, name) ? soundLists[name] : null
      if (list) {
        return {
          type: array(list.isWide ? number('float', 4) : float, list.count),
          text: '',
          sound: list,
          isLocked: true,
          isGlobal: true,
          name: 'sound',
        }
      }
      const slot = soundFields.includes(name)
        ? soundFields.indexOf(name)
        : soundEnd.includes(name)
          ? 332 + soundEnd.indexOf(name)
          : missing()
      return { type: float, text: `skinData[${slot >> 2}].${letters[slot & 3]}`, isLocked: true, name: 'sound' }
    }
    if (type.kind === 'pictures') {
      const index = pictureNames.indexOf(name)
      if (index >= 0) return { type: texture, text: String(index), texture: index }
      return name === 'images' ? { type: images, text: '' } : missing()
    }
    if (type.kind === 'struct') {
      const field = type.struct.fields.find(item => item.name === name) ?? missing()
      if (this.isUnseen(field.type)) return { type: field.type, text: '' }
      return this.inside(value, field.type, `.${this.field(name)}`)
    }
    if (type.kind === 'matrix' && name === 'columns') return value
    if (type.kind !== 'number') return missing()
    if (type.size === 1) return this.wrong(`member reference base type '${type.key}' is not a structure or union`, line)
    const set = /^[xyzw]{1,4}$/.test(name) ? 'xyzw' : /^[rgba]{1,4}$/.test(name) ? 'rgba' : missing()
    if ([...name].some(letter => set.indexOf(letter) >= type.size))
      this.wrong(`vector component access exceeds type '${type.key}'`, line)
    const result = this.inside(value, number(type.base, name.length), `.${name}`)
    if (new Set(name).size < name.length) result.parts = undefined
    return result
  }
  private inside(value: Value, type: Type, tail: string): Value {
    const { isLocked, isGlobal, hasEffects, isConst, name } = value
    return {
      type,
      text: value.text + tail,
      parts: value.parts ? [...value.parts, tail] : undefined,
      isLocked,
      isGlobal,
      hasEffects,
      isConst,
      name,
    }
  }

  private at(of: Value, place: Value | number, line: number): Value {
    let index: Value =
      typeof place === 'number' ? { type: whole, text: String(place), constant: place, isConst: true } : place
    if (index.type.kind !== 'number' || index.type.size !== 1 || isFloat(index.type.base))
      this.wrong('array subscript is not an integer', line)
    if (index.type.base === 'bool') index = this.rebase(index, 'int')
    if (of.type.kind === 'pointer') {
      const { target } = of
      if (!target) this.wrong('this pointer can’t be followed on the web', line)
      if (of.offset) index = this.both('+', of.offset, this.rebase(index, 'int'), line)
      if (this.same(of.type.to, target.type)) {
        return index.constant === 0 ? target : this.wrong('this pointer holds one value, not a list', line)
      }
      return this.at(target, index, line)
    }
    const { type } = of
    if (of.sound && type.kind === 'array') {
      const { at, isWide } = of.sound
      const locked = { isLocked: true, name: 'sound' }
      if (isWide) {
        const text =
          index.constant === undefined ? `${at} + ${this.rebase(index, 'int').text}` : String(at + index.constant)
        return { type: type.of, text: `skinData[${text}]`, ...locked }
      }
      if (index.constant !== undefined) {
        const slot = at + index.constant
        return { type: float, text: `skinData[${slot >> 2}].${letters[slot & 3]}`, ...locked }
      }
      return {
        type: float,
        text: this.help('at', [`${at} + ${this.rebase(index, 'int').text}`]),
        hasEffects: index.hasEffects,
        ...locked,
      }
    }
    if (type.kind === 'images') {
      const known = index.constant
      return known === undefined
        ? { type: texture, text: `(3 + ${this.rebase(index, 'int').text})` }
        : { type: texture, text: String(3 + known), texture: Math.min(6, 3 + known) }
    }
    const inner =
      type.kind === 'array'
        ? type.of
        : type.kind === 'matrix'
          ? number('float', type.rows)
          : type.kind === 'number' && type.size > 1
            ? number(type.base)
            : this.wrong('subscripted value is not an array, pointer, or vector', line)
    const limit = type.kind === 'array' ? type.count : type.kind === 'matrix' ? type.columns : (type as NumberType).size
    if (index.constant !== undefined && (index.constant < 0 || index.constant >= limit)) {
      this.wrong(`index ${index.constant} is past the end of '${type.key}'`, line)
    }
    const base = this.inside(of, inner, `[${index.text}]`)
    if (of.parts) base.parts = [...of.parts, index.constant === undefined ? { index: index.text } : `[${index.text}]`]
    base.hasEffects = of.hasEffects || index.hasEffects
    base.isConst = of.isConst && index.isConst
    return inner.kind === 'array' ? this.inside(base, inner, '.v') : base
  }

  // Calls

  private help(name: string, inputs: string[]) {
    this.need(name)
    return `skin${name[0].toUpperCase()}${name.slice(1)}(${inputs.join(', ')})`
  }
  private need(name: string) {
    if (this.user.helpers.has(name)) return
    this.user.helpers.add(name)
    for (const [, other] of helpers[name].matchAll(/\bskin([A-Z][A-Za-z]*)\(/g)) {
      const inner = other[0].toLowerCase() + other.slice(1)
      if (inner !== name && Object.hasOwn(helpers, inner)) this.need(inner)
    }
  }

  private call(node: Extract<Expression, { kind: 'call' }>): Value {
    const { of, line } = node
    if (of.kind === 'member') {
      const owner = this.value(of.of)
      const value = owner.type.kind === 'pointer' ? this.at(owner, 0, line) : owner
      if (value.type.kind === 'texture' || value.type.kind === 'pictures') {
        return this.read(this.convert(value, texture, line), of.name, node.inputs, line)
      }
      if (value.type.kind === 'images' && of.name === 'size') return this.literal('4u', line)
      if (value.type.kind === 'array' && of.name === 'size') return this.literal(value.type.count + 'u', line)
      if (value.type.kind === 'struct') {
        const known = this.methods.get(value.type.struct)?.filter(({ node: method }) => method.name === of.name) ?? []
        if (known.length)
          return this.invoke(
            of.name,
            known,
            node.inputs.map(input => this.input(input)),
            node.types,
            line,
            value,
          )
      }
      return this.wrong(`no member named '${of.name}' in '${value.type.key}'`, line)
    }
    if (of.kind !== 'name') return this.wrong('called object is not a function', line)
    const { name, space } = of
    const isLibrary = ['metal', 'fast', 'precise'].includes(space)
    if (!isLibrary && this.find(name)) {
      this.wrong(`called object type '${this.find(name)!.type.key}' is not a function or function pointer`, line)
    }
    const inputs = node.inputs.map(input => this.input(input))
    if (!isLibrary && this.self) {
      const own = this.methods.get(this.self)?.filter(({ node: method }) => method.name === name)
      if (own?.length) return this.invoke(name, own, inputs, node.types, line, this.scopes[0].get('*this'))
    }
    const known = isLibrary ? undefined : this.routines.get(name)
    if (known) {
      const isShared = this.isBuiltin(name)
      const found = this.invoke(name, known, inputs, node.types, line, undefined, isShared)
      if (found) return found
    }
    if (this.isBuiltin(name))
      return this.builtin(
        name,
        inputs.map((input, i) => ('kind' in input ? this.wrong('unexpected { } list', node.inputs[i].line) : input)),
        line,
      )
    if (untranslated.includes(name)) this.wrong(`'${name}' can’t be translated for the web`, line)
    return this.wrong(`use of undeclared identifier '${name}'`, line)
  }
  private input(node: Expression) {
    return node.kind === 'list' ? node : this.value(node)
  }
  private isBuiltin(name: string) {
    const special = [
      'select',
      'any',
      'all',
      'cross',
      'refract',
      'determinant',
      'transpose',
      'sincos',
      'modf',
      'ldexp',
      'extract_bits',
      'discard_fragment',
      'float_control',
      'assert',
    ]
    return Object.hasOwn(builtins, name) || special.includes(name)
  }

  private invoke(
    name: string,
    routines: Routine[],
    inputs: (Value | Extract<Expression, { kind: 'list' }>)[],
    types: (TypeNode | Expression)[],
    line: number,
    owner?: Value,
    isShared?: false,
  ): Value
  private invoke(
    name: string,
    routines: Routine[],
    inputs: (Value | Extract<Expression, { kind: 'list' }>)[],
    types: (TypeNode | Expression)[],
    line: number,
    owner: Value | undefined,
    isShared: boolean,
  ): Value | null
  private invoke(
    name: string,
    routines: Routine[],
    inputs: (Value | Extract<Expression, { kind: 'list' }>)[],
    types: (TypeNode | Expression)[],
    line: number,
    owner?: Value,
    isShared = false,
  ): Value | null {
    let best: { routine: Routine; bindings: Bindings; cost: number } | null = null
    for (const routine of routines) {
      const { node } = routine
      const least = node.inputs.filter(({ name: input }) => !input.first).length
      if (inputs.length > node.inputs.length || inputs.length < least) continue
      const bindings: Bindings = new Map()
      types.forEach((type, i) => {
        const generic = node.generics[i]
        if (generic) bindings.set(generic.name, 'kind' in type ? this.constant(type) : this.type(type))
      })
      let cost = node.generics.length ? 0.5 : 0
      inputs.forEach((input, i) => {
        if (cost < Infinity) cost += 'kind' in input ? 1 : this.cost(input, node.inputs[i], bindings)
      })
      if (node.generics.some(generic => !bindings.has(generic.name))) cost = Infinity
      if (cost < (best?.cost ?? Infinity)) best = { routine, bindings, cost }
    }
    if (!best) {
      if (isShared) return null
      const only = routines.length === 1 ? routines[0].node.inputs.length : -1
      if (only >= 0 && only !== inputs.length && !routines[0].node.inputs.some(input => input.name.first)) {
        this.wrong(
          `no matching function for call to '${name}', it takes ${only} argument${only === 1 ? '' : 's'}, not ${inputs.length}`,
          line,
        )
      }
      const shown = inputs.map(input => ('kind' in input ? '{ }' : `'${input.type.key}'`)).join(', ')
      this.wrong(`no matching function for call to '${name}'${shown ? ` with ${shown}` : ''}`, line)
    }
    const { routine, bindings } = best
    const old = this.bindings
    this.bindings = bindings
    const values = routine.node.inputs.map(({ type, name: input }, i) => {
      const given = inputs[i] ?? input.first!
      if (!('kind' in given)) return given
      return given.kind === 'list' ? this.initial(given, this.sized(this.type(type), input)) : this.value(given)
    })
    this.bindings = old
    const made = this.make(routine, values, bindings, line, owner)
    return made
  }

  private cost(value: Value, { type: node, name }: { type: TypeNode; name: Declarator }, bindings: Bindings): number {
    const isPointer = name.indirect === '*' || (name.sizes.length > 0 && name.indirect !== '&')
    const given = isPointer
      ? value.type.kind === 'pointer'
        ? value.type.to
        : value.type.kind === 'array'
          ? value.type.of
          : null
      : value.type
    if (!given) return Infinity
    if (
      bindings.get(node.name) === undefined &&
      !this.aliases.has(node.name) &&
      !named(node.name) &&
      !node.inputs.length
    ) {
      bindings.set(node.name, given)
      return 0
    }
    const inner = node.inputs[0]
    if (
      node.inputs.length &&
      inner &&
      'inputs' in inner &&
      !('kind' in inner) &&
      node.name === 'vec' &&
      given.kind === 'number'
    ) {
      if (!this.aliases.has(inner.name) && !named(inner.name) && !bindings.has(inner.name))
        bindings.set(inner.name, number(given.base))
      const size = node.inputs[1]
      if (size && 'name' in size && size.name && !bindings.has(size.name)) bindings.set(size.name, given.size)
    }
    if (node.name === 'array' && given.kind === 'array') {
      const [kind, size] = node.inputs
      if (kind && 'name' in kind && !bindings.has(kind.name) && !this.aliases.has(kind.name) && !named(kind.name))
        bindings.set(kind.name, given.of)
      if (size && 'name' in size && !bindings.has(size.name) && !this.globals.has(size.name))
        bindings.set(size.name, given.count)
    }
    const old = this.bindings
    this.bindings = bindings
    let wanted: Type
    try {
      if (name.indirect === '&') {
        for (const [i, size] of name.sizes.entries()) {
          if (
            size?.kind === 'name' &&
            !bindings.has(size.name) &&
            !this.globals.has(size.name) &&
            given.kind === 'array' &&
            i === 0
          ) {
            bindings.set(size.name, given.count)
          }
        }
      }
      wanted = this.type(node)
      if (!isPointer) wanted = this.sized(wanted, name)
    } finally {
      this.bindings = old
    }
    if (this.same(given, wanted))
      return name.indirect === '&' && !this.isReadable(node) && !value.parts && !this.isUnseen(given) ? Infinity : 0
    if (isPointer) return Infinity
    if (name.indirect === '&' && !this.isReadable(node)) return Infinity
    if (given.kind === 'pictures' && wanted.kind === 'texture') return 1
    if (given.kind !== 'number' || wanted.kind !== 'number') return Infinity
    if (given.size !== wanted.size && given.size !== 1) return Infinity
    const isClose = isFloat(given.base) === isFloat(wanted.base) && given.base !== 'bool' && wanted.base !== 'bool'
    return (
      (given.size === wanted.size ? 0 : 4) +
      (given.base === wanted.base ? 0 : isClose ? 1 : wanted.base === 'bool' ? 3 : 2)
    )
  }
  private isReadable(node: TypeNode) {
    return node.isConst || node.space === 'constant'
  }

  // Makes the function if this mix of inputs is new, and calls it when there are inputs.
  private make(routine: Routine, inputs: Value[] | null, bindings: Bindings, line: number, owner?: Value): Value {
    const { node } = routine
    const old = {
      scopes: this.scopes,
      lines: this.lines,
      bindings: this.bindings,
      result: this.result,
      user: this.user,
      self: this.self,
      loops: this.loops,
      switches: this.switches,
    }
    const scope = new Map<string, Value>()
    const passed: { text: string; code: string }[] = []
    const keys = [
      String(routine.id),
      ...[...bindings].map(([name, value]) => name + '=' + (typeof value === 'number' ? value : value.key)),
    ]
    this.bindings = bindings
    if (routine.owner) {
      const type = this.aliases.get(routine.owner.name)!
      const isPlace = !owner || Boolean(owner.parts && !owner.isLocked)
      scope.set('*this', { type, text: 'self', parts: ['self'], isLocked: !isPlace })
      keys.push(String(isPlace))
      passed.push({ text: owner?.text ?? '', code: `${isPlace ? 'inout ' : ''}${this.code(type)} self` })
    }
    node.inputs.forEach(({ type: kind, name }, i) => {
      const given = inputs?.[i]
      const code = `${spell(name.name || 'unused')}_${++this.count}`
      const bind = (value: Value) => {
        if (name.name) scope.set(name.name, value)
      }
      const isPointer = name.indirect === '*' || (name.sizes.length > 0 && name.indirect !== '&')
      const isReadable = this.isReadable(kind)
      const base = this.type(kind)
      if (isPointer) {
        const target = given?.type.kind === 'pointer' ? given.target : given
        if (!target) this.wrong(`'${name.name}' needs a value it can point to`, line)
        const { type } = target
        const isWhole = this.isUnseen(type)
        const to = this.same(type, base) ? base : (type as Extract<Type, { kind: 'array' }>).of
        if (isWhole || target.sound || (isReadable && this.isFixed(target))) {
          keys.push(target.sound ? `@${target.sound.at}` : `@${target.text}`)
          bind({
            type: pointer(to),
            text: '',
            target: isWhole ? { type, text: '' } : target,
            offset: this.offset(given, code, keys, passed),
          })
          return
        }
        if (!isReadable) this.place(target, line)
        keys.push(type.key)
        passed.push({ text: target.text, code: `${isReadable ? '' : 'inout '}${this.code(type)} ${code}` })
        bind({
          type: pointer(to),
          text: '',
          target: { type, text: code, parts: [code], isLocked: isReadable, name: name.name },
          offset: this.offset(given, code, keys, passed),
        })
        return
      }
      const type = this.sized(base, name)
      if (type.kind === 'sound' || type.kind === 'pictures' || type.kind === 'images') {
        if (given && given.type.kind !== type.kind)
          this.wrong(`cannot convert '${given.type.key}' to '${type.key}'`, line)
        bind({ type, text: '' })
        return
      }
      if (type.kind === 'sampler') {
        if (!given?.sampling) this.wrong(`'${name.name}' needs a constexpr sampler`, line)
        keys.push(JSON.stringify(given.sampling))
        bind(given)
        return
      }
      const value = given && this.convert(given, type, line)
      if (value?.texture !== undefined) {
        keys.push(`#${value.texture}`)
        bind({ type, text: value.text, texture: value.texture })
        return
      }
      if (name.indirect === '&' && isReadable && value && (value.sound || this.isFixed(value))) {
        keys.push(value.sound ? `@${value.sound.at}` : `@${value.text}`)
        bind(value)
        return
      }
      const isShared = name.indirect === '&' && !isReadable
      if (isShared && value) this.place(value, line)
      keys.push('')
      passed.push({
        text: value ? this.solid(value, line) : '',
        code: `${isShared ? 'inout ' : ''}${this.code(type)} ${code}`,
      })
      bind({
        type,
        text: code,
        parts: [code],
        isLocked: isReadable || (kind.isConst && name.indirect !== '*'),
        name: name.name,
      })
    })
    const key = keys.join('|')
    let made = this.made.get(key)
    if (made === null) this.wrong(`'${node.name}' calls itself, which can’t be translated for the web`, line)
    if (!made) {
      const { body } = node
      if (!body) this.wrong(`function '${node.name}' has no body`, node.line)
      if (node.resultIndirect)
        this.wrong('functions that return a pointer or reference can’t be translated for the web', node.line)
      const result = this.type(node.result)
      const name = `${spell(node.name)}_${++this.count}`
      made = { name, result, lines: [], uses: new Set(), helpers: new Set(), globals: new Set() }
      this.made.set(key, null)
      this.scopes = [scope]
      this.lines = made.lines
      this.result = result
      this.user = made
      this.self = routine.owner
      this.loops = 0
      this.switches = 0
      this.put(`${this.code(result)} ${name}(${passed.map(({ code }) => code).join(', ')}) {`, node.line)
      this.block(body)
      if (result.kind !== 'void' && !made.lines.some(({ text }) => text.trimStart().startsWith('return '))) {
        this.put(`return ${this.zero(result, node.line)};`, node.line)
      }
      this.put('}', node.line)
      this.made.set(key, made)
    }
    Object.assign(this, old)
    if (inputs) this.user.uses.add(made)
    return { type: made.result, text: `${made.name}(${passed.map(({ text }) => text).join(', ')})`, hasEffects: true }
  }
  private isFixed({ isGlobal, parts }: Value) {
    return Boolean(isGlobal && parts?.every(part => typeof part === 'string'))
  }
  private offset(
    given: Value | undefined,
    code: string,
    keys: string[],
    passed: { text: string; code: string }[],
  ): Value | undefined {
    if (!given?.offset) return undefined
    if (given.offset.constant !== undefined) {
      keys.push(`+${given.offset.constant}`)
      return given.offset
    }
    keys.push('+')
    passed.push({ text: given.offset.text, code: `int ${code}_from` })
    return { type: whole, text: `${code}_from` }
  }

  private builtin(name: string, inputs: Value[], line: number): Value {
    const hasEffects = inputs.some(input => input.hasEffects)
    const isConst = inputs.every(input => input.isConst)
    const what =
      `no matching function for call to '${name}'` +
      (inputs.length ? ` with ${inputs.map(({ type }) => `'${type.key}'`).join(', ')}` : '')
    const failed = () => this.wrong(what, line)
    const sizeOf = (value: Value | undefined) => (value?.type.kind === 'number' ? value.type.size : failed())
    if (name === 'discard_fragment') return { type: nothing, text: 'discard', hasEffects: true }
    if (name === 'assert') return { type: nothing, text: '' }
    if (name === 'any' || name === 'all') {
      const size = sizeOf(inputs[0])
      const test = this.rebase(inputs[0], 'bool')
      return size === 1 ? test : { type: truth, text: `${name}(${test.text})`, hasEffects }
    }
    if (name === 'select') return inputs.length === 3 ? this.pick(inputs[0], inputs[1], inputs[2], line) : failed()
    if (name === 'determinant' || name === 'transpose') {
      const type = inputs[0]?.type
      if (type?.kind !== 'matrix' || inputs.length !== 1) return failed()
      return {
        type: name === 'transpose' ? matrix(type.rows, type.columns) : float,
        text: `${name}(${inputs[0].text})`,
        hasEffects,
      }
    }
    if (name === 'cross') {
      if (inputs.length !== 2 || inputs.some(input => sizeOf(input) !== 3)) return failed()
      return {
        type: this.common(inputs, line, what),
        text: `cross(${inputs.map(input => this.rebase(input, 'float').text).join(', ')})`,
        isConst,
        hasEffects,
      }
    }
    if (name === 'refract') {
      if (inputs.length !== 3 || sizeOf(inputs[2]) !== 1 || sizeOf(inputs[0]) !== sizeOf(inputs[1])) return failed()
      return {
        type: inputs[0].type,
        text: this.help(
          'refract',
          inputs.map(input => this.rebase(input, 'float').text),
        ),
        hasEffects,
      }
    }
    if (name === 'sincos' || name === 'modf') {
      const [a, b] = inputs
      const target = b?.type.kind === 'pointer' ? b.target : b
      if (
        inputs.length !== 2 ||
        !target ||
        sizeOf(a) !== sizeOf(target) ||
        numberCode(target.type as NumberType)[0] === 'i'
      )
        return failed()
      this.place(target, line)
      return { type: target.type, text: this.help(name, [this.rebase(a, 'float').text, target.text]), hasEffects: true }
    }
    if (name === 'ldexp') {
      if (inputs.length !== 2) return failed()
      const type = number('float', Math.max(sizeOf(inputs[0]), sizeOf(inputs[1])))
      const texts = inputs.map(input => this.convert(this.rebase(input, 'float'), type, line).text)
      return { type, text: `(${texts[0]} * exp2(${texts[1]}))`, isConst, hasEffects }
    }
    if (name === 'extract_bits') {
      if (inputs.length !== 3 || inputs.some(input => sizeOf(input) !== 1)) return failed()
      const base = promoted((inputs[0].type as NumberType).base)
      if (isFloat(base)) return failed()
      return {
        type: number(base),
        text: this.help('extract', [
          this.rebase(inputs[0], base).text,
          ...inputs.slice(1).map(input => this.rebase(input, 'uint').text),
        ]),
        hasEffects,
      }
    }
    const [shape, text] = builtins[name] as [string, string]
    const [wanted, result] = shape.split(':')
    if (wanted.length !== inputs.length) return failed()
    let type = this.common(inputs, line, what)
    if (wanted[0] === 'f' && !isFloat(type.base)) type = number('float', type.size)
    if (wanted[0] === 'i' && isFloat(type.base)) return failed()
    if (name === 'abs' && isUnsigned(type.base)) return inputs[0]
    const texts = inputs.map(input => this.convert(input, type, line).text)
    const filled = text
      .replace(/#(\w+)/g, (_, helper: string) => {
        this.need(helper)
        return `skin${helper[0].toUpperCase()}${helper.slice(1)}`
      })
      .replace(/\$(\d)/g, (_, n: string) => texts[Number(n)])
    const outcome = result === 's' ? number(type.base) : result === 'b' ? number('bool', type.size) : type
    return {
      type: outcome,
      text: filled,
      isConst: isConst && !text.includes('#') && !text.startsWith('dF') && name !== 'fwidth',
      hasEffects,
    }
  }

  // Textures

  private sampler(node: Expression | null): Value {
    const sampling: Sampling = { linear: false, pixels: false, across: 'clamp_to_edge', down: 'clamp_to_edge' }
    const items = !node ? [] : node.kind === 'list' ? node.items : node.kind === 'make' ? node.inputs : [node]
    for (const item of items) {
      if (item.kind === 'call') continue
      if (item.kind !== 'name' || !item.space) {
        if (item.kind === 'name' && items.length === 1) {
          const other = this.find(item.name)
          if (other?.sampling) return other
        }
        this.wrong('a sampler takes settings such as filter::linear and address::repeat', item.line)
      }
      const { space, name, line } = item
      if (space === 'filter' || space === 'mag_filter') sampling.linear = name === 'linear' || name === 'bicubic'
      if (space === 'coord') sampling.pixels = name === 'pixel'
      if (!space.endsWith('address')) continue
      if (!['repeat', 'mirrored_repeat', 'clamp_to_edge', 'clamp_to_zero', 'clamp_to_border'].includes(name)) {
        this.wrong(`no member named '${name}' in 'metal::${space}'`, line)
      }
      const mode = name === 'clamp_to_border' ? 'clamp_to_zero' : name
      if (space !== 't_address' && space !== 'r_address') sampling.across = mode
      if (space !== 's_address' && space !== 'r_address') sampling.down = mode
    }
    return { type: sampler, text: '', sampling, isGlobal: true }
  }

  private read(from: Value, name: string, nodes: Expression[], line: number): Value {
    const known = from.texture
    const size = () => {
      if (known === 0) return 'skinData[2].xy'
      return `vec2(${known === undefined ? this.help('size', [from.text]) : `textureSize(skinT${known}, 0)`})`
    }
    const type = number('float', 4)
    if (name === 'get_width' || name === 'get_height') {
      return { type: number('uint'), text: `uint(${size()}.${name === 'get_width' ? 'x' : 'y'})` }
    }
    if (name === 'get_num_mip_levels') return this.literal('1u', line)
    if (name === 'read') {
      const at = nodes[0] && this.convert(this.value(nodes[0]), number('int', 2), line).text
      if (!at) return this.wrong("no matching member function for call to 'read'", line)
      return {
        type,
        text: known === undefined ? this.help('fetch', [from.text, at]) : `texelFetch(skinT${known}, ${at}, 0)`,
      }
    }
    if (name !== 'sample') return this.wrong(`'${name}' of a texture can’t be translated for the web`, line)
    const settings = nodes[0] ? this.value(nodes[0]).sampling : undefined
    const place = nodes[1] && this.value(nodes[1])
    if (!settings || !place) return this.wrong("no matching member function for call to 'sample'", line)
    if (place.type.kind !== 'number' || place.type.size !== 2)
      this.wrong("the place to sample must be a 'float2'", line)
    let at = this.rebase(place, 'float').text
    for (const extra of nodes.slice(2)) {
      if (
        extra.kind === 'call' &&
        extra.of.kind === 'name' &&
        ['level', 'bias', 'gradient2d', 'min_lod_clamp'].includes(extra.of.name)
      )
        continue
      const shift = this.value(extra)
      if (shift.type.kind !== 'number' || shift.type.size !== 2)
        this.wrong("no matching member function for call to 'sample'", line)
      at = settings.pixels
        ? `(${at} + ${this.rebase(shift, 'float').text})`
        : `(${at} + ${this.rebase(shift, 'float').text} / ${size()})`
    }
    if (settings.pixels) at = `(${at} / ${size()})`
    const { across, down } = settings
    // Every texture mirrors at its edges, except the sound history, which goes around from top to bottom.
    const isRing = known === 1
    const isTiled = across === 'repeat' || (down === 'repeat' && !isRing)
    const isClamped = (mode: string) => mode === 'clamp_to_edge' || mode === 'clamp_to_zero'
    const fades = across === 'clamp_to_zero' || down === 'clamp_to_zero'
    const original = at
    if (isClamped(across) && isClamped(down) && !isRing) at = `clamp(${at}, 0.0, 1.0)`
    else if (isClamped(across) || isClamped(down)) {
      const least = `vec2(${isClamped(across) ? '0.0' : '-1e6'}, ${isClamped(down) ? (isRing ? '0.0009765625' : '0.0') : '-1e6'})`
      const most = `vec2(${isClamped(across) ? '1.0' : '1e6'}, ${isClamped(down) ? (isRing ? '0.9990234375' : '1.0') : '1e6'})`
      at = `clamp(${at}, ${least}, ${most})`
    }
    if (!settings.linear) at = `((floor(${at} * ${size()}) + 0.5) / ${size()})`
    let text = isTiled
      ? this.help('tile', [from.text, at, `bvec2(${across === 'repeat'}, ${down === 'repeat'})`])
      : known === undefined
        ? this.help('texel', [from.text, at])
        : `textureLod(skinT${known}, ${at}, 0.0)`
    if (fades)
      text = `(${text} * ${this.help('cover', [original, size(), `bvec2(${across === 'clamp_to_zero'}, ${down === 'clamp_to_zero'})`])})`
    return { type, text, hasEffects: place.hasEffects }
  }

  // Statements

  private put(text: string, line: number) {
    this.lines.push({ text: '  '.repeat(this.scopes.length - 1) + text, line })
  }
  private block(body: Statement[]) {
    this.scopes.push(new Map())
    for (const statement of body) this.run(statement)
    this.scopes.pop()
  }
  private body(statement: Statement) {
    this.block(statement.kind === 'block' ? statement.body : [statement])
  }
  private loop(statement: Statement) {
    this.loops++
    this.body(statement)
    this.loops--
  }

  private run(statement: Statement) {
    const { line } = statement
    switch (statement.kind) {
      case 'declare':
        for (const name of statement.names) this.local(statement.type, name)
        return
      case 'run': {
        const { text, hasEffects, type } = this.value(statement.of)
        if (hasEffects && text)
          this.put(`${text.startsWith('(') && type.kind !== 'void' ? text.slice(1, -1) : text};`, line)
        return
      }
      case 'block':
        if (!statement.body.length) return
        this.put('{', line)
        this.block(statement.body)
        this.put('}', line)
        return
      case 'if':
        this.put(`if (${this.single(this.value(statement.test), line).text}) {`, line)
        this.body(statement.yes)
        if (statement.no) {
          this.put('} else {', statement.no.line)
          this.body(statement.no)
        }
        this.put('}', line)
        return
      case 'for': {
        this.put('{', line)
        this.scopes.push(new Map())
        if (statement.first) this.run(statement.first)
        const test = statement.test ? this.single(this.value(statement.test), line).text : 'true'
        const next = statement.next ? this.value(statement.next).text : ''
        this.put(`for (; ${test}; ${next}) {`, line)
        this.loop(statement.body)
        this.put('}', line)
        this.scopes.pop()
        this.put('}', line)
        return
      }
      case 'each': {
        const list = this.value(statement.list)
        if (list.type.kind !== 'array') this.wrong(`'for' can’t go through '${list.type.key}'`, line)
        const index = `each_${++this.count}`
        this.put(`for (int ${index} = 0; ${index} < ${list.type.count}; ${index}++) {`, line)
        this.scopes.push(new Map())
        const item = this.at(list, { type: whole, text: index }, line)
        const isShared = statement.name.indirect === '&'
        if (isShared)
          this.scopes.at(-1)!.set(statement.name.name, { ...item, isLocked: item.isLocked || statement.type.isConst })
        else {
          const type = statement.type.name === 'auto' ? item.type : this.type(statement.type)
          const code = `${spell(statement.name.name)}_${++this.count}`
          this.put(`${this.code(type)} ${code} = ${this.solid(this.convert(item, type, line), line)};`, line)
          this.scopes.at(-1)!.set(statement.name.name, { type, text: code, parts: [code], name: statement.name.name })
        }
        this.loop(statement.body)
        this.scopes.pop()
        this.put('}', line)
        return
      }
      case 'while':
        this.put(`while (${this.single(this.value(statement.test), line).text}) {`, line)
        this.loop(statement.body)
        this.put('}', line)
        return
      case 'do':
        this.put('do {', line)
        this.loop(statement.body)
        this.put(`} while (${this.single(this.value(statement.test), line).text});`, line)
        return
      case 'switch': {
        const of = this.value(statement.of)
        if (of.type.kind !== 'number' || of.type.size > 1 || isFloat(of.type.base))
          this.wrong('statement requires expression of integer type', line)
        const type = number(promoted(of.type.base))
        if (statement.body[0]?.kind !== 'case') this.wrong("'switch' must start with 'case' or 'default'", line)
        this.put(`switch (${this.convert(of, type, line).text}) {`, line)
        this.scopes.push(new Map())
        this.switches++
        for (const inner of statement.body) {
          if (inner.kind !== 'case') this.run(inner)
          else if (inner.value)
            this.put(`case ${numberText(narrowed(this.constant(inner.value), type.base), type.base)}:`, inner.line)
          else this.put('default:', inner.line)
        }
        this.put('break;', line)
        this.switches--
        this.scopes.pop()
        this.put('}', line)
        return
      }
      case 'case':
        return this.wrong("'case' statement not in switch statement", line)
      case 'return': {
        if (!statement.of) {
          if (this.result.kind !== 'void') this.wrong('non-void function should return a value', line)
          this.put('return;', line)
        } else if (this.result.kind === 'void') {
          const { text, type } = this.value(statement.of)
          if (type.kind !== 'void') this.wrong('void function should not return a value', line)
          this.put(`{ ${text}; return; }`, line)
        } else this.put(`return ${this.solid(this.initial(statement.of, this.result), line)};`, line)
        return
      }
      default:
        if (!this.loops && !(statement.kind === 'break' && this.switches)) {
          this.wrong(
            `'${statement.kind}' statement not in loop${statement.kind === 'break' ? ' or switch' : ''} statement`,
            line,
          )
        }
        this.put(`${statement.kind};`, line)
    }
  }

  private local(node: TypeNode, name: Declarator) {
    const { line, first } = name
    const scope = this.scopes.at(-1)!
    if (scope.has(name.name)) this.wrong(`redefinition of '${name.name}'`, line)
    const code = `${spell(name.name)}_${++this.count}`
    const isAuto = node.name === 'auto'
    const base = isAuto ? null : this.type(node)
    if (base?.kind === 'sampler') {
      scope.set(name.name, this.sampler(first))
      return
    }
    if (name.indirect || (isAuto && first && first.kind !== 'list' && this.peekPointer(first))) {
      if (!first) this.wrong(`declaration of reference variable '${name.name}' requires an initializer`, line)
      const only = first.kind === 'list' ? first.items[0] : first
      const value = this.value(only)
      if (name.indirect === '&') {
        if (value.parts || value.sound || this.isUnseen(value.type)) {
          scope.set(name.name, { ...this.hold(value, line), isLocked: value.isLocked || node.isConst })
          return
        }
        if (!this.isReadable(node))
          this.wrong(`non-const lvalue reference to type '${value.type.key}' cannot bind to a temporary`, line)
      } else {
        if (value.type.kind === 'array') {
          scope.set(name.name, { type: pointer(value.type.of), text: '', target: this.hold(value, line) })
          return
        }
        if (value.type.kind !== 'pointer' || !value.target)
          this.wrong(`'${name.name}' needs a value it can point to`, line)
        const offset = value.offset && this.keep(value.offset, line)
        scope.set(name.name, { ...value, target: this.hold(value.target, line), offset })
        return
      }
    }
    if (!first) {
      if (!base)
        this.wrong(`declaration of variable '${name.name}' with deduced type 'auto' requires an initializer`, line)
      const type = this.sized(base, name)
      if (this.isUnseen(type)) this.wrong(`'${name.name}' needs a value`, line)
      this.put(
        `${this.code(type)} ${code}${this.hasStandard(type) || type.kind === 'texture' ? ` = ${this.zero(type, line)}` : ''};`,
        line,
      )
      scope.set(name.name, { type, text: code, parts: [code], name: name.name })
      return
    }
    const value = base
      ? this.initial(first, this.sized(base, name, first))
      : this.value(first.kind === 'list' ? first.items[0] : first)
    const { type } = value
    if (this.isUnseen(type) || (value.texture !== undefined && node.isConst)) {
      scope.set(name.name, value)
      return
    }
    if (type.kind === 'void') this.wrong(`variable '${name.name}' has incomplete type 'void'`, line)
    if (node.isConst && value.constant !== undefined) {
      scope.set(name.name, { ...value, isLocked: true, name: name.name })
      return
    }
    const isConst = node.isConst && value.isConst
    this.put(`${isConst ? 'const ' : ''}${this.code(type)} ${code} = ${this.solid(value, line)};`, line)
    scope.set(name.name, { type, text: code, parts: [code], isLocked: node.isConst, isConst, name: name.name })
  }
  private peekPointer(node: Expression): boolean {
    if (node.kind === 'before') return node.mark === '&'
    if (node.kind !== 'name') return false
    return this.find(node.name)?.type.kind === 'pointer'
  }
  // A reference keeps pointing at the same place, so the numbers that lead to it are read once.
  private hold(value: Value, line: number): Value {
    if (!value.parts) return value
    const parts = value.parts.map(part => {
      if (typeof part === 'string') return part
      const code = `at_${++this.count}`
      this.put(`int ${code} = int(${part.index});`, line)
      return `[${code}]`
    })
    return { ...value, parts, text: parts.join('') }
  }
  private keep(value: Value, line: number): Value {
    if (value.constant !== undefined) return value
    const code = `at_${++this.count}`
    this.put(`int ${code} = ${value.text};`, line)
    return { type: whole, text: code }
  }

  // The GLSL of one function and everything it needs. "lines" leads from a line of it back to the source.
  write(name: string) {
    const routine = this.routines.get(name)?.[0]
    if (!routine) throw new MetalError(`use of undeclared identifier '${name}'`)
    this.user = { uses: new Set(), helpers: new Set(), globals: new Set() }
    const { text: entry } = this.make(routine, null, new Map(), routine.node.line)
    const root = [...this.made.values()].find(made => made && entry.startsWith(made.name + '('))!
    const functions: Made[] = []
    const globals: Global[] = []
    const used = new Set<string>()
    const visitGlobal = (global: Global) => {
      if (globals.includes(global)) return
      for (const helper of global.helpers) used.add(helper)
      global.globals.forEach(visitGlobal)
      global.uses.forEach(visit)
      globals.push(global)
    }
    const seen = new Set<Made>()
    const visit = (made: Made) => {
      if (seen.has(made)) return
      seen.add(made)
      for (const helper of made.helpers) used.add(helper)
      made.globals.forEach(visitGlobal)
      made.uses.forEach(visit)
      functions.push(made)
    }
    visit(root)
    const lines: Line[] = []
    const plain = (text: string) => lines.push(...text.split('\n').map(line => ({ text: line, line: 0 })))
    this.structCode.forEach(plain)
    for (const helper of Object.keys(helpers)) if (used.has(helper)) plain(helpers[helper])
    for (const global of globals) plain(global.text)
    for (const made of functions) lines.push(...made.lines)
    const starts = globals.filter(global => global.first !== null)
    plain(`void skinBegin() {\n${starts.map(global => `  ${global.name} = ${global.first};`).join('\n')}\n}`)
    return { name: root.name, lines }
  }
  nameOf(struct: string) {
    return this.structs.get(struct)!.code
  }
}
