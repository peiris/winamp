let soft = new Array(20).fill(0), turn = 0, last = 0;
draw("canvas.ring", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", levels = player.levels, mid = w / 2, high = h / 2;
  last = time;
  if (live) turn += step * 0.9;
  soft = soft.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.35);
  const N = 100;
  for (let i = 0; i < N; i++) {
    const a = i / N * Math.PI * 2 - Math.PI / 2, side = Math.min(i, N - i) / (N / 2), v = soft[Math.min(19, Math.floor(side * 20))];
    let near = Math.abs(((i / N - turn / 6) % 1 + 1.5) % 1 - 0.5) * 2;
    near = Math.max(0, near - 0.72) / 0.28;
    const x = Math.cos(a), y = Math.sin(a), glow = Math.min(1, 0.36 + v * 0.8 + (live ? near * 0.45 : 0));
    g.color(v > 0.66 ? "#E0FFF6" : "#54E3C0", glow).width(3.4).line(mid + x * (w / 2 - 14.6), high + y * (h / 2 - 11.6), mid + x * (w / 2 - 9.6), high + y * (h / 2 - 8.2));
  }
});
