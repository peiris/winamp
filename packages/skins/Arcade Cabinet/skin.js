let soft, clock = 0, seen = 0;
const CAR = ["......wwww......", ".....wcccmm.....", "...mmwccccmmmm..", "ymmmmmmmmmmmmmmw", "yomMMMMMMMMMMMmw", "...kk.kkkk.kk..."];
const INKS = { w: "#FFFFFF", c: "#7CF3FF", m: "#FF3D9A", M: "#B41E8C", y: "#FFD23E", o: "#FF8A2B", k: "#37E0EA" };
const RUNS = [];
CAR.forEach((row, y) => { let x = 0; while (x < row.length) { const c = row[x]; let e = x + 1; while (e < row.length && row[e] === c) e++; if (c !== ".") RUNS.push([x, y, e - x, INKS[c]]); x = e; } });
const TINTS = ["#FF3D9A", "#FF8A2B", "#FFD23E", "#37E0EA"];
draw("canvas.game", (g, w, h, time) => {
  const live = player.status === "playing", levels = player.levels, step = Math.min(0.1, Math.max(0, time - seen));
  seen = time;
  if (live) clock += step;
  soft = (soft || Array.from(levels)).map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.4);
  g.gradient(["#0A0719", "#2A1360", "#8A1E7A"], 0, 0, 0, h).rect(0, 0, w, h);
  for (let i = 0; i < 22; i++) { const x = (i * 47 - clock * (3 + i % 3 * 2)) % w; g.color("#FFFFFF", 0.35 + 0.6 * ((i * 7) % 5) / 5).rect(x < 0 ? x + w : x, 24 + (i * 29) % 44, 1.5, 1.5); }
  const ground = h - 32;
  for (let r = 0; r < 9; r++) { const half = [10, 15, 18, 20, 21, 22, 22, 22, 22][r]; if (r !== 5 && r !== 7) g.color(r < 3 ? "#FFD23E" : r < 6 ? "#FF8A2B" : "#FF3D9A", 1).rect(w * 0.72 - half, ground - 60 + r * 5, half * 2, r > 3 ? 4 : 5); }
  const n = 20, cw = w / n;
  for (let i = 0; i < n; i++) {
    const rows = 1 + Math.round(Math.min(1, soft[i]) * 9), top = ground - rows * 6.4;
    g.color("#120A30", 1).rect(i * cw, top - 2, cw - 1, ground - top + 2);
    for (let r = 0; r < rows; r++) g.color(TINTS[Math.min(3, Math.floor((rows - 1 - r) / 2.5))], 1).rect(i * cw + 1.4, ground - (r + 1) * 6.4 + 1.2, cw - 3.8, 4.4);
  }
  g.color("#120A30", 1).rect(0, ground, w, h - ground);
  g.color("#37E0EA", 1).rect(0, ground, w, 1.6);
  for (let i = 0; i < 8; i++) { const x = ((i * 30 - clock * 70) % 240 + 240) % 240 - 20; g.color("#FFD23E", 0.95).rect(x, ground + 7, 14, 2); }
  const beat = live ? Math.min(1, player.bass) : 0, cx = 34, cy = Math.round((ground - 44 - beat * 15 + Math.sin(clock * 2.4) * 3) / 2) * 2, p = 2.2;
  for (let i = 0; i < 3; i++) {
    const x = ((i * 86 + 150 - clock * 46) % 258 + 258) % 258 - 20, y = 40 + i * 9;
    if (x < 40 && x > 10) continue;
    g.color("#FFFFFF", 1).rect(x + 5, y, 2, 11).rect(x + 7, y, 5, 2).rect(x + 10, y + 2, 2, 3).rect(x, y + 9, 7, 5);
  }
  if (live) g.color("#FFD23E", 1).rect(cx - 5 - Math.round(clock * 16) % 3 * 3, cy + 3 * p, 6 + Math.round(clock * 16) % 3 * 3, 2 * p);
  RUNS.forEach(r => g.color(r[3], 1).rect(cx + r[0] * p, cy + r[1] * p, r[2] * p + 0.2, p + 0.2));
});
