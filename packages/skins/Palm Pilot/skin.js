const INK = "#1c2614";
// The sound written as one pen stroke across the writing area.
let trail = [];
draw("canvas.pen", (g, width, height) => {
  const mid = height / 2 + 1;
  if (player.status === "playing") {
    const wave = player.wave, every = Math.max(1, Math.floor(wave.length / 60));
    trail = [];
    for (let i = 0; i < wave.length; i += every) trail.push(3 + i / (wave.length - 1) * (width - 6), mid - Math.max(-1, Math.min(1, wave[i] * 1.4)) * (mid - 5));
  } else if (player.status === "stopped") trail = [];
  g.color(INK, 0.9).width(1.8);
  if (trail.length > 3) { g.path(trail); g.circle(trail[0], trail[1], 1.8); }
});
player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.quieter", () => player.setVolume(Math.max(0, player.volume - 5)));
