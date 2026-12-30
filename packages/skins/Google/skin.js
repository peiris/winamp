const ORDER = [0, 1, 2, 0, 3, 1], WIDE = [0.22,0.28,0.38,0.48,0.45,0.68,0.78,0.22,0.31,0.31,0.35,0.6,0.24,0.3,0.24,0.4,0.51,0.51,0.51,0.51,0.51,0.51,0.51,0.51,0.51,0.51,0.27,0.24,0.55,0.61,0.55,0.39,0.77,0.71,0.61,0.71,0.76,0.57,0.54,0.72,0.8,0.36,0.36,0.74,0.58,0.91,0.8,0.76,0.59,0.76,0.74,0.48,0.69,0.74,0.7,0.99,0.74,0.63,0.6,0.35,0.4,0.35,0.51,0.56,0.22,0.42,0.53,0.41,0.54,0.41,0.35,0.48,0.55,0.28,0.25,0.52,0.27,0.8,0.55,0.5,0.54,0.53,0.39,0.35,0.36,0.54,0.47,0.73,0.48,0.47,0.42,0.37,0.27,0.37,0.53];
const wide = c => WIDE[c.charCodeAt(0) - 32] || 0.6;
draw("canvas.doodle", (g, w, h, time) => {
  let words = player.title || "Winamp";
  if (words.length > 40) words = words.slice(0, 38) + "..";
  const letters = [...words], total = letters.reduce((sum, c) => sum + wide(c), 0);
  const size = Math.min(58, (w - 12) / total), k = size / 58;
  let x = (w - total * size) / 2, n = 0;
  letters.forEach((c, i) => {
    const lift = player.status === "playing" ? player.levels[Math.floor(i * 14 / letters.length)] * 10 : 0;
    const y = (h - 70 * k) / 2 + 3 - lift, code = c.charCodeAt(0);
    if (c !== " ") {
      const ink = ORDER[n++ % 6];
      if (code < 127) g.image("picture.l" + code + "-" + ink, x - 8 * k, y, Math.round(wide(c) * 58 + 16) * k, 76 * k);
      else g.color(["#3b63d9", "#d8322b", "#f2b81d", "#1f9a4c"][ink]).text(c, x, y + 12 * k, size * 0.8, "left");
    }
    x += wide(c) * size;
  });
});
