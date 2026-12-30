const names = ["green", "red", "yellow", "blue"], glow = [0, 0, 0, 0], shown = [-1, -1, -1, -1];
let calm = 0.3, wait = 0, turn = 0, spare = 0;
const flash = i => { glow[i] = 1; };
player.on("click", "transport.play", () => flash(0));
player.on("click", "transport.pause", () => flash(0));
player.on("click", "transport.stop", () => flash(1));
player.on("click", "transport.previous", () => flash(2));
player.on("click", "transport.next", () => flash(3));
player.on("track", () => names.forEach((_, i) => after(i * 0.14, () => flash(i))));
every(0.04, () => {
  const live = player.status === "playing", hit = live ? Math.max(player.bass, player.level) : 0;
  wait -= 0.04;
  if (live && wait <= 0 && (hit > calm * 1.18 + 0.03 || wait < -0.75)) {
    let next = Math.floor(Math.random() * 4);
    if (next === turn) next = (next + 1) % 4;
    turn = next;
    flash(turn);
    wait = 0.24;
  }
  calm += (hit - calm) * 0.08;
  const bands = live ? [player.bass, player.treble, player.mid, player.level] : [0, 0, 0, 0];
  names.forEach((name, i) => {
    glow[i] = Math.max(0, glow[i] - 0.075);
    const value = Math.round(Math.min(1, Math.max(glow[i], bands[i] * 0.45)) * 40) / 40;
    if (value !== shown[i]) { shown[i] = value; part("picture.lit-" + name).opacity(value); }
  });
});
