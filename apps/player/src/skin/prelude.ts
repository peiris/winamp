export const prelude = String.raw`
delete globalThis.WebAssembly;
delete globalThis.SharedArrayBuffer;
(() => {
  const { stringify, parse } = JSON, hostAct = __act, hostTracks = __tracks, measure = __measure;
  const act = (name, value) => hostAct(name, stringify(value ?? null));
  const tracks = () => parse(hostTracks());
  delete globalThis.__act; delete globalThis.__tracks; delete globalThis.__measure;
  const state = {}, handlers = [], timers = new Map(), canvases = {};
  let now = 0, ids = 0, live = false, kept = false;
  const player = {};
  for (const key of ["status", "title", "artist", "song", "position", "duration", "volume", "balance",
    "muted", "shuffle", "repeat", "eq", "gains", "index", "count", "levels", "peaks", "wave", "bass",
    "mid", "treble", "level"])
    Object.defineProperty(player, key, { get: () => { live = true; return state[key]; }, enumerable: true });
  Object.assign(player, {
    do: name => act("do", name), seek: s => act("seek", s), setVolume: v => act("volume", v),
    setBalance: v => act("balance", v), setGain: (band, db) => act("gain", [band, db]),
    playTrack: i => act("track", i), message: text => act("message", String(text)),
    on(event, name, fn) {
      if (typeof name === "function") { fn = name; name = ""; }
      handlers.push({ event, name, fn });
    }
  });
  Object.defineProperty(player, "tracks", { get: () => tracks() });
  globalThis.player = player;
  globalThis.part = (name, win = "player") => {
    const set = options => { act("part", [win, name, options]); return self; };
    const self = {
      set, show: () => set({ visible: true }), hide: () => set({ visible: false }),
      move: (x, y) => set({ x, y }), resize: (width, height) => set({ width, height }),
      text: text => set({ text: String(text) }), opacity: opacity => set({ opacity }),
      turn: turn => set({ turn }), frame: frame => set({ frame })
    };
    return self;
  };
  globalThis.draw = (names, fn) => {
    for (const name of [names].flat()) { canvases[name] = fn; act("draw", String(name)); }
  };
  globalThis.measure = (text, size = 10, font = "") => measure(String(text), size, String(font));
  globalThis.after = (seconds, fn) => { timers.set(++ids, { at: now + seconds, fn }); return ids; };
  globalThis.every = (seconds, fn) => {
    seconds = Math.max(0.03, seconds);
    timers.set(++ids, { at: now + seconds, every: seconds, fn }); return ids;
  };
  globalThis.cancel = id => timers.delete(id);
  globalThis.sound = name => act("sound", name);
  globalThis.log = (...items) => act("log", items.map(i =>
    typeof i === "object" ? JSON.stringify(i) : String(i)).join(" "));
  globalThis.console = { log, warn: log, error: log };
  let steps = [];
  const add = (...step) => { if (steps.length < 20000) steps.push(step); return g; };
  const g = {
    color: (hex, alpha = 1) => add("color", hex, alpha),
    gradient: (colors, x1, y1, x2, y2) => add("gradient", colors, x1, y1, x2, y2),
    width: n => add("width", n), rect: (x, y, w, h) => add("rect", x, y, w, h),
    box: (x, y, w, h) => add("box", x, y, w, h), circle: (x, y, r) => add("circle", x, y, r),
    ring: (x, y, r) => add("ring", x, y, r), line: (a, b, c, d) => add("line", a, b, c, d),
    path: (points, { close = false, fill = false } = {}) =>
      add("path", points.flat(), close ? 1 : 0, fill ? 1 : 0),
    radial: (colors, x, y, r) => add("radial", colors, x, y, r),
    round: (x, y, w, h, r = 4) => add("round", x, y, w, h, r),
    arc: (x, y, r, from, to) => add("arc", x, y, r, from, to),
    shape: (path, { x = 0, y = 0, scale = 1, fill = true } = {}) =>
      add("shape", String(path), x, y, scale, fill ? 1 : 0),
    clip: (x, y, w, h, r = 0) => add("clip", x, y, w, h, r),
    shadow: (hex = "", blur = 0, x = 0, y = 0, alpha = 1) => add("shadow", String(hex), blur, x, y, alpha),
    cover: (x, y, w, h, r = 0) => add("cover", x, y, w, h, r),
    content: () => { kept = true; return g; },
    text: (text, x, y, size = 10, options = "left") => {
      const { align = "left", font = "", width = 0 } = typeof options === "string" ? { align: options } : options;
      return add("text", String(text), x, y, size, align === "center" ? 0.5 : align === "right" ? 1 : 0,
        String(font), width);
    },
    image: (name, x, y, w, h) => add("image", name, x, y, w, h),
    glow: on => add("blend", on === false ? 0 : 1), alpha: n => add("alpha", n),
    push: () => add("push"), pop: () => add("pop"), move: (x, y) => add("move", x, y),
    turn: d => add("turn", d), zoom: (x, y = x) => add("zoom", x, y)
  };
  const hide = (name, value) => Object.defineProperty(globalThis, name, { value });
  let song, status;
  const fire = (event, name) => {
    let ran = false;
    for (const h of handlers) if (h.event === event && (!h.name || h.name === name)) { ran = true; h.fn(name); }
    return ran;
  };
  hide("__state", next => Object.assign(state, parse(next)));
  hide("__fire", fire);
  hide("__tick", time => {
    now = time;
    let ran = false;
    if (song !== state.song) { song = state.song; ran = fire("track", song) || ran; }
    if (status !== state.status) { status = state.status; ran = fire("status", status) || ran; }
    for (const [id, timer] of [...timers]) if (timer.at <= now) {
      if (timer.every) timer.at = now + timer.every; else timers.delete(id);
      ran = true;
      timer.fn();
    }
    return fire("tick", "") || ran;
  });
  hide("__draw", (name, w, h, time, text) => {
    const fn = canvases[name];
    if (!fn) return undefined;
    const s = JSON.parse(text);
    steps = []; live = kept = false;
    if (name.startsWith("canvas.")) {
      fn(g, w, h, time, s);
      live = true;
    } else {
      s.width = w; s.height = h;
      Object.defineProperty(s, "time", { get: () => { live = true; return time; } });
      fn(g, s);
    }
    return JSON.stringify([live, kept, steps]);
  });
})();
`
