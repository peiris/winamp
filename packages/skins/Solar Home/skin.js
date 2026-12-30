const CELLS = [[16.2,96.8,55.7,96.8,72.7,58.6,34,58.6],[61.2,96.8,100.8,96.8,116.8,58.6,78.1,58.6],[106.2,96.8,145.8,96.8,160.9,58.6,122.1,58.6],[151.3,96.8,190.8,96.8,204.9,58.6,166.2,58.6],[196.3,96.8,235.9,96.8,249,58.6,210.3,58.6],[241.3,96.8,280.9,96.8,293.1,58.6,254.3,58.6],[37.3,51.4,75.9,51.4,92.9,13.2,55.2,13.2],[81.2,51.4,119.8,51.4,135.8,13.2,98.1,13.2],[125.1,51.4,163.7,51.4,178.7,13.2,141,13.2],[169,51.4,207.6,51.4,221.6,13.2,183.9,13.2],[212.9,51.4,251.4,51.4,264.6,13.2,226.9,13.2],[256.8,51.4,295.3,51.4,307.5,13.2,269.8,13.2]], ROOMS = [[5,84,28,34],[39,84,28,34],[73,84,28,34],[107,84,28,34],[141,84,28,34],[185,6,46,36]];
let shine = 0.12, last = 0, soft = new Array(6).fill(0), glow = new Array(6).fill(0.7);
draw("canvas.roof", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels;
  last = time;
  if (live) shine += step * 0.16;
  soft = soft.map((v, i) => v + ((live ? Math.max(levels[i * 3], levels[i * 3 + 1]) : 0) - v) * 0.25);
  const sweep = (shine % 1) * 1.6 - 0.3;
  CELLS.forEach((c, i) => {
    const col = i % 6, row = i < 6 ? 0 : 1, v = Math.max(0, soft[col] - row * 0.3);
    if (v > 0.02) g.color("#8FD0FF", v * 0.6).path(c, { close: true, fill: true });
    const lean = (p, y) => { const t = (y - c[1]) / (c[5] - c[1]); return c[0] + (c[6] - c[0]) * t + (c[2] - c[0] + (c[4] - c[6] - c[2] + c[0]) * t) * p; };
    for (let k = 0; k < 7; k++) {
      const near = 1 - Math.abs((col + (k + 0.5) / 7) / 6 + (row ? 0.05 : 0) - sweep) / 0.12;
      if (near > 0) g.color("#FFFFFF", near * 0.62).path([lean(k / 7, c[1]), c[1], lean((k + 1) / 7, c[1]), c[1], lean((k + 1) / 7, c[5]), c[5], lean(k / 7, c[5]), c[5]], { close: true, fill: true });
    }
  });
});
draw("canvas.rooms", (g) => {
  const live = player.status === "playing", levels = player.levels;
  ROOMS.forEach((r, i) => {
    const want = live ? (i === 5 ? player.bass : Math.max(levels[i * 4], levels[i * 4 + 1])) : 0.02;
    glow[i] += (Math.min(1, want * 1.15 + 0.3) - glow[i]) * 0.22;
    const v = glow[i];
    g.color("#0E1B3A", (1 - v) * 0.72).rect(r[0], r[1], r[2], r[3]);
    if (v > 0.45) for (let k = 1; k <= 4; k++) g.color("#FFD66B", (v - 0.4) * 0.16).rect(r[0] - k * 1.3, r[1] - k * 1.3, r[2] + k * 2.6, r[3] + k * 2.6);
  });
});
