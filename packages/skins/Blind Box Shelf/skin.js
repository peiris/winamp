const tube = new Array(20).fill(0), hue = ["#FF8FC7", "#FFA3B8", "#FFC08F", "#FFE07A", "#B7F0A0", "#86E8E0", "#8FC6FF"];
draw("canvas.tubes", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, cw = w / 20;
  for (let i = 0; i < 20; i++) {
    tube[i] += ((live ? Math.pow(levels[i], 0.65) : 0) - tube[i]) * 0.35;
    const n = 11, lit = Math.max(1, Math.round(tube[i] * n));
    for (let k = 0; k < n; k++) g.color(k < lit ? hue[Math.floor(i * 7 / 20)] : "#2A1650", k < lit ? 0.95 : 0.35).circle(i * cw + cw / 2, h - 6 - k * (h - 10) / n, 3.600);
  }
});
