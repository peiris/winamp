const R = 168, SIDE = 320, ARC = Math.PI * R / 2, LONG = SIDE + ARC - 26, bubbles = [];
for (let i = 0; i < 74; i++) bubbles.push({ d: Math.random() * LONG, r: 1.2 + Math.random() * 3.4, v: 24 + Math.random() * 46, side: i % 2 ? 1 : -1, o: (Math.random() - 0.5) * 15, p: Math.random() * 6 });
let last = 0, rate = 0.12, wedge = new Array(26).fill(0);
const spot = b => {
  const wob = Math.max(-9, Math.min(9, b.o + Math.sin(last * 3 * rate + b.p) * 1.6));
  if (b.d < SIDE) { b.x = 200 + b.side * (R + wob); b.y = 200 + SIDE - b.d; }
  else { const a = (b.d - SIDE) / R; b.x = 200 + b.side * Math.cos(a) * (R + wob); b.y = 200 - Math.sin(a) * (R + wob); }
};
const rise = time => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time;
  rate += ((live ? 1 + player.bass * 0.9 : 0.12) - rate) * 0.08;
  for (const b of bubbles) {
    b.d += b.v * step * rate;
    if (b.d > LONG) { b.d = 0; b.o = (Math.random() - 0.5) * 15; }
    spot(b);
  }
};
bubbles.forEach(spot);
[[19,200,26,320],[19,155,33,45],[24,115,46,40],[39,82,60,33],[62,57,78,25],[89,36,75,21],[123,19,41,17],[355,200,26,320],[348,155,33,45],[330,115,46,40],[301,82,60,33],[260,57,78,25],[236,36,75,21],[236,19,41,17]].forEach(([x, y, tw, th], i) => draw("canvas.tube" + i, (g, w, h, time) => {
  if (!i) rise(time);
  for (const b of bubbles) {
    const bx = b.x - x, by = b.y - y;
    if (bx < -5 || by < -5 || bx > tw + 5 || by > th + 5) continue;
    g.color("#FFF6D0", 0.34).circle(bx, by, b.r);
    g.width(0.8).color("#FFFFFF", 0.85).ring(bx, by, b.r);
    g.color("#FFFFFF", 0.95).circle(bx - b.r * 0.35, by - b.r * 0.4, b.r * 0.3);
  }
}));
draw("canvas.rays", (g, w, h) => {
  const live = player.status === "playing", n = wedge.length, cx = 140, cy = 46, half = Math.PI / n;
  for (let i = 0; i < n; i++) {
    const a = i / n * Math.PI * 2, k = Math.floor(Math.abs(Math.sin(a)) * 19), want = live ? player.levels[k] || 0 : 0.1;
    wedge[i] += (want - wedge[i]) * 0.4;
    const far = 44 + wedge[i] * 150;
    const tri = (r, c, o) => g.color(c, o).path([cx, cy, cx + Math.cos(a - half) * r, cy + Math.sin(a - half) * r, cx + Math.cos(a + half) * r, cy + Math.sin(a + half) * r], { close: true, fill: true });
    tri(180, "#7A1E10", 0.6); tri(far + 14, "#FF4A2A", 0.55); tri(far, "#FFB52E", 0.95); tri(far * 0.62, "#FFF0B0", 0.8);
  }
});
let picks = [0, 0, 0, 0];
const deal = () => {
  const names = player.tracks, n = names.length;
  picks.forEach((_, i) => {
    const at = n ? (Math.max(-1, player.index) + 1 + i) % n : 0, full = n > i ? names[at] : "", cut = full.indexOf(" - ");
    picks[i] = at;
    part("text.pick" + (i + 1)).text(cut > 0 ? full.slice(cut + 3) : full);
  });
};
player.on("start", deal);
player.on("track", deal);
every(3, deal);
picks.forEach((_, i) => player.on("click", "button.pick" + (i + 1), () => { if (player.count > i) player.playTrack(picks[i]); }));
