const TONES = ["#3F9BF0", "#58E0C0", "#FFD36B", "#FF9AD0"];
const seedOf = n => { const v = Math.sin(n * 127.1 + 4.1) * 43758.5; return v - Math.floor(v); };
draw("canvas.die", (g, w, h, time) => {
  const cols = 20, rows = 6, cw = w / cols, ch = h / rows, live = player.status === "playing";
  player.levels.forEach((level, c) => {
    const high = Math.min(1, level) * rows;
    for (let r = 0; r < rows; r++) {
      const on = r < high, y = h - (r + 1) * ch, cut = 0.35 + 0.3 * seedOf(c * 7 + r), tone = TONES[Math.min(3, Math.floor(r * 4 / rows))];
      g.color(tone, on ? Math.min(1, 0.55 + high - r) : 0.13);
      g.rect(c * cw + 0.8, y + 0.6, (cw - 1.6) * cut - 0.4, ch - 1.4);
      g.rect(c * cw + 0.8 + (cw - 1.6) * cut + 0.4, y + 0.6, (cw - 1.6) * (1 - cut) - 0.4, ch - 1.4);
      if (on && live && seedOf(Math.floor(time * 9) + c * 13 + r) > 0.82) g.color("#FFFFFF", 0.7).rect(c * cw + 0.8, y + 0.6, (cw - 1.6) * cut - 0.4, ch - 1.4);
    }
  });
});
