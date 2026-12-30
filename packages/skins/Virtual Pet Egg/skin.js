const A = ["......##........", ".....#.###......", "......##.#......", ".......#........", "....#######.....", "...#.......#....", "..#.........#...", "..#..#...#..#...", "..#..#...#..#...", ".##.........##..", "#.#...###...#.#.", "..#....#....#...", "...#.......#....", "....#######.....", "...##.....##...."];
const B = ["........##......", "......###.#.....", "......#.##......", ".......#........", "....#######.....", "#..#.......#..#.", ".##.........##..", "..#.##...##.#...", "..#..#...#..#...", "..#.........#...", "..#...###...#...", "..#...#.#...#...", "...#..###..#....", "....#######.....", "..##.......##..."];
const Z = ["................", "................", "................", ".....##.........", "....#.##........", ".....####.......", "...##....##.....", "..#........#....", ".#..........#...", ".#.##...##..#...", ".#..........#...", ".#....##....#...", "..#........#....", "...########.....", "................"];
const Zed = ["###", "..#", ".#.", "#..", "###"], Note = ["..##", "..#.", "..#.", "###.", "###."];
let soft = new Array(20).fill(0), seen = 0, beat = 0, step = 0, hop = 0;
const sprite = (g, map, x, y, u, flip, ink, a) => {
  g.color(ink, a);
  map.forEach((row, j) => { const line = flip ? row.split("").reverse().join("") : row; let i = 0;
    while (i < line.length) { if (line[i] !== "#") { i++; continue; } let n = i; while (line[n] === "#") n++; g.rect(x + i * u, y + j * u, (n - i) * u, u); i = n; } });
};
draw("canvas.pet", (g, w, h, time) => {
  const dt = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing", u = 2.2;
  seen = time;
  soft = soft.map((v, i) => v + ((live ? player.levels[i] || 0 : 0) - v) * 0.4);
  if (live) { beat += dt * 2.4; hop = Math.abs(Math.sin(beat * Math.PI)) * 2.9 * (0.4 + player.bass); }
  else { beat += dt * 0.5; hop = 0; }
  step = Math.floor(beat) % 4;
  for (let k = 0; k < 2; k++) for (let i = 0; i < 8; i++) {
    const v = soft[k ? 8 + i : 7 - i], n = Math.max(1, Math.round(v * 9)), x = k ? w - (8 - i) * 6 : i * 6;
    for (let r = 0; r < n; r++) g.color("#1C2718", 0.9).rect(x, h - 3.5 - r * 3.9, 5, 3);
  }
  const px = w / 2 - 8 * u, py = h - 15 * u - hop;
  if (live) {
    const map = step % 2 ? B : A, flip = step > 1;
    sprite(g, map, px + 1, py + 1, u, flip, "#1C2718", 0.18);
    sprite(g, map, px, py, u, flip, "#1C2718", 1);
    const f = beat % 2 / 2;
    sprite(g, Note, step < 2 ? px + 40 : px - 8, 10 - f * 9, 1.6, false, "#1C2718", 1 - f * 0.6);
  } else {
    sprite(g, Z, px, h - 14 * u + (step % 2 ? 0 : -0.8), u, false, "#1C2718", 1);
    for (let i = 0; i < 1 + step % 3; i++) sprite(g, Zed, px + 32 + i * 7, 15 - i * 6, 1.1 + i * 0.25, false, "#1C2718", 1);
  }
});
