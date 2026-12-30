const HUES = ["#ff7a3c","#ff4f86","#b45cff","#4c8dff","#2fe0cf"].map(h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)));
const hue = t => { const p = Math.max(0, Math.min(0.999, t)) * (HUES.length - 1), i = Math.floor(p), k = p - i; return "#" + HUES[i].map((v, n) => Math.round(v + (HUES[i + 1][n] - v) * k).toString(16).padStart(2, "0")).join(""); };
const COLS = 68, SHADE = Array.from({ length: COLS }, (_, i) => hue(i / (COLS - 1)));
const lit = (c, a) => "#" + [1, 3, 5].map((p, n) => Math.round([13, 17, 28][n] + (parseInt(c.slice(p, p + 2), 16) - [13, 17, 28][n]) * Math.max(0, Math.min(1, a))).toString(16).padStart(2, "0")).join("");
let soft = new Array(20).fill(0), seen = 0, phase = 0;
const levelAt = t => { const p = t * 18.99, i = Math.floor(p), k = p - i; return soft[i] * (1 - k) + soft[i + 1] * k; };
draw("canvas.glow", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", levels = player.levels;
  seen = time;
  phase += step * (live ? 1.6 : 0.35);
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.35);
  const cw = w / COLS;
  for (let i = 0; i < COLS; i++) {
    const level = levelAt(i / (COLS - 1)), wave = 0.5 + 0.5 * Math.sin(phase - i * 0.16);
    for (let r = 0; r < 3; r++) {
      const reach = Math.max(0, Math.min(1, level * 3.2 - (2 - r) * 0.75));
      g.color(lit(SHADE[i], 0.26 + wave * 0.12 + reach * 0.75), 1).rect(i * cw, r * h / 3, cw + 0.5, h / 3 + 0.5);
    }
  }
  const n = player.index;
  if (n >= 0 && n < 10 && player.count) g.color("#FFF3DC", 1).rect(74.60 + n * 46.4 - 0.5, 4 - 1.5, 46.4 + 1, 47 + 3);
});
draw("canvas.lip", (g, w, h) => {
  const cw = w / COLS;
  for (let i = 0; i < COLS; i++) g.color(lit(SHADE[i], 0.35 + levelAt(Math.min(1, Math.abs(i - COLS / 2 + 0.5) / (COLS / 2))) * 0.9), 1).rect(i * cw, 0, cw + 0.5, h);
});
for (let i = 0; i < 10; i++) player.on("click", "button.n" + i, () => player.playTrack(i));
