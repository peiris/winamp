const p = (1 + Math.sqrt(5)) / 2, V = [[-1,p,0],[1,p,0],[-1,-p,0],[1,-p,0],[0,-1,p],[0,1,p],[0,-1,-p],[0,1,-p],[p,0,-1],[p,0,1],[-p,0,-1],[-p,0,1]];
const FACES = [[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1]];
const TONES = ["#EE2F3A", "#FFC62B", "#1FB655", "#2B7BFF"];
let a = 0.6, b = 0.35, seen = 0, puff = 0, speed = 0;
draw("canvas.gem", (g, w, h, time) => {
  const step = Math.min(0.1, Math.max(0, time - seen)), live = player.status === "playing";
  seen = time;
  speed += ((live ? 1 : 0) - speed) * Math.min(1, step * 3);
  a += step * speed * 1.3; b += step * speed * 0.7;
  puff += ((live ? player.bass : 0) - puff) * 0.25;
  const k = w * (0.205 + 0.045 * Math.min(1, puff)), ca = Math.cos(a), sa = Math.sin(a), cb = Math.cos(b), sb = Math.sin(b);
  const pts = V.map(([x, y, z]) => { const X = x * ca + z * sa, Z = z * ca - x * sa; return [X, y * cb - Z * sb, y * sb + Z * cb]; });
  FACES.forEach((f, i) => {
    const [A, B, D] = f.map(n => pts[n]), ux = B[0] - A[0], uy = B[1] - A[1], uz = B[2] - A[2], vx = D[0] - A[0], vy = D[1] - A[1], vz = D[2] - A[2];
    const nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx, m = Math.hypot(nx, ny, nz), side = nx * A[0] + ny * A[1] + nz * A[2] > 0 ? 1 : -1;
    if (nz * side <= 0) return;
    const light = Math.max(0, (-0.45 * nx - 0.7 * ny + 0.55 * nz) * side / m), points = [A, B, D].flatMap(q => [w / 2 + q[0] * k, h / 2 + q[1] * k]);
    g.color(TONES[i % 4], 1).path(points, { fill: true, close: true });
    g.color(light > 0.5 ? "#FFFFFF" : "#08041C", light > 0.5 ? (light - 0.5) * 0.9 : (0.5 - light) * 1.3).path(points, { fill: true, close: true });
  });
});
