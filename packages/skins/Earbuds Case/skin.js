let soft = new Array(20).fill(0), seen = 0, phase = 0, amp = 0;
draw("canvas.wave", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", levels = player.levels, mid = h / 2;
  seen = time;
  soft = soft.map((v, i) => v + ((live ? levels[i] || 0 : 0) - v) * 0.35);
  amp += ((live ? 1 : 0) - amp) * 0.08;
  phase += step * (live ? 2.4 : 0.5);
  const n = 40, cw = w / n;
  for (let i = 0; i < n; i++) {
    const k = Math.abs(i - 19.5) / 19.5, v = soft[Math.min(19, Math.floor(k * 19))], tall = Math.max(2.2, (0.12 + v * 1.05 * (0.72 + 0.28 * Math.sin(phase * 2 + i * 0.9))) * h * (1 - k * 0.25)), top = Math.min(h, tall);
    g.color(k < 0.3 ? "#FFF1D6" : k < 0.65 ? "#FFC46F" : "#FF7D8B", 1).rect(i * cw + 1, mid - top / 2, cw - 2, top);
  }
});
draw("canvas.pulse", (g, w, h) => {
  for (const x of [47, w - 47]) for (let i = 0; i < 4; i++) {
    const p = (phase * 0.35 + i / 4) % 1;
    g.width(1.6).color("#FFC46F", amp * (1 - p) * (0.25 + 0.75 * player.level)).ring(x, 54, 29 + p * 34);
  }
});
