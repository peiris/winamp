const CABLES = [{"a":[78,83],"b":[60,205],"c":"#e8412f","d":"#742118","h":"#f5aaa1","sag":12,"k":0},{"a":[52,111],"b":[52,265],"c":"#f2b632","d":"#795b19","h":"#f9dea3","sag":8,"k":1.3},{"a":[78,139],"b":[146,205],"c":"#2fa8e0","d":"#185470","h":"#a1d8f1","sag":26,"k":2.6},{"a":[120,205],"b":[302,205],"c":"#f2b632","d":"#795b19","h":"#f9dea3","sag":25,"k":3.9000000000000004},{"a":[198,205],"b":[380,205],"c":"#ec5fa0","d":"#763050","h":"#f6b7d4","sag":26,"k":5.2},{"a":[276,205],"b":[510,205],"c":"#e8412f","d":"#742118","h":"#f5aaa1","sag":24,"k":6.5},{"a":[458,205],"b":[528,265],"c":"#35c08a","d":"#1b6045","h":"#a4e3ca","sag":9,"k":7.800000000000001},{"a":[78,289],"b":[502,289],"c":"#35c08a","d":"#1b6045","h":"#a4e3ca","sag":34,"k":9.1},{"a":[52,289],"b":[528,289],"c":"#ff7f2e","d":"#804017","h":"#ffc5a1","sag":43,"k":10.4},{"a":[86,205],"b":[78,265],"c":"#ec5fa0","d":"#763050","h":"#f6b7d4","sag":4,"k":11.700000000000001}];
let bass = 0, clock = 0, before = 0, calm = 0;
const AREAS = {"strip":[[114,203,402,38],[3,4,5]],"left":[[46,286,82,58],[7,8]],"mid":[[128,304,324,40],[7,8]],"right":[[452,286,84,58],[7,8]]};
for (const [name, [[ax, ay, aw], which]] of Object.entries(AREAS)) draw("canvas." + name, (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - before)), live = player.status === "playing";
  if (step) { before = time; clock += step; bass += ((live ? player.bass : 0) - bass) * 0.25; calm += ((live ? 1 : 0) - calm) * 0.06; }
  g.push().move(-ax, -ay);
  for (const c of which.map(i => CABLES[i])) {
    const sway = Math.sin(clock * 1.9 + c.k) * 2.4 * calm, sag = c.sag * (1 + bass * 0.09) + Math.sin(clock * 2.7 + c.k * 2) * calm, points = [], shade = [], shine = [];
    for (let i = 0; i <= 40; i++) {
      const t = i / 40, u = 4 * t * (1 - t), x = c.a[0] + (c.b[0] - c.a[0]) * (t - 0.09 * Math.sin(t * Math.PI * 2)) + sway * u, y = c.a[1] + (c.b[1] - c.a[1]) * t + sag * Math.pow(u, 0.72);
      if (x < ax - 20 || x > ax + aw + 20) continue;
      points.push(x, y); shade.push(x + 2.5, y + 4.5); shine.push(x - 0.3, y - 1.1);
    }
    g.color("#000000", 0.16).width(7).path(shade).width(4.5).path(shade);
    g.color(c.d).width(5.2).path(points).color(c.c).width(3.8).path(points).color(c.h, 0.85).width(1).path(shine);
  }
  g.pop();
});
draw("canvas.scope", (g, w, h) => {
  const live = player.status === "playing", mid = h / 2, wave = player.wave || [], n = 90, line = [];
  g.width(0.5);
  for (let i = 0; i <= 10; i++) g.color("#3f8f63", i === 5 ? 0.55 : 0.26).line(i * w / 10, 0, i * w / 10, h);
  for (let i = 0; i <= 4; i++) g.color("#3f8f63", i === 2 ? 0.55 : 0.26).line(0, i * h / 4, w, i * h / 4);
  player.levels.forEach((v, i) => g.color("#2f9a63", 0.35).rect(i * w / 20 + 1, h - v * h * 0.9, w / 20 - 2, v * h * 0.9));
  for (let i = 0; i <= n; i++) {
    const v = wave.length ? wave[Math.floor(i / n * (wave.length - 1))] : Math.sin(i * 0.35) * (player.level || 0);
    line.push(i * w / n, mid - Math.max(-1, Math.min(1, v * 1.3)) * mid * 0.86 * (live ? 1 : 0.15));
  }
  g.color("#4dffa0", 0.16).width(5).path(line).color("#4dffa0", 0.4).width(2.6).path(line).color("#d6ffe8").width(1.1).path(line);
});
draw("canvas.lights", (g, w, h) => {
  const live = player.status === "playing", cols = 10, rows = 9, dx = w / cols, dy = h / rows;
  for (let c = 0; c < cols; c++) {
    const v = live ? Math.max(player.levels[c * 2], player.levels[c * 2 + 1]) : 0, high = Math.round(v * rows);
    for (let r = 0; r < rows; r++) {
      const x = (c + 0.5) * dx, y = h - (r + 0.5) * dy, tint = r > 6 ? "#ff5038" : r > 4 ? "#ffb14a" : "#5cf29a", lit = r < high;
      if (lit) g.color(tint, 0.25).circle(x, y, 4.2);
      g.color(tint, lit ? 1 : 0.17).circle(x, y, 2.5);
      if (lit) g.color("#ffffff", 0.7).circle(x - 0.6, y - 0.7, 0.8);
    }
  }
});
