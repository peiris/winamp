const held = new Array(12).fill(0);
draw("canvas.segments", (g, w, h) => {
  const live = player.status === "playing", levels = player.levels, cw = w / 12, ch = h / 7;
  for (let i = 0; i < 12; i++) {
    held[i] += ((live ? Math.pow(levels[Math.round(i * 19 / 11)] || 0, 0.75) : 0) - held[i]) * 0.45;
    const lit = Math.max(1, Math.round(held[i] * 7));
    for (let k = 0; k < 7; k++) g.color("#151b17", k < lit ? 1 : 0.08).rect(i * cw + 0.4, h - (k + 1) * ch + 0.5, cw - 1.1, ch - 0.9);
  }
});
let lightOn = false;
part("picture.backlight").hide();
player.on("click", "button.light", () => { lightOn = !lightOn; if (lightOn) part("picture.backlight").show(); else part("picture.backlight").hide(); });
player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.softer", () => player.setVolume(Math.max(0, player.volume - 5)));
