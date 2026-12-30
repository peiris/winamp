let soft = new Array(20).fill(0), seen = 0, crawl = 0, wave = 0;
const D = "#13240D", N = 42, ROW = 6, COL = 26, cells = [];
for (let c = 0; c < COL; c++) { if (c % 2) continue; const down = c % 4 === 0;
  for (let r = 0; r < ROW - 1; r++) cells.push([c, down ? r : ROW - 1 - r]);
  cells.push([c, down ? ROW - 1 : 0]); cells.push([c + 1, down ? ROW - 1 : 0]); }
draw("canvas.snake", (g, w, h, time) => {
  const dt = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", u = 4;
  seen = time;
  if (live) crawl += dt * 6;
  const at = player.duration > 0 ? Math.min(1, player.position / player.duration) : 0, total = cells.length, head = Math.min(total - 2, Math.max(4, Math.round(at * (total - 2)))), ox = 1, oy = 0;
  g.color(D, 0.16);
  for (let i = head + 1; i < total; i++) g.rect(ox + cells[i][0] * u + 1.4, oy + cells[i][1] * u + 1.4, 1.2, 1.2);
  for (let i = 0; i <= head; i++) {
    const [x, y] = cells[i], next = cells[Math.min(head, i + 1)], px = ox + x * u, py = oy + y * u, gap = (i - Math.floor(crawl)) % 4 === 0;
    g.color(D, 1).rect(px + 0.7, py + 0.7, 2.6, 2.6);
    if (i < head) g.rect(Math.min(px, ox + next[0] * u) + 0.7, Math.min(py, oy + next[1] * u) + 0.7, Math.abs(next[0] - x) * u + 2.6, Math.abs(next[1] - y) * u + 2.6);
    if (gap && i < head && i > 0) g.color("#B4D256", 1).rect(px + 1.4, py + 1.4, 1.2, 1.2);
  }
  const [hx, hy] = cells[head], bx = ox + hx * u, by = oy + hy * u;
  g.color(D, 1).rect(bx - 0.9, by - 0.4, 5.8, 4.8);
  g.color("#C3E060", 1).rect(bx + 0.4, by + 0.9, 1.2, 1.2).rect(bx + 2.6, by + 0.9, 1.2, 1.2);
  const fx = ox + 25 * u - 3, fy = oy + 2 * u + 1, blink = !live || Math.floor(time * 3) % 2;
  if (blink && head < total - 6) g.color(D, 1).rect(fx + 1.6, fy, 1.6, 5).rect(fx, fy + 1.6, 5, 1.6);
});
draw("canvas.bars", (g, w, h) => {
  const live = player.status === "playing";
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0) - v) * 0.4);
  for (let i = 0; i < 20; i++) { const n = Math.max(1, Math.round(soft[i] * 6)); for (let r = 0; r < n; r++) g.color(D, 1).rect(1 + i * 5.25, h - 2.6 - r * 3.3, 4.2, 2.5); }
});
draw("canvas.signal", (g, w, h) => {
  const live = player.status === "playing";
  wave += ((live ? Math.min(1, player.level * 1.5) : 0) - wave) * 0.3;
  for (let i = 0; i < 7; i++) g.color(D, wave * 7 > i || i === 0 ? 1 : 0.2).rect(0, h - 6 - i * 8.2, 4 + i * 0.8, 6);
});
