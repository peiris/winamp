let last = 0, nextBlink = 2, blink = 0, lookX = 0, lookY = 0, wantX = 0, wantY = 0, nextLook = 1, open = 1, bars = new Array(12).fill(0);
const pill = (g, x, y, w, h) => {
  const r = Math.min(w, h) / 2, pts = [], up = h > w;
  for (let i = 0; i <= 24; i++) { const a = Math.PI * (i / 12);
    const cx = up ? x + r : (Math.cos(a) > 0 ? x + w - r : x + r), cy = up ? (Math.sin(a) > 0 ? y + h - r : y + r) : y + r;
    pts.push(cx + Math.cos(a) * r, cy + Math.sin(a) * r); }
  g.path(pts, { close: true, fill: true });
};
draw("canvas.face", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time;
  if (time > nextBlink) { blink = 1; nextBlink = time + 2 + Math.random() * 4; }
  blink = Math.max(0, blink - step * 6);
  if (time > nextLook) { wantX = (Math.random() - 0.5) * 14; wantY = (Math.random() - 0.5) * 6; nextLook = time + 0.8 + Math.random() * 2; }
  lookX += ((live ? wantX : 0) - lookX) * 0.15;
  lookY += ((live ? wantY : 0) - lookY) * 0.15;
  open += ((live ? 1 : 0.16) - open) * 0.14;
  const bass = live ? player.bass : 0, shut = 1 - Math.sin(blink * Math.PI) * 0.92;
  const eh = Math.max(4, (30 + bass * 10) * open * shut), ew = 21 + bass * 3, cy = 31 + lookY;
  g.glow(true);
  for (const k of [-1, 1]) {
    const x = w / 2 + k * 30 + lookX, tall = eh * (1 + k * lookX * 0.012);
    g.color("#63D8FF", 1);
    pill(g, x - ew / 2, cy - tall / 2, ew, tall);
  }
  g.glow(false);
  if (eh > 14) for (const k of [-1, 1]) {
    const x = w / 2 + k * 30 + lookX;
    g.color("#E4F9FF", 0.95).circle(x - 3.5, cy - eh * 0.22, 3.4);
    g.color("#0A4A66", 0.35);
    pill(g, x - ew / 2 + 4, cy + eh * 0.16, ew - 8, eh * 0.18);
  }
  const levels = player.levels, gap = 6.2;
  for (let i = 0; i < 12; i++) {
    const band = Math.floor(Math.abs(i - 5.5) * 2.4), want = live ? levels[band] || 0 : 0;
    bars[i] += (want - bars[i]) * 0.45;
    const tall = 3 + bars[i] * 22;
    g.color(i % 2 ? "#63D8FF" : "#A6EAFF", 1);
    pill(g, w / 2 + (i - 5.5) * gap - 1.9, 73 - tall / 2, 3.8, tall);
  }
});
