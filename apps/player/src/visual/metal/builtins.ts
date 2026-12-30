// "$0" is the first input. "#name" adds a helper from the list below.
// f takes floats, n takes any numbers, i takes whole numbers. All inputs get the same type, which is also the result
// unless a letter after the colon says otherwise: s is one float, b is bool, u is uint.
export const builtins: Record<string, [string, string] | [string, string][]> = {
  acos: ['f', 'acos($0)'],
  acosh: ['f', 'acosh($0)'],
  asin: ['f', 'asin($0)'],
  asinh: ['f', 'asinh($0)'],
  atan: ['f', 'atan($0)'],
  atan2: ['ff', 'atan($0, $1)'],
  atanh: ['f', 'atanh($0)'],
  ceil: ['f', 'ceil($0)'],
  copysign: ['ff', '#copySign($0, $1)'],
  cos: ['f', 'cos($0)'],
  cosh: ['f', 'cosh($0)'],
  cospi: ['f', 'cos($0 * 3.14159265358979)'],
  divide: ['ff', '($0 / $1)'],
  exp: ['f', 'exp($0)'],
  exp2: ['f', 'exp2($0)'],
  exp10: ['f', 'exp2($0 * 3.32192809488736)'],
  fabs: ['f', 'abs($0)'],
  fdim: ['ff', 'max($0 - $1, 0.0)'],
  floor: ['f', 'floor($0)'],
  fma: ['fff', '($0 * $1 + $2)'],
  fmax: ['ff', 'max($0, $1)'],
  fmin: ['ff', 'min($0, $1)'],
  fmax3: ['fff', 'max(max($0, $1), $2)'],
  fmin3: ['fff', 'min(min($0, $1), $2)'],
  fmedian3: ['fff', '#median($0, $1, $2)'],
  fmod: ['ff', '#fmod($0, $1)'],
  fract: ['f', 'fract($0)'],
  log: ['f', 'log($0)'],
  log2: ['f', 'log2($0)'],
  log10: ['f', '(log($0) * 0.434294481903252)'],
  mix: ['fff', 'mix($0, $1, $2)'],
  pow: ['ff', 'pow($0, $1)'],
  powr: ['ff', 'pow($0, $1)'],
  rint: ['f', 'roundEven($0)'],
  round: ['f', '#round($0)'],
  rsqrt: ['f', 'inversesqrt($0)'],
  saturate: ['f', 'clamp($0, 0.0, 1.0)'],
  sign: ['f', 'sign($0)'],
  sin: ['f', 'sin($0)'],
  sinh: ['f', 'sinh($0)'],
  sinpi: ['f', 'sin($0 * 3.14159265358979)'],
  smoothstep: ['fff', '#smooth($0, $1, $2)'],
  sqrt: ['f', 'sqrt($0)'],
  step: ['ff', 'step($0, $1)'],
  tan: ['f', 'tan($0)'],
  tanh: ['f', '#tanh($0)'],
  tanpi: ['f', 'tan($0 * 3.14159265358979)'],
  trunc: ['f', 'trunc($0)'],
  dfdx: ['f', 'dFdx($0)'],
  dfdy: ['f', '(dFdy($0) * -skinFlip)'],
  fwidth: ['f', 'fwidth($0)'],

  abs: ['n', 'abs($0)'],
  max: ['nn', 'max($0, $1)'],
  min: ['nn', 'min($0, $1)'],
  max3: ['nnn', 'max(max($0, $1), $2)'],
  min3: ['nnn', 'min(min($0, $1), $2)'],
  median3: ['nnn', '#median($0, $1, $2)'],
  clamp: ['nnn', 'min(max($0, $1), $2)'],
  mad24: ['iii', '($0 * $1 + $2)'],
  mul24: ['ii', '($0 * $1)'],
  absdiff: ['ii', '(max($0, $1) - min($0, $1))'],
  popcount: ['i', '#popcount($0)'],
  clz: ['i', '#clz($0)'],
  ctz: ['i', '#ctz($0)'],
  reverse_bits: ['i', '#reverse($0)'],
  rotate: ['ii', '#rotate($0, $1)'],
  addsat: ['ii', '#addsat($0, $1)'],
  subsat: ['ii', '#subsat($0, $1)'],

  distance: ['ff:s', 'distance($0, $1)'],
  distance_squared: ['ff:s', '#square($0 - $1)'],
  dot: ['ff:s', 'dot($0, $1)'],
  faceforward: ['fff', 'faceforward($0, $1, $2)'],
  length: ['f:s', 'length($0)'],
  length_squared: ['f:s', '#square($0)'],
  normalize: ['f', 'normalize($0)'],
  reflect: ['ff', 'reflect($0, $1)'],

  isfinite: ['f:b', '#finite($0)'],
  isinf: ['f:b', 'isinf($0)'],
  isnan: ['f:b', 'isnan($0)'],
  isnormal: ['f:b', '#finite($0)'],
  signbit: ['f:b', '#negative($0)'],
}

