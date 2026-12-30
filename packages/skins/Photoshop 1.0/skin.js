draw("canvas.ants", (g, w, h, time) => {
  g.color("#FFFFFF").rect(1, 1, w - 2, h - 2);
  const step = Math.floor((player.status === "playing" ? time : 0) * 10) % 8;
  g.color("#000000");
  const run = (length, put) => { for (let a = -8 + step; a < length; a += 8) { const from = Math.max(0, a), to = Math.min(length, a + 4); if (to > from) put(from, to - from); } };
  run(w, (a, n) => g.rect(a, 0, n, 1).rect(w - a - n, h - 1, n, 1));
  run(h, (a, n) => g.rect(w - 1, a, 1, n).rect(0, h - a - n, 1, n));
});
player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.quieter", () => player.setVolume(Math.max(0, player.volume - 5)));
