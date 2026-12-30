const COLS = 18, ROWS = 4, BINS = 5;
const GRID = { x: 3, y: 33, w: 240, h: 49 };
const BIN = { y: 129, w: 43, h: 11, gap: 6.2 };
const INK = "#C9F4FA", LINE = "#6FDDEC", LIT = "#FFFFFF", GLASS = "#0B1A1D";

const rand = n => { const v = Math.sin(n * 127.1 + 11.7) * 43758.5453; return v - Math.floor(v); };
let digits = [], seed = 1, clock = 0, sortedAt = -9, bin = 0, shown = [0, 0, 0, 0, 0], readAt = -9;

const deal = () => { seed++; digits = Array.from({ length: COLS * ROWS }, (_, i) => String(Math.floor(rand(i + seed * 97) * 10))); };
const refine = () => { sortedAt = clock; bin = Math.floor(rand(seed * 13 + clock) * BINS); };
deal();

const spot = t => [(0.5 + 0.38 * Math.sin(t * 0.31) * Math.cos(t * 0.13 + 1)) * COLS, (0.5 + 0.28 * Math.sin(t * 0.23 + 2)) * ROWS];
const binX = i => 3 + i * (BIN.w + BIN.gap);

let trace = [];
draw("canvas.scope", (g, width, height) => {
  const mid = height / 2;
  if (player.status === "playing") {
    const wave = player.wave;
    // Give quieter signals up to 2.5x gain on the small display.
    const peak = Math.max(0.4, Math.max(...wave), -Math.min(...wave));
    const scale = (mid - 1) / peak;
    trace = wave.map((sample, i) => [
      1 + i * (width - 2) / (wave.length - 1),
      mid - sample * scale
    ]);
  } else if (player.status !== "paused") {
    trace = [];
  }
  g.color(INK).width(1);
  if (trace.length > 1) g.path(trace);
  else g.line(1, mid, width - 1, mid);
});

draw("canvas.screen", (g, width, height, time) => {
  if (player.status === "playing" || time - sortedAt < 1.2) clock = Math.floor(time * 15) / 15;
  const t = clock, since = t - sortedAt, sorting = since >= 0 && since < 0.9;
  const [cx, cy] = spot(sorting ? sortedAt : t);
  const cw = GRID.w / COLS, ch = GRID.h / ROWS, sway = player.status === "playing" ? 1 : 0;

  g.color(LINE, 1).width(1);
  g.box(3, 3, 122, 16);
  for (const y of [23, 29, 85, 122, 124.5]) g.line(0, y, width, y);

  digits.forEach((digit, i) => {
    const col = i % COLS, row = Math.floor(i / COLS);
    const near = Math.exp(-((col - cx) ** 2 / 4 + (row - cy) ** 2 / 2));
    let x = GRID.x + (col + 0.5) * cw + Math.sin(t * 0.9 + i * 1.7) * (0.6 + near * 2) * sway;
    let y = GRID.y + (row + 0.5) * ch + Math.cos(t * 0.8 + i * 2.3) * (0.6 + near * 1.6) * sway;
    let size = 7.5 + near * (3 + 9 * player.bass), alpha = 0.8 + near * 0.2;
    if (sorting && near > 0.3) {
      const k = Math.min(1, since / 0.8) ** 2;
      x += (binX(bin) + BIN.w / 2 - x) * k;
      y += (BIN.y - y) * k;
      size *= 1 - 0.6 * k;
      alpha *= 1 - k;
    }
    if (!sorting) y = Math.min(GRID.y + GRID.h - size * 0.5, Math.max(GRID.y + size * 0.5, y));
    g.color(near > 0.35 ? LIT : INK, alpha).text(digit, x, y - size * 0.6, size, "center");
  });

  if (player.status !== "paused" && (time < readAt || time - readAt > 0.12)) {
    readAt = time;
    shown = shown.map((old, i) => old + (Math.min(1, Math.max(...player.levels.slice(i * 4, i * 4 + 4))) - old) * 0.6);
  }
  for (let i = 0; i < BINS; i++) {
    const x = binX(i), hot = sorting && i === bin, y = BIN.y + BIN.h + 2;
    if (hot) g.color(LINE, 0.45).rect(x, BIN.y, BIN.w, BIN.h);
    g.color(LINE, 0.55).rect(x, y, BIN.w * shown[i], BIN.h);
    g.color(LINE, 1).box(x, BIN.y, BIN.w, BIN.h).box(x, y, BIN.w, BIN.h);
    g.color(LIT, 1).text("0" + (i + 1), x + BIN.w / 2, BIN.y + 0.6, 8, "center");
    g.text(Math.round(shown[i] * 100) + "%", x + 3, y + 0.6, 8, "left");
  }

  const done = player.duration > 0 ? Math.floor(100 * player.position / player.duration) : 0;
  g.color(INK, 1).text(done + "% Complete", 202, 5, 9.5, "right");
});

player.on("track", () => { deal(); refine(); });
player.on("click", "canvas.screen", refine);
player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.quieter", () => player.setVolume(Math.max(0, player.volume - 5)));
