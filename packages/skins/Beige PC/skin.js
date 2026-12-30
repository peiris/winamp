let soft = new Array(20).fill(0);
draw("canvas.blocks", (g, w, h) => {
  const live = player.status === "playing", cw = w / 20, rows = 6, rh = h / rows;
  for (let i = 0; i < 20; i++) {
    soft[i] += ((live ? player.levels[i] || 0 : 0) - soft[i]) * 0.5;
    const lit = Math.max(1, Math.round(soft[i] * rows));
    for (let r = 0; r < rows; r++) g.color(r >= 5 ? "#FF6A5A" : r >= 3 ? "#FFEF5A" : "#5FF2F5", r < lit ? 1 : 0.13).rect(i * cw, h - (r + 1) * rh, cw - 1.6, rh - 0.8);
  }
});
const SEG = ["abcdef", "bc", "abdeg", "abcdg", "bcfg", "acdfg", "acdefg", "abc", "abcdefg", "abcdfg"];
draw("canvas.speed", (g, w, h, time) => {
  const live = player.status === "playing", value = Math.min(99, Math.round(player.volume)), text = String(value).padStart(2, "0");
  g.push().move(3.4, 0);
  for (let d = 0; d < 2; d++) {
    const x = 4 + d * 26, top = 2, dw = 18, dh = h - 4, t = 3.2, mid = top + dh / 2, on = SEG[+text[d]];
    const across = (name, y) => { g.glow(on.includes(name)); g.color("#FF3B24", on.includes(name) ? 1 : 0.14).path([x + 1.2, y, x + 1.2 + t / 2, y - t / 2, x + dw - 1.2 - t / 2, y - t / 2, x + dw - 1.2, y, x + dw - 1.2 - t / 2, y + t / 2, x + 1.2 + t / 2, y + t / 2], { close: true, fill: true }); };
    const down = (name, px, a, b) => { g.glow(on.includes(name)); g.color("#FF3B24", on.includes(name) ? 1 : 0.14).path([px, a + 1, px + t / 2, a + 1 + t / 2, px + t / 2, b - 1 - t / 2, px, b - 1, px - t / 2, b - 1 - t / 2, px - t / 2, a + 1 + t / 2], { close: true, fill: true }); };
    across("a", top + t / 2); across("g", mid); across("d", top + dh - t / 2);
    down("f", x + t / 2, top + t / 2, mid); down("b", x + dw - t / 2, top + t / 2, mid);
    down("e", x + t / 2, mid, top + dh - t / 2); down("c", x + dw - t / 2, mid, top + dh - t / 2);
  }
  g.glow(false).pop();
  part("picture.sound").opacity(live ? Math.min(1, player.level * 1.5) : 0);
  part("picture.disk").opacity(live && Math.sin(time * 9) + Math.sin(time * 23) > 0.3 ? 1 : 0);
});
