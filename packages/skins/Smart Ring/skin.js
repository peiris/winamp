const COLORS = ["#4dffa6","#ff5a7d","#4dffa6","#ff5a7d","#4dffa6","#ff5a7d"], TILES = [[[3.4,3.4],[10.2,7.2],[17,10.5]],[[3.4,3.4],[10.2,5.9],[17,8]],[[3.4,3.4],[10.2,5.2],[17,6.8]],[[3.4,3.4],[10.2,4.7],[17,5.9]],[[3.4,3.4],[10.2,4.4],[17,5.2]],[[3.4,3.4],[10.2,4.1],[17,4.6]],[[3.4,3.4],[10.2,3.8],[17,4.1]],[[3.4,3.4],[10.2,3.6],[17,3.6]],[[3.4,3.6],[10.2,3.6],[17,3.4]],[[3.4,4.1],[10.2,3.8],[17,3.4]],[[3.4,4.6],[10.2,4.1],[17,3.4]],[[3.4,5.2],[10.2,4.4],[17,3.4]],[[3.4,5.9],[10.2,4.7],[17,3.4]],[[3.4,6.8],[10.2,5.2],[17,3.4]],[[3.4,8],[10.2,5.9],[17,3.4]],[[3.4,10.5],[10.2,7.2],[17,3.4]]];
const live = () => player.status === "playing", glow = COLORS.map(() => 0.2);
COLORS.forEach((color, i) => draw("canvas.sensor" + i, (g, w, h, time) => {
  glow[i] += ((live() ? 0.35 + player.bass * 0.8 : 0.12) - glow[i]) * 0.2;
  const k = Math.min(1, glow[i] * (0.75 + 0.35 * Math.sin(time * 3 + i * 1.7)));
  g.push().glow(true);
  for (let r = w / 2; r > 2; r -= 2) g.color(color, 0.1 * k).circle(w / 2, h / 2, r);
  g.glow(false).pop();
}));
TILES.forEach((leds, tile) => draw("canvas.led" + tile, g => {
  const levels = player.levels;
  leds.forEach(([x, y], n) => {
    const side = Math.abs(tile * 3 + n - 23.5) / 24, level = live() ? Math.min(1, (levels[Math.min(19, Math.floor(side * 20))] || 0) * 1.9) : 0.12, wide = 2.6 * Math.sqrt(1 - side * side * 0.8);
    if (level > 0.2) g.color("#ffb347", level * 0.16).rect(x - wide - 0.8, y - 3.4, wide * 2 + 1.6, 6.8);
    g.color("#ffc46b", 0.34 + 0.66 * level).rect(x - wide, y - 1.7, wide * 2, 3.4);
    if (level > 0.45) g.color("#fff3d6", level).rect(x - wide * 0.6, y - 0.8, wide * 1.2, 1.6);
  });
}));
