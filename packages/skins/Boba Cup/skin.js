const beads = [], spare = [];
[[7, 14.5, 9, 58], [10, 15.6, 8.2, 47], [10, 14.8, 8.6, 35], [11, 14.7, 9, 23.5], [10, 14.2, 9.2, 12.5]].forEach(([n, gap, r, up], row) => {
  for (let i = 0; i < n; i++) { const dx = (i - (n - 1) / 2) * gap; beads.push({ x: 93 + dx + ((i * 5 + row * 3) % 4 - 1.5) * 0.7, floor: 205 - up - r * 0.35 - Math.abs(dx) ** 3 / 70000 + (row === 0 ? (i * 7 % 5) : 0), r, y: 0, v: 0, band: (i * 2 + row * 3) % 20, turn: (i * 83 + row * 40) % 360, tone: row }); }
});
let before = 0, old = new Array(20).fill(0);
draw("canvas.pearls", (g, w, h, time) => {
  const step = Math.min(0.05, Math.max(0, time - before)), live = player.status === "playing", levels = player.levels;
  before = time;
  beads.forEach((b, i) => {
    const level = levels[b.band] || 0;
    if (live && b.y <= 0.5 && level > 0.12 && (level > old[b.band] + 0.02 || (i * 13 + Math.floor(time * 6)) % 7 === 0)) b.v = 60 + level * (150 + (i % 4) * 22) * (b.tone < 3 ? 1.15 : 0.7);
    if (b.y > 0 || b.v > 0) {
      b.v -= 330 * step; b.y += b.v * step; b.turn += b.v * step * 1.6;
      if (b.y <= 0) { b.y = 0; b.v = b.v < -70 ? -b.v * 0.36 : 0; }
      if (b.y > 120) { b.y = 120; b.v = Math.min(0, b.v); }
    }
    const x = b.x, y = b.floor - b.y, d = b.r * 2;
    g.color("#4a2008", 0.28).circle(x + 0.8, y + 1.8, b.r);
    g.image("picture.pearl", x - b.r, y - b.r, d, d);
    if (b.tone < 2) g.color("#a8672f", b.tone ? 0.12 : 0.24).circle(x, y, b.r);
  });
  old = levels.slice ? levels.slice() : old;
});
