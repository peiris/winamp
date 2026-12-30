const OX = 40, OY = 36, CX = 202 - OX, BED = 316 - OY, LAYERS = 52, LH = 2.5, MW = 124, MH = 130;
const half = y => { const t = y / MH; if (t < 0.07) return 15 + t / 0.07 * 3; const u = (t - 0.07) / 0.93; return u < 0.34 ? 18 + 13 * Math.sin(u / 0.34 * Math.PI / 2) : 31 * Math.pow(Math.max(0, Math.cos((u - 0.34) / 0.66 * Math.PI / 2)), 0.8); };
let run = 0.9, fan = 0, last = 0, level = -1;
const oval = (x, y, a, b) => { const p = []; for (let i = 0; i < 28; i++) { const t = i / 28 * Math.PI * 2; p.push(x + Math.cos(t) * a, y + Math.sin(t) * b); } return p; };
draw("canvas.print", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), playing = player.status === "playing";
  last = time;
  if (playing) { run += step * (1.7 + player.level * 1.6); fan += step * 620; }
  const total = player.duration > 0 ? Math.min(1, player.position / player.duration) : 0.5, want = total * LAYERS;
  level = level < 0 ? want : level + (want - level) * Math.min(1, step * 7);
  const done = Math.max(0, Math.min(LAYERS, Math.floor(level + 0.001))), z = done * LH, r = half(z), top = BED - z;
  const reach = z < 50 ? Math.max(r, 20 + 34 * (1 - z / 60)) : Math.max(3, r), nx = CX + Math.sin(run) * reach * 0.92, tip = top - 1;
  g.image("picture.gantry", CX - 148, tip - 46, 296, 20);
  for (let i = 0; i < done; i++) g.image("picture.layer" + i, CX - MW / 2, BED - (i + 1) * LH, MW, LH);
  if (done > 0 && done < LAYERS) {
    g.color("#7a3204").path(oval(CX, top, r, r * 0.17), { close: true, fill: true });
    g.color("#ffb06e").path(oval(CX, top - 0.5, r - 0.6, r * 0.17 - 0.3), { close: true, fill: true });
    g.color("#d65c0c").path(oval(CX, top - 0.3, r - 4, r * 0.17 - 1.2), { close: true, fill: true });
    g.color("#ff9a4c", 0.9).width(0.8);
    for (let i = -4; i < 5; i++) { const x = i * r / 5, b = (r * 0.17 - 1.3) * Math.sqrt(Math.max(0, 1 - (x / (r - 4)) * (x / (r - 4)))); if (Math.abs(x) < r - 4.5) g.line(CX + x - b, top - 0.3 - b, CX + x + b, top - 0.3 + b); }
  }
  const ax = 118, ay = 16, bx = nx, by = tip - 58, pts = [];
  for (let i = 0; i <= 20; i++) { const t = i / 20, u = 1 - t, c1 = [ax + 60, ay - 6], c2 = [bx, by - 62]; pts.push(u * u * u * ax + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t * t * t * bx, u * u * u * ay + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t * t * t * by); }
  g.color("#0a0b0d").width(5).path(pts).color("#e9eef2").width(3.4).path(pts).color("#ff8a35").width(1.7).path(pts);
  g.image("picture.head", nx - 30, tip - 59, 60, 62);
  g.push().move(nx, tip - 37).turn(fan).image("picture.fan", -14, -14, 28, 28).pop();
  if (done < LAYERS) { g.glow(true); for (let i = 4; i > 0; i--) g.color("#ff8a2a", playing ? 0.2 : 0.07).circle(nx, tip, i * 2.4); g.glow(false); }
});
