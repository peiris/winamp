const ROWS = ["#c84848","#c66c3a","#b47a30","#a2a22a","#48a048","#4248c8"];
let ball = { x: 60, y: 50, dx: 62, dy: -48 }, last = 0;
draw("canvas.breakout", (g, w, h, time) => {
  const cols = 20, cw = w / cols, step = Math.min(0.1, Math.max(0, time - last)), playing = player.status === "playing";
  last = time;
  const levels = player.levels;
  for (let c = 0; c < cols; c++) {
    const high = Math.round(Math.min(1, levels[c] || 0) * 8);
    for (let r = 0; r < 8; r++) {
      const lit = r < high, color = ROWS[Math.min(5, Math.floor((7 - r) * 6 / 8))];
      g.color(color, lit ? 1 : 0.16).rect(c * cw + 0.5, h - 6 - r * 6.6, cw - 1, 5.6);
    }
  }
  if (playing) {
    ball.x += ball.dx * step; ball.y += ball.dy * step;
    if (ball.x < 0) { ball.x = 0; ball.dx = Math.abs(ball.dx); }
    if (ball.x > w - 4) { ball.x = w - 4; ball.dx = -Math.abs(ball.dx); }
    if (ball.y < 0) { ball.y = 0; ball.dy = Math.abs(ball.dy); }
    if (ball.y > h - 4) { ball.y = h - 4; ball.dy = -Math.abs(ball.dy) * (0.9 + 0.2 * Math.random()); }
    if (Math.abs(ball.dy) < 30 || Math.abs(ball.dy) > 90) ball.dy = Math.sign(ball.dy) * 48;
  }
  g.color("#F4E6CB", 1).rect(ball.x, ball.y, 4, 4);
});
