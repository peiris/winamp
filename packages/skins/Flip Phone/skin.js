let soft = new Array(20).fill(0), seen = 0, phase = 0, swing = 0, amp = 0;
const bend = (level, x) => { const p = x * 9, i = Math.floor(p), f = p - i, k = (1 - Math.cos(f * Math.PI)) / 2; return (level[i] || 0) * (1 - k) + (level[Math.min(9, i + 1)] || 0) * k; };
draw("canvas.wave", (g, w, h, time) => {
  const dt = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing";
  seen = time;
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0) - v) * 0.35);
  if (live) { phase += dt * 2.6; swing += dt * 3.4; }
  amp += ((live ? 3 + player.bass * 7 : 0) - amp) * 0.06;
  part("picture.charm").turn(Math.sin(swing) * amp);
  const pairs = Array.from({ length: 10 }, (_, i) => Math.max(soft[i * 2], soft[i * 2 + 1])), hues = ["#5B2FD0", "#FF6FD0", "#5EC8FF"];
  for (let k = 0; k < 3; k++) {
    const pts = [], lift = 0.95 - k * 0.24;
    for (let i = 0; i <= 28; i++) { const x = i / 28, y = bend(pairs, x) * h * lift + 4 + (2 - k) * 5 + Math.sin(x * 7 + phase + k * 1.7) * 3; pts.push(x * w, Math.max(0, h - y)); }
    g.color(hues[k], 0.62).path([...pts, w, h, 0, h], { close: true, fill: true });
    g.width(1.1).color("#FFFFFF", 0.75).path(pts, { close: false, fill: false });
  }
  for (let i = 0; i < 9; i++) { const y = h - ((phase * 6 + i * 17) % h), x = (i * 37 + Math.sin(phase + i) * 5) % w; g.color("#FFFFFF", live ? 0.35 + 0.5 * y / h : 0.2).circle(Math.max(1, x), y, 0.7 + (i % 3) * 0.4); }
});
