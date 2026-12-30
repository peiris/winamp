const PATH = [[74,14],[74.3,21.2],[73.3,27.7],[71.4,33.7],[68.9,39.1],[66.2,44],[63.6,48.5],[61.5,52.5],[60.1,56.2],[59.8,59.6],[61,62.6],[63.9,65.4],[69,68],[76.7,69.3],[84.1,73.3],[90.8,79.7],[96.6,88.2],[101.3,98.6],[104.6,110.3],[106.6,122.9],[107.1,136],[106.1,149],[103.7,161.3],[100,172.6],[95.2,182.4],[89.4,190.3],[82.8,195.9],[75.8,199.2],[68.6,200],[61.5,198.2],[54.7,194],[48.5,187.5],[43.2,179],[38.9,168.7],[35.8,157.2],[34,144.8],[33.5,132],[34.4,119.3],[36.5,107.2],[39.8,96.1],[44.2,86.5],[49.5,78.6],[55.4,72.8],[61.7,69.2],[68.2,68],[74.6,69.2],[80.7,72.7],[86.2,78.3],[91,85.9],[94.8,95],[97.5,105.3],[99.1,116.5],[99.5,128],[98.7,139.4],[96.7,150.3],[93.6,160.2],[89.6,168.7],[84.8,175.6],[79.4,180.5],[73.7,183.4],[67.8,184],[62,182.4],[56.5,178.6],[51.5,172.9],[47.2,165.3],[43.8,156.3],[41.3,146.1],[39.9,135.2],[39.5,124],[40.2,112.9],[42,102.3],[44.7,92.6],[48.2,84.1],[52.5,77.2],[57.2,72.1],[62.2,69],[67.4,68],[72.5,69],[77.3,72.1],[81.6,77],[85.4,83.5],[88.3,91.4],[90.5,100.4],[91.7,110.1],[91.9,120],[91.2,129.8],[89.6,139.2],[87.1,147.7],[84,155.1],[80.2,160.9],[76,165.2],[71.6,167.5],[67,168],[63,168.5],[56.4,169.8],[51.3,172.9],[47.5,177.4],[44.6,182.8],[42.3,189],[40.3,195.4],[38.2,201.9],[35.7,208],[32.6,213.4],[28.5,217.8],[23.1,220.8],[16,222]];
const oval = (x, y, a, b) => Array.from({ length: 56 }, (_, i) => { const t = Math.floor(i / 2) / 28 * Math.PI * 2; return i % 2 ? y + Math.sin(t) * b : x + Math.cos(t) * a; });
let run = 0.3, last = 0, soft = 0, bars = new Array(20).fill(0);
draw("canvas.pulse", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing", n = PATH.length;
  last = time;
  soft += ((live ? player.level : 0) - soft) * 0.25;
  if (live) run += step * (0.13 + soft * 0.12);
  if (!live) return;
  for (let k = 0; k < 5; k++) {
    const head = n - 1 - ((run + k / 5) % 1) * (n + 8);
    for (let j = 0; j < 9; j++) {
      const i = Math.round(head + j);
      if (i < 3 || i >= n - 1) continue;
      const p = PATH[i], fade = 1 - j / 9;
      g.color("#B6FF3B", fade * 0.32).circle(p[0], p[1], 4.4).color(j < 2 ? "#F6FFD8" : "#B6FF3B", fade).circle(p[0], p[1], 1.9 * fade + 0.4);
    }
  }
});
draw("canvas.edge", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels;
  bars = bars.map((v, i) => v + ((live ? levels[i] : 0) - v) * 0.3);
  for (let i = 0; i < 40; i++) {
    const v = live ? Math.min(1, 0.42 + bars[Math.floor(i / 2)] * 1.1) : 0.16, y = h - 6 - (i + 1) * 6.6;
    for (const x of [4.2, w - 7.3]) {
      if (v > 0.5) g.color("#B6FF3B", (v - 0.4) * 0.5).rect(x - 1.6, y - 1, 6.2, 7.4);
      g.color("#B6FF3B", v).rect(x, y, 3, 5.2);
    }
  }
});
draw("canvas.charge", (g, w, h, time) => {
  const part = player.duration ? Math.min(1, player.position / player.duration) : 0, live = player.status === "playing", full = h * part, top = h - full;
  if (part > 0.002) {
    g.alpha(1).gradient(["#1F7A12", "#7BE33A", "#DDFB94", "#8BEA32", "#33A31A", "#0F4A0C"], 0, 0, w, 0).rect(0, top, w, full);
    const wave = live ? Math.sin(time * 3) * 0.6 : 0;
    g.color("#EDFFBE", 1).path(oval(w / 2, top + wave, w / 2, 4.2), { fill: true }).color("#A6EE4E", 1).path(oval(w / 2, top + wave + 0.5, w / 2 - 3, 2.7), { fill: true });
  }
  if (live && full > 14) for (let i = 0; i < 4; i++) {
    const t = (run * 2.4 + i / 4) % 1, y = h - t * full;
    if (y - 8 > h - full) g.color("#FFFFFF", Math.sin(t * Math.PI) * 0.6).width(3).path([w / 2 - 14, y, w / 2, y - 8, w / 2 + 14, y]);
  }
  const label = Math.round(part * 100) + "%", at = part > 0.82 ? h - full + 26 : h - full - 21;
  g.color(part > 0.82 ? "#0B2A06" : "#FFFFFF", 1).text(label, w / 2, at, 15, "center");
});
