const HERO = [
["...####.....", "..######.#..", ".##.##.###..", ".########...", ".##....##...", "..######....", ".########...", "#.######.#..", "..######....", "..##..##....", "..##...##...", ".##.....#..."],
["...####.....", "..######.#..", ".##.##.###..", ".########...", ".##....##...", "..######....", "..#######...", ".########...", "..######....", "...####.....", "...###......", "...####....."],
["............", "............", "....####....", "...######.#.", "..########..", "..########..", "..##....##..", "...######...", "..########..", ".##########.", ".###.##.###.", ".###....###."]];
const TREE = ["..##..", ".####.", "######", "######", ".####.", "..##..", "..##.."];
const CLOUD = ["...####.....", ".########.##", "############"];
let soft = new Array(20).fill(0), seen = 0, way = 0, leg = 0, lift = 0;
const D = "#17300F", M = "#4D6A14", P = "#7E9410";
const sprite = (g, map, x, y, u, w) => map.forEach((row, j) => { let i = 0;
  while (i < row.length) { if (row[i] !== "#") { i++; continue; } let n = i; while (row[n] === "#") n++;
    const a = Math.max(0, x + i * u), b = Math.min(w, x + n * u); if (b > a) g.rect(a, y + j * u, b - a, u); i = n; } });
draw("canvas.scene", (g, w, h, time) => {
  const dt = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", u = 2;
  seen = time;
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0) - v) * 0.45);
  if (live) { way += dt * 34; leg += dt * 9; }
  const snap = v => Math.floor(v / u) * u, base = h - 10;
  g.color(P, 0.75);
  for (let k = 0; k < 3; k++) sprite(g, CLOUD, snap((k * 78 + 20 - way * 0.15 % 234 + 234) % 234 - 30), 2 + k % 2 * 7, u, w);
  g.color(P, 0.9);
  for (let x = 0; x < w; x += 4) { const p = (x + snap(way * 0.3)) * 0.045, y = 13 + Math.sin(p) * 7 + Math.sin(p * 2.3) * 4; const t = Math.round(y / u) * u; g.rect(x, base - t - 8, Math.min(4, w - x), t + 8); }
  for (let i = 0; i < 20; i++) { const n = Math.max(1, Math.round(soft[i] * 9)), x = 2 + i * 9;
    for (let r = 0; r < n; r++) g.color(M, 1).rect(x, base - 5 - r * 5, 7, 4); }
  g.color(D, 1);
  for (let k = 0; k < 3; k++) sprite(g, TREE, snap((k * 92 + 60 - way % 276 + 276) % 276 - 40), base - 14, u, w);
  g.rect(0, base, w, 2);
  for (let x = -12 + (12 - snap(way) % 12); x < w; x += 12) { const a = Math.max(0, x), b = Math.min(w, x + 6); if (b > a) g.rect(a, base + 4, b - a, 2); const c = Math.max(0, x + 6), d = Math.min(w, x + 10); if (d > c) g.rect(c, base + 7, d - c, 2); }
  lift += ((live ? player.bass * 16 : 0) - lift) * 0.35;
  const map = live ? HERO[Math.floor(leg) % 2] : HERO[2], hx = 40, hy = base - 30 - snap(lift);
  g.color("#A3B312", 1); 
  for (const [ox, oy] of [[-1.5, 0], [1.5, 0], [0, -1.5]]) sprite(g, map, hx + ox, hy + oy, 2.5, w);
  g.color(D, 1); sprite(g, map, hx, hy, 2.5, w);
});
player.on("click", "button.volup", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.voldown", () => player.setVolume(Math.max(0, player.volume - 5)));
