let soft = new Array(10).fill(0);
draw("canvas.steps", (g, w, h) => {
  const live = player.status === "playing", now = Math.floor(player.position * 8) % 16, done = player.duration > 0 ? player.position / player.duration * 16 : 0;
  for (let i = 0; i < 16; i++) {
    const x = 9 + i * 32.25;
    if (i < done) { g.color("#FF5A2A", 0.35).circle(x + 14.75, 6.5, 4.6); g.color("#FFB08A", 1).circle(x + 14.75, 6.5, 2.2); }
    const hit = i === now, trail = (now - i + 16) % 16;
    if (live && trail < 3) { g.alpha(hit ? 1 : trail === 1 ? 0.35 : 0.14).image("picture.lit" + (i >> 2), x - 7.75, 7.5, 45, 60).alpha(1); }
    else if (!live && hit) g.alpha(0.5).image("picture.lit" + (i >> 2), x - 7.75, 7.5, 45, 60).alpha(1);
    if (hit) g.color("#1A1B1D", 1).text(String(i + 1), x + 14.75, 41.5, 10, "center");
  }
});
draw("canvas.meter", (g, w, h) => {
  const live = player.status === "playing", cols = 10, rows = 7, cw = w / cols, rh = h / rows;
  soft = soft.map((v, i) => v + ((live ? Math.max(player.levels[i * 2] || 0, player.levels[i * 2 + 1] || 0) : 0) - v) * 0.45);
  for (let c = 0; c < cols; c++) { const n = Math.max(1, Math.round(soft[c] * rows)); for (let r = 0; r < rows; r++) g.color(r > 5 ? "#FF4A36" : r > 3 ? "#FF7A1C" : "#FFC14A", r < n ? 1 : 0.16).rect(c * cw + 0.6, h - (r + 1) * rh + 0.7, cw - 1.2, rh - 1.4); }
});
const shown = new Array(11).fill(null);
const follow = () => player.gains.forEach((v, i) => { if (i && v !== shown[i]) { shown[i] = v; part("picture.dial" + i).turn(v / 12 * 135); } });
player.on("start", follow);
player.on("tick", follow);
for (let i = 1; i < 11; i++) {
  player.on("click", "button.less" + i, () => { player.setGain(i, Math.max(-12, player.gains[i] - 2)); });
  player.on("click", "button.more" + i, () => { player.setGain(i, Math.min(12, player.gains[i] + 2)); });
}
for (let i = 0; i < 16; i++) player.on("click", "button.step" + i, () => { if (player.duration > 0) player.seek(player.duration * i / 16); });
