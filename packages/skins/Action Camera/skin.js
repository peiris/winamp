const RUN = [[22, 5, 0, 7.5], [47, 4, 3.1, 9], [34, 3.2, 5.7, 11]];
let wet = 0, last = 0;
draw("canvas.drops", (g, w, h, time) => {
  g.push().zoom(w / 68);
  const step = Math.min(0.1, Math.max(0, time - last));
  last = time;
  if (player.status === "playing") wet += step * (0.75 + player.bass * 0.8);
  for (const [x, r, from, span] of RUN) {
    const t = ((wet + from) % span) / span, cx = x - 34, reach = Math.sqrt(Math.max(1, 30 * 30 - cx * cx)), fall = t < 0.45 ? 0.04 * t : 0.018 + Math.pow((t - 0.45) / 0.55, 2.2) * 0.98;
    const size = r * Math.min(1, 0.35 + t * 1.6), y = 34 - reach * 0.62 + fall * reach * 1.5, seen = Math.min(1, t * 8, (1 - t) * 9), wob = Math.sin(y * 0.4) * 1.1;
    if (t > 0.5) g.color("#d8efff", 0.2 * seen).width(size * 0.7).line(x + wob, Math.max(6, y - 16 * fall - 3), x + wob, y - 2);
    g.alpha(seen).image("picture.bead", x + wob - size * 1.4, y - size * 1.4, size * 2.9, size * 3.3).alpha(1);
  }
  g.pop();
});
