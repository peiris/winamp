const INK = "#16130f";
draw("canvas.bars", (g, width, height) => {
  const step = width / 20, floor = height - 1;
  g.color(INK);
  g.rect(0, floor, width, 1);
  player.levels.forEach((v, i) => {
    const h = Math.max(1, Math.round(v * (height - 6))), x = i * step + 1, w = step - 2;
    if (i % 2) g.rect(x, floor - h, w, h);
    else {
      g.width(1).box(x, floor - h, w, h);
      for (let y = floor - 2; y > floor - h; y -= 2) g.rect(x, y, w, 0.9);
    }
    g.rect(x, floor - Math.max(2, player.peaks[i] * (height - 6)) - 2, w, 1);
  });
});
