let soft = new Array(12).fill(0);
draw("canvas.bars", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, z = w / 12;
  soft = soft.map((v, i) => v + ((live ? levels[Math.floor(i * 1.5)] || 0 : 0) - v) * 0.4);
  g.color("#0A1C3C", 1);
  soft.forEach((v, i) => { const n = 1 + Math.round(Math.min(1, v) * 4); for (let k = 0; k < n; k++) g.rect(i * z + 0.4, h - 2 - k * 2.5, z - 0.8, 1.8); });
});
