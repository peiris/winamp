// A spinning wireframe ring. Each segment swells with its own frequency band.
let spin = 0.6, before = 0, soft = new Array(20).fill(0);
const RINGS = 26, SIDES = 10, tint = ["#ff7ad0", "#c884f0", "#9b8cff", "#76b4f0", "#5fe3d3"];
draw("canvas.wire", (g, width, height, time) => {
  const step = Math.min(0.1, Math.max(0, time - before));
  before = time;
  const live = player.status === "playing";
  if (live) spin += step * (0.5 + player.bass * 0.9);
  const levels = player.levels;
  soft = soft.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.3);
  const cx = width / 2, horizon = height * 0.7;
  g.width(0.6);
  for (let i = -8; i <= 8; i++) g.color("#5a4cc0", 0.55).line(cx + i * 9, horizon, cx + i * 34, height);
  for (let i = 0; i < 6; i++) { const k = (i + (spin * 2) % 1) / 6, y = horizon + (height - horizon) * k * k; g.color("#5a4cc0", 0.25 + 0.45 * k).line(0, y, width, y); }
  const cy = height * 0.47, tilt = 1.05 + 0.25 * Math.sin(spin * 0.7), cT = Math.cos(tilt), sT = Math.sin(tilt), cS = Math.cos(spin), sS = Math.sin(spin);
  const rings = [];
  for (let i = 0; i < RINGS; i++) {
    const a = i / RINGS * Math.PI * 2, band = soft[Math.round(Math.abs(i - RINGS / 2) / (RINGS / 2) * 19)], tube = 11 + band * 16, ring = [];
    for (let j = 0; j < SIDES; j++) {
      const b = j / SIDES * Math.PI * 2, r = 43 + tube * Math.cos(b);
      let x = r * Math.cos(a), y = r * Math.sin(a), z = tube * Math.sin(b);
      [y, z] = [y * cT - z * sT, y * sT + z * cT];
      [x, z] = [x * cS + z * sS, z * cS - x * sS];
      const k = 190 / (190 + z);
      ring.push(cx + x * k, cy + y * k, z);
    }
    rings.push(ring);
  }
  for (let i = 0; i < RINGS; i++) {
    const ring = rings[i], next = rings[(i + 1) % RINGS], points = [];
    let depth = 0;
    for (let j = 0; j < SIDES; j++) { points.push(ring[j * 3], ring[j * 3 + 1]); depth += ring[j * 3 + 2] / SIDES; }
    const alpha = 0.95 - 0.6 * Math.min(1, Math.max(0, (depth + 45) / 90));
    g.color(tint[Math.floor(Math.abs(i - RINGS / 2) / (RINGS / 2) * 4.99)], alpha).width(0.8).path(points, { close: true });
    for (let j = 0; j < SIDES; j++) g.line(ring[j * 3], ring[j * 3 + 1], next[j * 3], next[j * 3 + 1]);
  }
});
