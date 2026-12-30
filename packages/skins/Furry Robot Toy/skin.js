let last = 0, nextBlink = 1.6, blink = 0, lookX = 0, lookY = 0, wantX = 0, wantY = 0, nextLook = 1, sleepy = 0.1, twist = 0, phase = 0, perk = 0;
const eye = side => (g, w, h, time) => {
  if (side < 0) {
    const step = Math.min(0.1, Math.max(0, time - last)), live = player.status === "playing";
    last = time;
    if (time > nextBlink) { blink = 1; nextBlink = time + 1.8 + Math.random() * 3.6; }
    blink = Math.max(0, blink - step * 4.5);
    if (time > nextLook) { wantX = (Math.random() - 0.5) * 13; wantY = (Math.random() - 0.5) * 9; nextLook = time + 0.7 + Math.random() * 2; }
    lookX += ((live ? wantX : 0) - lookX) * 0.2;
    lookY += ((live ? wantY : 5) - lookY) * 0.2;
    sleepy += ((live ? 0.06 : 0.58) - sleepy) * 0.08;
    perk += ((live ? player.treble * 0.5 + player.mid * 0.5 : 0) - perk) * 0.3;
    phase += step * (live ? 5.2 : 0);
    twist += ((live ? Math.sin(phase) * (2 + player.bass * 5) : 0) - twist) * 0.35;
    const lift = live ? perk * 9 : -7;
    part("picture.earL").turn(twist + lift);
    part("picture.earR").turn(twist - lift);
    part("picture.halo").opacity(live ? Math.min(1, 0.3 + player.bass * 0.9) : 0.12);
  }
  g.image("picture.white", 0, 0, w, h);
  g.image("picture.iris", w / 2 - 19 + lookX - side * 2.5, h / 2 - 18 + lookY, 38, 38);
  const shut = Math.max(sleepy, Math.sin(Math.min(1, blink) * Math.PI));
  g.image("picture.lid" + Math.min(8, Math.round(shut * 8)), 0, 0, w, h);
};
draw("canvas.eyeL", eye(-1));
draw("canvas.eyeR", eye(1));
