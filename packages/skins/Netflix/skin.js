const bars = [];
for (let x = 0, i = 0; x < 206; i++) { const r = Math.abs(Math.sin(i * 12.9898) * 43758.5453) % 1, w = [1, 1.6, 2.6, 3.6][Math.floor(r * 4)]; bars.push([x, w]); x += w + [1.2, 1.8, 2.6][i % 3]; }
draw("canvas.barcode", (g, w, h, time) => {
  const live = player.status === "playing" || player.status === "paused";
  g.color("#2A1312");
  bars.forEach(([x, wide]) => {
    const at = x / 212 * 18, k = Math.floor(at), v = player.levels[k] * (1 - at + k) + player.levels[k + 1] * (at - k);
    const tall = live ? 5 + Math.min(1, v * 1.15) * (h - 5) : h;
    g.rect(x, h - tall, wide, tall);
  });
});
