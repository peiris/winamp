export interface P {
  x: number
  y: number
}

export interface Size {
  w: number
  h: number
}

export interface Edges {
  top: number
  right: number
  bottom: number
  left: number
}

export const pt = (x: number, y: number): P => ({ x, y })
export const clamp = (value: number, low: number, high: number) => Math.min(high, Math.max(low, value))

export class R {
  constructor(
    readonly x: number,
    readonly y: number,
    readonly w: number,
    readonly h: number,
  ) {}
  get maxX() {
    return this.x + this.w
  }
  get maxY() {
    return this.y + this.h
  }
  get midX() {
    return this.x + this.w / 2
  }
  get midY() {
    return this.y + this.h / 2
  }
  inset(dx: number, dy = dx) {
    return new R(this.x + dx, this.y + dy, this.w - 2 * dx, this.h - 2 * dy)
  }
  offset(dx: number, dy: number) {
    return new R(this.x + dx, this.y + dy, this.w, this.h)
  }
  contains(p: P) {
    return p.x >= this.x && p.x < this.maxX && p.y >= this.y && p.y < this.maxY
  }
  holds(r: R) {
    return r.x >= this.x && r.y >= this.y && r.maxX <= this.maxX && r.maxY <= this.maxY
  }
  intersects(r: R) {
    return r.x < this.maxX && r.maxX > this.x && r.y < this.maxY && r.maxY > this.y
  }
  intersection(r: R) {
    const x = Math.max(this.x, r.x)
    const y = Math.max(this.y, r.y)
    return new R(x, y, Math.max(0, Math.min(this.maxX, r.maxX) - x), Math.max(0, Math.min(this.maxY, r.maxY) - y))
  }
  union(r: R) {
    const x = Math.min(this.x, r.x)
    const y = Math.min(this.y, r.y)
    return new R(x, y, Math.max(this.maxX, r.maxX) - x, Math.max(this.maxY, r.maxY) - y)
  }
}

export const rect = (x: number, y: number, w: number, h: number) => new R(x, y, w, h)
