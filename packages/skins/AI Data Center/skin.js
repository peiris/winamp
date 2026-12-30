const HALF = 196, VX = 272, VY = 146, DZ = 0.4667, ROWS = 12, TOP = 40, RH = 23.166666666666668, FLOOR = 332, FAR = 2.3335, ZONES = [{"side":-1,"a":0,"b":0,"f":[78,50,66,242]},{"side":1,"a":0,"b":0,"f":[400,50,66,242]},{"side":-1,"a":1,"b":1,"f":[138,76,33,119]},{"side":1,"a":1,"b":1,"f":[373,76,33,119]},{"side":-1,"a":2,"b":4,"f":[170.5,94,43,101]},{"side":1,"a":2,"b":4,"f":[330.5,94,43,101]}];
const TINT = ["#2fd8c4", "#46ecd2", "#7af5c0", "#c9f56a", "#ffc94a", "#ff7a4a"];
let run = 0, last = 0;
ZONES.forEach(({ side, a, b, f: [ox, oy, fw, fh] }, zone) => {
  const cells = [];
  for (let rack = a; rack <= b; rack++) for (let k = 0; k < 2; k++) {
    const z1 = rack * DZ + DZ * (0.12 + k * 0.42), z2 = rack * DZ + DZ * (0.46 + k * 0.42), s1 = 1 / (1 + z1), s2 = 1 / (1 + z2), x1 = VX + side * HALF * s1 - ox, x2 = VX + side * HALF * s2 - ox;
    for (let r = 0; r < ROWS; r++) {
      const y = TOP + (ROWS - 1 - r) * RH, u = y + 7 - VY, v = y + RH - 8 - VY, points = [x1, VY + u * s1 - oy, x2, VY + u * s2 - oy, x2, VY + v * s2 - oy, x1, VY + v * s1 - oy];
      if (Math.min(points[1], points[3]) < fh) cells.push({ c: (rack * 2 + k) * 2 + (side > 0 ? 1 : 0), r, bright: 1 - rack * 0.07, color: TINT[Math.min(5, Math.floor(r / 2))], points });
    }
  }
  draw("canvas.rack" + zone, (g, w, h, time) => {
    const playing = player.status === "playing", levels = player.levels;
    if (zone === 0) {
      if (playing) run += Math.min(0.1, Math.max(0, time - last)) * (0.5 + player.level * 1.2);
      last = time;
    }
    for (const cell of cells) {
      const high = Math.min(1, (levels[cell.c] || 0) * 1.05) * ROWS, lit = playing && cell.r < high, idle = (cell.c * 7 + cell.r * 13) % 11 === 0;
      g.color(lit ? cell.color : idle ? "#2fd8c4" : "#1c4a4a", lit ? cell.bright : idle ? 0.75 : 0.5).path(cell.points, { close: true, fill: true });
    }
    if (a > 0) return;
    g.glow(true);
    for (let i = 0; i < 7; i++) {
      const z = FAR * (1 - ((run * 0.35 + i / 7) % 1)), s1 = 1 / (1 + z), s2 = 1 / (1 + z + 0.13), x = side * (HALF - 14), n = side * (HALF - 21), y = FLOOR - VY;
      if (VY + y * s2 - oy > fh) continue;
      g.color("#7ffff0", 0.9).path([VX + x * s1 - ox, VY + y * s1 - oy, VX + x * s2 - ox, VY + y * s2 - oy, VX + n * s2 - ox, VY + y * s2 - oy, VX + n * s1 - ox, VY + y * s1 - oy], { close: true, fill: true });
    }
    g.glow(false);
  });
});
