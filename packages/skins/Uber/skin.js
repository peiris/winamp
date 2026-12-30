const turn = -18 * Math.PI / 180, gap = 27, cx = 112, cy = 122 - 24;
const stops = [[-2, 3], [-2, 1], [0, 1], [0, -1], [2, -1], [2, -2]].map(([x, y]) => {
  const a = x * gap, b = y * gap;
  return [cx + a * Math.cos(turn) - b * Math.sin(turn), cy + a * Math.sin(turn) + b * Math.cos(turn)];
});
const legs = stops.slice(1).map((p, i) => Math.hypot(p[0] - stops[i][0], p[1] - stops[i][1]));
const total = legs.reduce((a, b) => a + b, 0);
const place = share => {
  let left = share * total;
  for (let i = 0; i < legs.length; i++) {
    if (left <= legs[i] || i === legs.length - 1) {
      const k = Math.min(1, left / legs[i]), a = stops[i], b = stops[i + 1];
      return { i, x: a[0] + (b[0] - a[0]) * k, y: a[1] + (b[1] - a[1]) * k, angle: Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math.PI };
    }
    left -= legs[i];
  }
};
draw("canvas.route", (g, width, height, time) => {
  const share = player.duration > 0 ? Math.min(1, player.position / player.duration) : 0, car = place(share);
  g.color("#0A1B33", 0.9).width(8).path(stops.flat());
  g.color("#FFFFFF", 0.9).width(4.5).path(stops.flat());
  const done = stops.slice(0, car.i + 1).flat().concat([car.x, car.y]);
  g.color("#3F8CFF").width(4.5).path(done);
  const a = stops[0], b = stops[stops.length - 1];
  g.color("#111214").circle(a[0], a[1], 7).color("#FFFFFF").circle(a[0], a[1], 5.5).color("#111214").circle(a[0], a[1], 2.2);
  g.color("#111214").rect(b[0] - 7, b[1] - 7, 14, 14).color("#FFFFFF").rect(b[0] - 5.5, b[1] - 5.5, 11, 11).color("#111214").rect(b[0] - 2, b[1] - 2, 4, 4);
  const beat = player.status === "playing" ? player.bass : 0;
  g.color("#3F8CFF", 0.28).circle(car.x, car.y, 15 + beat * 9);
  g.push().move(car.x, car.y).turn(car.angle).image("thumb.seek", -15, -8.75, 30, 17.5).pop();
});
