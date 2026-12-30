let last = 0, beat = 0, wake = 0, kick = 0, hits = [0, 0, 0, 0];
const lane = n => { const v = Math.sin(n * 12.9898) * 43758.5453; return Math.floor((v - Math.floor(v)) * 4); };
const hue = ["#FF2F9A", "#3FE6FF", "#C6FF3A", "#FFC531"], panels = ["picture.lit01", "picture.lit12", "picture.lit10", "picture.lit21"];
draw("canvas.stage", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
  last = time; wake += ((live ? 1 : 0) - wake) * 0.12; kick += ((live ? player.bass : 0) - kick) * 0.35;
  const before = Math.floor(beat); beat += step * 2.6 * wake;
  g.gradient(["#2A0F78", "#6A1BB0", "#12063A"], 0, 0, 0, h).rect(0, 0, w, h);
  const cx = w / 2, cy = h * 0.62, spin = beat * 0.16;
  for (let i = 0; i < 12; i++) {
    const a = spin + i * Math.PI / 6;
    g.color(i % 2 ? "#FF2F9A" : "#3FA0FF", 0.13 + kick * 0.16).path([cx, cy, cx + Math.cos(a) * 190, cy + Math.sin(a) * 190, cx + Math.cos(a + 0.26) * 190, cy + Math.sin(a + 0.26) * 190], { close: true, fill: true });
  }
  g.color("#0B0428", 0.6).rect(cx - 72, 0, 144, h);
  for (let i = 0; i < 10; i++) {
    const v = live ? player.levels[i * 2] || 0 : 0.03, n = Math.max(1, Math.round(v * 12));
    for (let j = 0; j < n; j++) {
      g.color(j > 8 ? "#FF2F9A" : j > 5 ? "#FFC531" : "#3FE6FF", 0.9);
      if (i < 5) g.rect(3 + i * 9, h - 7 - j * 6.6, 7.4, 4.6); else g.rect(w - 47 + (i - 5) * 9, h - 7 - j * 6.6, 7.4, 4.6);
    }
  }
  for (let i = 0; i < 4; i++) {
    hits[i] = Math.max(0, hits[i] - step * 3.4);
    const x = cx - 51 + i * 34, z = 30 + hits[i] * 8;
    if (hits[i] > 0.02) g.color(hue[i], hits[i] * 0.55).circle(x, 19, 13 + (1 - hits[i]) * 12);
    g.image("picture.goal" + i, x - z / 2, 19 - z / 2, z, z);
  }
  if (Math.floor(beat) !== before) hits[lane(Math.floor(beat))] = 1;
  for (let n = Math.floor(beat) + 1; n < beat + 4.4; n++) {
    const y = 19 + (n - beat) * 26, i = lane(n);
    if (y < h + 14) g.image("picture.note" + i, cx - 51 + i * 34 - 14, y - 14, 28, 28);
  }
  for (let i = 0; i < 4; i++) part(panels[i]).opacity(Math.min(0.85, hits[i] * 0.85) * wake);
  part("picture.ring0").opacity(0.3 + wake * 0.15 + kick * 0.6);
  part("picture.ring1").opacity(0.3 + wake * 0.15 + kick * 0.6);
  part("picture.marqueeGlow").opacity(kick * 0.3);
});
