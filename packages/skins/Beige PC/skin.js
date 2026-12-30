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
