let soft = new Array(20).fill(0), seen = 0, dist = 0, sway = 0;
draw("canvas.world", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", levels = player.levels, sky = h * 0.62;
  seen = time;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.3);
  if (live) { dist += step * (0.7 + player.bass * 0.8); sway += step; }
  g.gradient(["#2B1B5E", "#8A2E7E", "#FF6A5B", "#FFC46B"], 0, 0, 0, sky).rect(0, 0, w, sky);
  for (let i = 0; i < 16; i++) g.color("#FFFFFF", 0.35 + 0.35 * Math.abs(Math.sin(i * 3.1 + sway))).circle((i * 71) % w, (i * 29) % 34 + 3, 0.7);
  g.color("#FFE9A8", 0.22).circle(w / 2, sky - 12, 34);
  g.gradient(["#FFF6C8", "#FFB03B"], 0, sky - 36, 0, sky).circle(w / 2, sky - 12, 24);
  const ridge = (color, scale, base, flip) => {
    const pts = [0, sky];
    for (let i = 0; i < 40; i++) { const k = Math.abs(i - 19.5) / 19.5, v = soft[Math.min(19, Math.floor((flip ? k : 1 - k) * 19))]; pts.push(i * w / 39, sky - base * (0.6 + 0.4 * Math.sin(i * 1.9 + (flip ? 2 : 0))) - v * scale * (i % 2 ? 1 : 0.55)); }
    pts.push(w, sky);
    g.color(color, 1).path(pts, { close: true, fill: true });
  };
  ridge("#7A2C78", 46, 9, true);
  ridge("#3C1F63", 30, 5, false);
  g.gradient(["#3A1B63", "#150E2B"], 0, sky, 0, h).rect(0, sky, w, h - sky);
  g.width(0.8);
  for (let i = -12; i <= 12; i++) g.color("#FF5F93", 0.7).line(w / 2 + i * 10, sky, w / 2 + i * 48, h);
  for (let i = 0; i < 8; i++) { const k = (i + dist % 1) / 8, y = sky + (h - sky) * k * k; g.color("#FF5F93", 0.25 + 0.6 * k).line(0, y, w, y); }
  g.color("#FFD9A0", 1).line(0, sky, w, sky);
  const x = w / 2 + Math.sin(sway * 0.8) * 52, y = h - 24 - Math.sin(sway * 2.1) * 3, t = Math.cos(sway * 0.8) * 7;
  g.color("#000000", 0.35).path([x - 24, h - 5, x + 24, h - 5, x + 12, h - 9, x - 12, h - 9], { close: true, fill: true });
  g.color("#FFC93C", live ? 0.75 : 0.25).path([x - 6, y + 4, x + 6, y + 4, x, y + 11 + (live ? player.level * 9 : 0)], { close: true, fill: true });
  g.color("#B9C4DA", 1).path([x, y - 12, x - 28, y + 6 + t, x - 6, y + 4], { close: true, fill: true });
  g.color("#F6EDDC", 1).path([x, y - 12, x + 28, y + 6 - t, x + 6, y + 4], { close: true, fill: true });
  g.color("#FF7B2E", 1).path([x, y - 14, x - 6, y + 5, x + 6, y + 5], { close: true, fill: true });
  g.color("#1E2A44", 1).path([x, y - 7, x - 2.600, y, x + 2.600, y], { close: true, fill: true });
});
const ring = kind => (g, w, h) => {
  const m = w / 2, n = 44, live = player.status === "playing";
  for (let i = 0; i < n; i++) {
    const a = i / n * Math.PI * 2, side = i < n / 2 ? i : n - 1 - i, v = soft[Math.min(19, Math.floor(side * 20 / (n / 2)))];
    const glow = live ? Math.min(1, 0.35 + v * 1.1) : 0.3, a0 = a - 0.075, a1 = a + 0.075, r = 25.3;
    g.width(3).color(kind ? "#FF7B2E" : "#FFC93C", glow).line(m + r * Math.sin(a0), m - r * Math.cos(a0), m + r * Math.sin(a1), m - r * Math.cos(a1));
  }
};
draw("canvas.ringL", ring(0));
draw("canvas.ringR", ring(1));
player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.softer", () => player.setVolume(Math.max(0, player.volume - 5)));