export const untranslated = [
  'frexp', 'ilogb', 'nextafter', 'mulhi', 'madhi', 'mad_sat', 'hadd', 'rhadd', 'insert_bits', 'pack_float_to_unorm4x8',
  'pack_float_to_snorm4x8', 'pack_float_to_unorm2x16', 'unpack_unorm4x8_to_float', 'unpack_snorm4x8_to_float',
  'unpack_unorm2x16_to_float', 'unpack_unorm10a2_to_float', 'pack_float_to_unorm10a2', 'simd_sum', 'quad_sum',
  'threadgroup_barrier', 'discard_primitive',
]

export const constants: Record<string, string> = {
  M_PI_F: '3.14159265358979', M_PI_2_F: '1.5707963267949', M_PI_4_F: '0.785398163397448', M_1_PI_F: '0.318309886183791',
  M_2_PI_F: '0.636619772367581', M_2_SQRTPI_F: '1.12837916709551', M_SQRT2_F: '1.4142135623731', M_SQRT1_2_F: '0.707106781186548',
  M_E_F: '2.71828182845905', M_LOG2E_F: '1.44269504088896', M_LOG10E_F: '0.434294481903252', M_LN2_F: '0.693147180559945',
  M_LN10_F: '2.30258509299405', M_PI_H: '3.14159265358979', M_PI_2_H: '1.5707963267949', M_PI_4_H: '0.785398163397448',
  M_1_PI_H: '0.318309886183791', M_2_PI_H: '0.636619772367581', M_SQRT2_H: '1.4142135623731', M_E_H: '2.71828182845905',
  MAXFLOAT: '3.4028234e38', FLT_MAX: '3.4028234e38', FLT_MIN: '1.17549435e-38', FLT_EPSILON: '1.1920929e-7', HALF_MAX: '65504.0',
  HALF_MIN: '6.103515625e-5', HALF_EPSILON: '0.0009765625', MAXHALF: '65504.0',
  INFINITY: 'uintBitsToFloat(0x7F800000u)', HUGE_VALF: 'uintBitsToFloat(0x7F800000u)', NAN: 'uintBitsToFloat(0x7FC00000u)',
}
export const wholeConstants: Record<string, number> = {
  INT_MAX: 2147483647, INT_MIN: -2147483648, SHRT_MAX: 32767, SHRT_MIN: -32768, USHRT_MAX: 65535, CHAR_MAX: 127, CHAR_MIN: -128,
  UCHAR_MAX: 255, UINT_MAX: 4294967295,
}

const sizes = ['', '2', '3', '4']
const letters = ['x', 'y', 'z', 'w']
const floats = (text: string) =>
  sizes.map(size => text.replace(/\bB\b/g, size ? 'bvec' + size : 'bool').replace(/\bT\b/g, size ? 'vec' + size : 'float')).join('\n')
const wholes = (text: string) =>
  ['i', 'u'].flatMap(kind =>
    sizes.map(size => text.replace(/\bT\b/g, size ? `${kind}vec${size}` : kind === 'i' ? 'int' : 'uint'))).join('\n')
const each = (kind: string, inputs: string[], one: string) =>
  [2, 3, 4].map(size => {
    const type = kind + size
    const names = ['a', 'b', 'c'].slice(0, inputs.length)
    const parts = letters.slice(0, size).map(letter => one.replace(/\b([abc])\b/g, `$1.${letter}`))
    return `${type} NAME(${names.map((name, i) => `${inputs[i]}${size} ${name}`).join(', ')}) { return ${type}(${parts.join(', ')}); }`
  }).join('\n')
const bits = (name: string, body: string) =>
  [
    `uint ${name}(uint n) { ${body} }`, `int ${name}(int n) { return int(${name}(uint(n))); }`,
    each('uvec', ['uvec'], `${name}(a)`).replaceAll('NAME', name), each('ivec', ['ivec'], `${name}(a)`).replaceAll('NAME', name),
  ].join('\n')

