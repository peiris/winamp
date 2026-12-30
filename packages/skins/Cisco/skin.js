const hash = n => { const v = Math.sin(n * 91.7 + 2.3) * 43758.5; return v - Math.floor(v); };
draw("canvas.ports", (g, w, h, time) => {
  const cols = 12, pitch = 24, levels = player.levels, live = player.status === "playing", beat = Math.floor(time * 12);
  for (let i = 0; i < cols * 2; i++) {
    const c = i % cols, low = i >= cols, x = c * pitch, y = low ? h - 8 : 2, level = Math.min(1, levels[Math.min(19, Math.floor(i * 20 / (cols * 2)))] || 0);
    const busy = live && level > 0.05 && hash(beat + i * 17) < 0.35 + level * 0.65;
    const link = level > 0.02, hot = level > 0.6;
    const lamp = (lx, color, on, power) => {
      g.color("#000000", 0.8).rect(lx, y, 8, 6);
      if (on) { g.color(color, 0.25 * power).rect(lx - 1.5, y - 1.5, 11, 9); g.color(color, 0.45 + 0.55 * power).rect(lx + 0.8, y + 0.8, 6.4, 4.4); g.color("#FFFFFF", 0.55 * power).rect(lx + 2, y + 1.4, 4, 1.4); }
      else g.color(color, 0.2).rect(lx + 0.8, y + 0.8, 6.4, 4.4);
    };
    lamp(x + 1.5, "#4DFF6A", link || busy, Math.min(1, 0.4 + level));
    lamp(x + 11.5, "#FFA62B", hot || busy, hot ? 1 : 0.7);
  }
});
