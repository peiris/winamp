const near = 1, lanes = [-1.5, -0.5, 0.5, 1.5];
let gone = 0, before = 0, speed = 0;
const cars = [{ lane: -1, z: 2.6 }, { lane: 1, z: 5 }, { lane: 0, z: 9 }];
draw("canvas.road", (g, width, height, time) => {
  const step = Math.min(0.1, Math.max(0, time - before));
  before = time;
  const live = player.status === "playing", target = live ? 58 + player.level * 24 : 0;
  speed += (target - speed) * Math.min(1, step * (live ? 1.2 : 2.5));
  if (live && speed < 40) speed = 62;
  gone += step * speed * 0.11;
  const top = 6, cx = width / 2, deep = height - top;
  const at = (x, z) => [cx + x * 74 / z, top + deep / z];
  const quad = (x1, x2, z1, z2) => [...at(x1, z1), ...at(x2, z1), ...at(x2, z2), ...at(x1, z2)];
  g.color("#c6cbd1").path(quad(-1.5, 1.5, near, 40), { close: true, fill: true });
  g.color("#2f6fed", 0.18).path(quad(-0.34, 0.34, 1.35, 22), { close: true, fill: true });
  g.color("#2f6fed", 0.9);
  for (const side of [-1, 1]) g.path(quad(side * 0.45 - 0.012, side * 0.45 + 0.012, near, 26), { close: true, fill: true });
  g.color("#9aa0a7");
  for (const x of [-1.5, 1.5]) g.path(quad(x - 0.02, x + 0.02, near, 30), { close: true, fill: true });
  for (let i = 0; i < 12; i++) {
    const z = 1 + ((i * 1.6 - gone) % 19.2 + 19.2) % 19.2;
    for (const x of [-0.5, 0.5]) g.color("#ffffff").path(quad(x - 0.028, x + 0.028, z, z + 0.7), { close: true, fill: true });
  }
  for (const car of cars) {
    if (live) car.z -= step * (car.lane ? 0.55 : 0.12);
    if (car.z < (car.lane ? 1.5 : 7)) car.z = 16;
  }
  for (const car of [...cars].sort((a, b) => b.z - a.z)) {
    const [x, y] = at(car.lane, car.z), k = 62 / car.z, fade = Math.min(1, (17 - car.z) / 4);
    g.color("#000000", 0.16 * fade).rect(x - k * 0.46, y - k * 0.06, k * 0.92, k * 0.1);
    g.color("#8f969e", fade).path([x - k * 0.44, y, x - k * 0.44, y - k * 0.36, x - k * 0.29, y - k * 0.66, x + k * 0.29, y - k * 0.66, x + k * 0.44, y - k * 0.36, x + k * 0.44, y], { close: true, fill: true });
    g.color("#5c636b", fade).path([x - k * 0.33, y - k * 0.38, x - k * 0.24, y - k * 0.6, x + k * 0.24, y - k * 0.6, x + k * 0.33, y - k * 0.38], { close: true, fill: true });
    g.color("#d8434d", fade).rect(x - k * 0.42, y - k * 0.32, k * 0.16, k * 0.07).rect(x + k * 0.26, y - k * 0.32, k * 0.16, k * 0.07);
  }
});
const show = () => part("text.speed").text(String(Math.round(speed)));
every(0.25, show);
