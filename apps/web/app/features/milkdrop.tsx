'use client'

import { useEffect, useRef } from 'react'

const corners = `
attribute vec2 corner;
varying vec2 uv;
void main() {
  uv = corner * .5 + .5;
  gl_Position = vec4(corner, 0, 1);
}`
const warp = `
precision highp float;
varying vec2 uv;
uniform sampler2D before;
uniform float time, aspect;
vec3 ink(float t) { return .5 + .5 * cos(6.2832 * (t + vec3(0, .36, .62))); }
void main() {
  vec2 p = (uv - .5) * vec2(aspect, 1);
  float r = length(p), a = atan(p.y, p.x);
  float turn = .013 * sin(time * .21) + .009 * sin(r * 9. - time * .8);
  vec2 q = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * p * (.981 + .008 * sin(a * 6. + time * .5));
  q += .0022 * vec2(sin(p.y * 11. + time * 1.1), cos(p.x * 9. - time * .9));
  vec3 color = texture2D(before, q / vec2(aspect, 1) + .5).rgb * .974 - .0025;
  float beat = pow(.5 + .5 * cos(time * 6.2832 * 1.03), 5.);
  float ring = .15 + .05 * beat + .055 * sin(a * 6. + time * 1.3) + .018 * sin(a * 18. - time * 5.);
  color += ink(time * .06 + a * .16) * smoothstep(.009, 0., abs(r - ring)) * .75;
  float wave = .11 * sin(p.x * 7. + time * 2.1) * cos(p.x * 3.1 - time) + .02 * sin(p.x * 47. + time * 11.) * (.4 + beat);
  color += ink(time * .06 + .45 + p.x * .25) * smoothstep(.007, 0., abs(p.y - wave)) * .5;
  gl_FragColor = vec4(clamp(color, 0., 1.), 1);
}`
const show = `
precision highp float;
varying vec2 uv;
uniform sampler2D before;
void main() {
  vec3 color = texture2D(before, uv).rgb + texture2D(before, 1. - uv).rgb * .55;
  color = 1. - exp(-color * 1.5);
  gl_FragColor = vec4(color * color * (3. - 2. * color), 1);
}`

const shortestFrame = 13

function start(canvas: HTMLCanvasElement) {
  const gl = canvas.getContext('webgl', { alpha: false, antialias: false, preserveDrawingBuffer: true })
  if (!gl) return
  const program = (fragment: string) => {
    const made = gl.createProgram()
    for (const [type, source] of [[gl.VERTEX_SHADER, corners], [gl.FRAGMENT_SHADER, fragment]] as const) {
      const shader = gl.createShader(type)!
      gl.shaderSource(shader, source)
      gl.compileShader(shader)
      gl.attachShader(made, shader)
    }
    gl.bindAttribLocation(made, 0, 'corner')
    gl.linkProgram(made)
    return made
  }
  const [warping, showing] = [program(warp), program(show)]
  const [timeAt, aspectAt] = ['time', 'aspect'].map(name => gl.getUniformLocation(warping, name))
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW)
  gl.enableVertexAttribArray(0)
  gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0)

  const { width, height } = canvas
  const pages = [0, 1].map(() => {
    const texture = gl.createTexture()
    gl.bindTexture(gl.TEXTURE_2D, texture)
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, width, height, 0, gl.RGBA, gl.UNSIGNED_BYTE, null)
    for (const side of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, side, gl.CLAMP_TO_EDGE)
    for (const size of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, size, gl.LINEAR)
    const buffer = gl.createFramebuffer()
    gl.bindFramebuffer(gl.FRAMEBUFFER, buffer)
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, texture, 0)
    return { texture, buffer }
  })
  let time = 4
  const step = () => {
    time += 1 / 60
    gl.useProgram(warping)
    gl.uniform1f(timeAt, time)
    gl.uniform1f(aspectAt, width / height)
    gl.bindFramebuffer(gl.FRAMEBUFFER, pages[1].buffer)
    gl.bindTexture(gl.TEXTURE_2D, pages[0].texture)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
    pages.reverse()
  }
  const draw = () => {
    gl.useProgram(showing)
    gl.bindFramebuffer(gl.FRAMEBUFFER, null)
    gl.bindTexture(gl.TEXTURE_2D, pages[0].texture)
    gl.drawArrays(gl.TRIANGLES, 0, 3)
  }
  gl.viewport(0, 0, width, height)
  for (let i = 0; i < 150; i++) step()
  draw()
  return () => {
    step()
    draw()
  }
}

export function Milkdrop() {
  const canvas = useRef<HTMLCanvasElement>(null)

  useEffect(() => {
    const next = start(canvas.current!)
    if (!next || matchMedia('(prefers-reduced-motion: reduce)').matches) return
    let request = 0
    let last = 0
    const run = (now: number) => {
      request = requestAnimationFrame(run)
      if (now - last < shortestFrame) return
      last = now
      next()
    }
    const observer = new IntersectionObserver(([{ isIntersecting }]) => {
      cancelAnimationFrame(request)
      if (isIntersecting) request = requestAnimationFrame(run)
    })
    observer.observe(canvas.current!)
    return () => {
      observer.disconnect()
      cancelAnimationFrame(request)
    }
  }, [])

  return (
    <>
      <canvas ref={canvas} className="absolute inset-0 size-full object-cover" width="1120" height="640" />
      <i className="absolute inset-x-0 bottom-0 h-1/2 bg-linear-to-t from-black/85 to-transparent" />
    </>
  )
}
