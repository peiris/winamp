const effects = {
  "Small Room": { reverb: 22 },
  "Concert Hall": { reverb: 50 },
  "Echo": { delay: { time: 0.28, feedback: 35, mix: 22 } },
  "Slapback": { delay: { time: 0.09, feedback: 10, mix: 30 } },
  "Overdrive": { distortion: 16 },
};
let chosen = winamp.store.get("effect") || "Concert Hall";

function use(name) {
  chosen = name;
  winamp.store.set("effect", name);
  winamp.effect(effects[name] || null);
  winamp.flash("Effect: " + name);
}

for (const name of Object.keys(effects)) winamp.menu(name, () => use(name));
winamp.menu("Off", () => use("Off"));
winamp.effect(effects[chosen] || null);
