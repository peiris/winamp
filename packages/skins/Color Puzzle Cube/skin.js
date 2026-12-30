const LIGHTS = [["lit0",6,1],["lit1",7,1],["lit2",8,1],["lit3",3,0],["lit4",4,0],["lit5",5,0],["lit6",0,0],["lit7",1,0],["lit8",2,0],["lit9",9,1],["lit10",10,1],["lit11",11,1],["lit12",12,1],["lit13",13,1],["lit14",14,1],["lit15",15,1],["lit16",16,1],["lit17",17,1]], STEPS = 9, ROW = ["panelKey.shuffle", "panelKey.repeat", "key.mute"], now = LIGHTS.map(() => 0), sent = LIGHTS.map(() => -1);
let step = -1, wave = 9;
const twist = () => { if (step < 0) { step = 0; ROW.forEach(n => part(n).hide()); } wave = 0; };
player.on("track", twist);
every(0.04, () => {
  const live = player.status === "playing", levels = player.levels;
  if (step >= 0) {
    part("picture.turn" + step).opacity(0);
    step++;
    if (step >= STEPS) { step = -1; ROW.forEach(n => part(n).show()); }
    part("picture.turn" + Math.max(0, step)).opacity(1);
  }
  wave += 0.04;
  LIGHTS.forEach(([name, band, top], i) => {
    const level = live ? Math.max(0, ((levels[band] || 0) - 0.18) * 1.5) : 0, sweep = Math.max(0, 1 - Math.abs(wave * 14 - i) * 0.4);
    now[i] = Math.max(level, sweep, now[i] - 0.07);
    const value = top && step >= 0 ? 0 : Math.round(Math.min(1, now[i]) * 25) / 25;
    if (value !== sent[i]) { sent[i] = value; part("picture." + name).opacity(value); }
  });
});
