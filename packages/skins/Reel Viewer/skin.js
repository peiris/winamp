let angle = 0, goal = 0, seen = null, soft = new Array(12).fill(0), drift = 0, last = 0;
player.on("track", () => {
  const back = seen !== null && player.index === seen - 1;
  seen = player.index;
  goal += (back ? -1 : 1) * 360 / 7;
});
const scene = (g, w, h, k) => {
  const live = player.status === "playing", bass = live ? player.bass : 0.1, hz = h * 0.62;
  g.gradient(["#2A4FA8", "#F0762A", "#FFD774"], 0, 0, 0, hz).rect(0, 0, w, hz);
  g.color("#FFF3C0", 0.25).circle(w / 2 + k * 2, hz - 12, 13 + bass * 9);
  g.color("#FFF3C0", 1).circle(w / 2 + k * 2, hz - 12, 8.5 + bass * 2);
  for (let i = 0; i < 3; i++) { const x = (drift * (3 + i) + i * 31) % (w + 30) - 15; g.color("#FFFFFF", 0.55).width(2.6).line(x + k * i, 13 + i * 6, x + k * i + 15 - i * 2, 13 + i * 6); }
  const ridge = (base, tall, color, slip, from) => {
    const pts = [-4, h];
    for (let i = 0; i <= 11; i++) pts.push(i / 11 * (w + 8) - 4 + k * slip, base - (soft[(i * 5 + from) % 12] * tall + (i % 2 ? 4 : 0)));
    pts.push(w + 4, h);
    g.color(color, 1).path(pts, { close: true, fill: true });
  };
  ridge(hz + 1, 26, "#8A3A66", 1, 0);
  ridge(hz + 5, 17, "#4B1F4E", 2.5, 3);
  g.gradient(["#1C6F86", "#0A2A4A"], 0, hz + 5, 0, h).rect(0, hz + 5, w, h);
  for (let i = 0; i < 5; i++) { const x = w / 2 + k * 2 - 11 + i * 1.6 + Math.sin(drift * 2 + i) * 2.4, y = hz + 8 + i * 4; g.color("#FFE08A", 0.85 - i * 0.14).width(1.7).line(x, y, x + 22 - i * 3.2, y); }
};
draw("canvas.eye0", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time;
  drift += step * (live ? 1 : 0.1);
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0.12) - v) * 0.22);
  if (seen === null) seen = player.index;
  if (Math.abs(goal - angle) > 0.05) { angle += (goal - angle) * Math.min(1, step * 7); part("picture.reel").turn(angle); }
  scene(g, w, h, -1);
});
draw("canvas.eye1", (g, w, h) => scene(g, w, h, 1));