export const helpers: Record<string, string> = {
  smooth: floats('T skinSmooth(T a, T b, T x) { T t = clamp((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }'),
  round: floats('T skinRound(T x) { return sign(x) * floor(abs(x) + 0.5); }'),
  fmod: floats('T skinFmod(T a, T b) { return a - b * trunc(a / b); }'),
  tanh: floats('T skinTanh(T x) { return tanh(clamp(x, -20.0, 20.0)); }'),
  copySign: 'float skinCopySign(float a, float b) { return b < 0.0 ? -abs(a) : abs(a); }\n'
    + each('vec', ['vec', 'vec'], 'skinCopySign(a, b)').replaceAll('NAME', 'skinCopySign'),
  median: floats('T skinMedian(T a, T b, T c) { return max(min(a, b), min(max(a, b), c)); }') + '\n'
    + wholes('T skinMedian(T a, T b, T c) { return max(min(a, b), min(max(a, b), c)); }'),
  square: floats('float skinSquare(T a) { return dot(a, a); }'),
  finite: 'bool skinFinite(float a) { return !isnan(a) && !isinf(a); }\n'
    + each('bvec', ['vec'], 'skinFinite(a)').replaceAll('NAME', 'skinFinite'),
  negative: 'bool skinNegative(float a) { return (floatBitsToUint(a) >> 31u) != 0u; }\n'
    + each('bvec', ['vec'], 'skinNegative(a)').replaceAll('NAME', 'skinNegative'),
  rem: wholes('T skinRem(T a, T b) { return a - b * (a / b); }'),
  and: each('bvec', ['bvec', 'bvec'], 'a && b').replaceAll('NAME', 'skinAnd'),
  or: each('bvec', ['bvec', 'bvec'], 'a || b').replaceAll('NAME', 'skinOr'),
  pick: [
    each('vec', ['vec', 'vec', 'bvec'], 'c ? b : a'), each('ivec', ['ivec', 'ivec', 'bvec'], 'c ? b : a'),
    each('uvec', ['uvec', 'uvec', 'bvec'], 'c ? b : a'), each('bvec', ['bvec', 'bvec', 'bvec'], 'c ? b : a'),
  ].join('\n').replaceAll('NAME', 'skinPick'),
  popcount: bits('skinPopcount', `n = n - ((n >> 1u) & 0x55555555u); n = (n & 0x33333333u) + ((n >> 2u) & 0x33333333u);
  return (((n + (n >> 4u)) & 0x0F0F0F0Fu) * 0x01010101u) >> 24u;`),
  clz: bits('skinClz', `if (n == 0u) return 32u; uint c = 0u;
  for (uint s = 16u; s > 0u; s >>= 1u) if ((n >> (32u - s)) == 0u) { c += s; n <<= s; }
  return c;`),
  ctz: bits('skinCtz', `if (n == 0u) return 32u; uint c = 0u;
  for (uint s = 16u; s > 0u; s >>= 1u) if ((n << (32u - s)) == 0u) { c += s; n >>= s; }
  return c;`),
  reverse: bits('skinReverse', `n = ((n >> 1u) & 0x55555555u) | ((n & 0x55555555u) << 1u);
  n = ((n >> 2u) & 0x33333333u) | ((n & 0x33333333u) << 2u); n = ((n >> 4u) & 0x0F0F0F0Fu) | ((n & 0x0F0F0F0Fu) << 4u);
  n = ((n >> 8u) & 0x00FF00FFu) | ((n & 0x00FF00FFu) << 8u); return (n >> 16u) | (n << 16u);`),
  rotate: [
    'uint skinRotate(uint a, uint b) { b &= 31u; return b == 0u ? a : (a << b) | (a >> (32u - b)); }',
    'int skinRotate(int a, int b) { return int(skinRotate(uint(a), uint(b))); }',
    each('uvec', ['uvec', 'uvec'], 'skinRotate(a, b)').replaceAll('NAME', 'skinRotate'),
    each('ivec', ['ivec', 'ivec'], 'skinRotate(a, b)').replaceAll('NAME', 'skinRotate'),
  ].join('\n'),
  addsat: [
    'uint skinAddsat(uint a, uint b) { uint c = a + b; return c < a ? 0xFFFFFFFFu : c; }',
    'int skinAddsat(int a, int b) { int c = a + b; return ((a ^ c) & (b ^ c)) < 0 ? (a < 0 ? -2147483647 - 1 : 2147483647) : c; }',
    each('uvec', ['uvec', 'uvec'], 'skinAddsat(a, b)').replaceAll('NAME', 'skinAddsat'),
    each('ivec', ['ivec', 'ivec'], 'skinAddsat(a, b)').replaceAll('NAME', 'skinAddsat'),
  ].join('\n'),
  subsat: [
    'uint skinSubsat(uint a, uint b) { return a < b ? 0u : a - b; }',
    'int skinSubsat(int a, int b) { int c = a - b; return ((a ^ b) & (a ^ c)) < 0 ? (a < 0 ? -2147483647 - 1 : 2147483647) : c; }',
    each('uvec', ['uvec', 'uvec'], 'skinSubsat(a, b)').replaceAll('NAME', 'skinSubsat'),
    each('ivec', ['ivec', 'ivec'], 'skinSubsat(a, b)').replaceAll('NAME', 'skinSubsat'),
  ].join('\n'),
  extract: `uint skinExtract(uint a, uint at, uint count) { return count == 0u ? 0u : (a >> at) & (0xFFFFFFFFu >> (32u - count)); }
int skinExtract(int a, uint at, uint count) { return count == 0u ? 0 : (a << (32u - at - count)) >> (32u - count); }`,
  modf: floats('T skinModf(T a, out T whole) { whole = trunc(a); return a - whole; }'),
  sincos: floats('T skinSincos(T a, out T c) { c = cos(a); return sin(a); }'),
  refract: [2, 3, 4].map(n => `vec${n} skinRefract(vec${n} i, vec${n} n, float eta) { return refract(i, n, eta); }`).join('\n'),
  at: 'float skinAt(int i) { return skinData[i >> 2][i & 3]; }',
  texel: `vec4 skinTexel(int t, vec2 at) {
  switch (t) {
${Array.from({ length: 7 }, (_, t) => `    ${t === 6 ? 'default' : `case ${t}`}: return textureLod(skinT${t}, at, 0.0);`).join('\n')}
  }
  return vec4(0.0);
}`,
  size: `ivec2 skinSize(int t) {
  switch (t) {
${Array.from({ length: 7 }, (_, t) => `    ${t === 6 ? 'default' : `case ${t}`}: return textureSize(skinT${t}, 0);`).join('\n')}
  }
  return ivec2(1);
}`,
  fetch: `vec4 skinFetch(int t, ivec2 at) {
  switch (t) {
${Array.from({ length: 7 }, (_, t) => `    ${t === 6 ? 'default' : `case ${t}`}: return texelFetch(skinT${t}, at, 0);`).join('\n')}
  }
  return vec4(0.0);
}`,
  tile: `vec4 skinTile(int t, vec2 at, bvec2 wraps) {
  ivec2 size = skinSize(t);
  vec2 half_1 = 0.5 / vec2(size), part = fract(at);
  at = mix(at, part, wraps);
  bvec2 inside = bvec2(!wraps.x || abs(at.x - 0.5) <= 0.5 - half_1.x, !wraps.y || abs(at.y - 0.5) <= 0.5 - half_1.y);
  if (all(inside)) return skinTexel(t, at);
  vec2 spot = at * vec2(size) - 0.5, near = fract(spot);
  ivec2 a = ivec2(floor(spot)), b = a + 1;
  a = ivec2(wraps.x ? (a.x + size.x) % size.x : clamp(a.x, 0, size.x - 1), wraps.y ? (a.y + size.y) % size.y : clamp(a.y, 0, size.y - 1));
  b = ivec2(wraps.x ? b.x % size.x : clamp(b.x, 0, size.x - 1), wraps.y ? b.y % size.y : clamp(b.y, 0, size.y - 1));
  return mix(mix(skinFetch(t, a), skinFetch(t, ivec2(b.x, a.y)), near.x), mix(skinFetch(t, ivec2(a.x, b.y)), skinFetch(t, b), near.x), near.y);
}`,
  cover: `float skinCover(vec2 at, vec2 size, bvec2 fades) {
  vec2 part = clamp(at * size + 0.5, 0.0, 1.0) * clamp((1.0 - at) * size + 0.5, 0.0, 1.0);
  return (fades.x ? part.x : 1.0) * (fades.y ? part.y : 1.0);
}`,
}
