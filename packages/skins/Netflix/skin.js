const bars = [];
for (let x = 0, i = 0; x < 206; i++) { const r = Math.abs(Math.sin(i * 12.9898) * 43758.5453) % 1, w = [1, 1.6, 2.6, 3.6][Math.floor(r * 4)]; bars.push([x, w]); x += w + [1.2, 1.8, 2.6][i % 3]; }
draw("canvas.barcode", (g, w, h) => {
  g.color("#2A1312");
  bars.forEach(([x, wide]) => g.rect(x, 0, wide, h));
});
