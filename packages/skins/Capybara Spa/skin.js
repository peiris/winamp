let flow = 0, then = 0, warm = 0, calm = 1, placed = "";
const FRUIT = [[112,274,1,0],[172,296,1.12,1.7],[134,305,0.82,3.1],[380,300,0.95,4.2],[426,278,0.8,5.3],[328,312,0.72,2.4]];
const oval = (cx, cy, rx, ry, from = 0, to = 1) => { const out = []; for (let i = 0; i <= 40; i++) { const a = (from + (to - from) * i / 40) * Math.PI * 2; out.push(cx + Math.cos(a) * rx, cy + Math.sin(a) * ry); } return out; };
const pass = time => {
  const step = Math.min(0.1, Math.max(0, time - then)), live = player.status === "playing";
  if (!step) return;
  then = time; calm += ((live ? 1 : 0.3) - calm) * 0.05; flow += step * calm;
  warm += ((live ? player.bass : 0) - warm) * 0.25;
  const lift = Math.round(Math.sin(flow * 1.3) * 1.3 * 4) / 4, lean = Math.round(Math.sin(flow * 0.65) * 5) / 10;
  if (placed !== lift + "," + lean) { placed = lift + "," + lean; part("picture.capy").set({ x: 190, y: 75 + lift, turn: lean }); }
};
FRUIT.forEach(([, , k, p], i) => draw("canvas.yuzu" + i, (g, w, h, time) => {
  pass(time);
  const t = (flow * 0.3 + p) % 1, x = 25 * k, y = 31 * k, lift = Math.sin(flow * 1.7 + p) * (1.6 + warm * 1.6);
  g.color("#ffffff", (1 - t) * 0.4).width(0.9).path(oval(x, y + 5 * k, (13 + t * 10) * k, (4 + t * 5) * k, 0, 0.5));
  g.push().move(x + Math.sin(flow * 0.5 + p) * 1.6, y + lift).turn(Math.sin(flow * 0.9 + p) * 8).image("picture.yuzu", -22 * k, -28 * k, 44 * k, 44 * k).pop();
}));
draw("canvas.spout", (g, w, h, time) => {
  pass(time);
  g.push().move(-8, -8);
  const edge = k => { const out = []; for (let i = 0; i <= 12; i++) { const t = i / 12; out.push(20 + t * 13 * k, 13 + t * t * 38); } return out; };
  g.color("#bfeee8", 0.75).width(7).path(edge(1)).color("#ffffff", 0.55).width(3).path(edge(0.9));
  for (let i = 0; i < 7; i++) { const t = (flow * 1.5 + i / 7) % 1; g.color("#ffffff", 0.9).width(1.2).line(20 + t * 12 + (i % 3) - 1, 13 + t * t * 38, 20.8 + t * 12.6 + (i % 3) - 1, 17 + t * t * 38); }
  for (let i = 0; i < 3; i++) { const t = (flow * 0.8 + i / 3) % 1; g.color("#ffffff", (1 - t) * 0.75).width(1.1).path(oval(33, 53, 6 + t * 18, 2 + t * 6)); }
  for (let i = 0; i < 6; i++) { const t = (flow * 1.9 + i / 6) % 1, a = i * 1.1; g.color("#ffffff", 1 - t).circle(33 + Math.cos(a) * t * 12, 51 - Math.sin(t * Math.PI) * 7, 1.1); }
  g.pop();
});
