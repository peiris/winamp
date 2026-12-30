const BAYS = [{"f":[23.56,69.39,72.58,193.22],"top":3,"cols":[[0,[5]],[1,[8,7,6,5,4,3,2]],[2,[9,8,7,6,5,4,3,2,1]],[3,[10,9,8,7,6,5,4,3,2,1,0]]]},{"f":[96.14,34.26,72.58,263.49],"top":1,"cols":[[4,[13,12,11,10,9,8,7,6,5,4,3,2,1]],[5,[13,12,11,10,9,8,7,6,5,4,3,2,1]],[6,[14,13,12,11,10,9,8,7,6,5,4,3,2,1,0]],[7,[14,13,12,11,10,9,8,7,6,5,4,3,2,1,0]]]},{"f":[168.71,16.69,72.58,298.62],"top":0,"cols":[[8,[15,14,13,12,11,10,9,8,7,6,5,4,3,2,1]],[9,[16,15,14,13,12,11,10,9,8,7,6,5,4,3,2,1,0]],[10,[16,15,14,13,12,11,10,9,8,7,6,5,4,3,2,1,0]],[11,[15,14,13,12,11,10,9,8,7,6,5,4,3,2,1]]]},{"f":[241.29,34.26,72.58,263.49],"top":1,"cols":[[12,[14,13,12,11,10,9,8,7,6,5,4,3,2,1,0]],[13,[14,13,12,11,10,9,8,7,6,5,4,3,2,1,0]],[14,[13,12,11,10,9,8,7,6,5,4,3,2,1]],[15,[13,12,11,10,9,8,7,6,5,4,3,2,1]]]},{"f":[313.86,69.39,72.58,193.22],"top":3,"cols":[[16,[10,9,8,7,6,5,4,3,2,1,0]],[17,[9,8,7,6,5,4,3,2,1]],[18,[8,7,6,5,4,3,2]],[19,[5]]]}], DW = 18.144, DH = 17.566, TURNS = 40;
const TINT = ["#38e1ff", "#5cc4ff", "#8aa8ff", "#c08cff", "#ff86dc", "#ffa08a", "#ffe07a"];
let spin = 24, last = 0;
const now = part("picture.sheen"), next = part("picture.sheenNext");
const settle = () => { const at = spin / 180 * TURNS, whole = Math.floor(at); now.frame(whole % TURNS); next.frame((whole + 1) % TURNS); next.opacity(at - whole); };
settle();
BAYS.forEach(({ cols }, bay) => draw("canvas.dies" + bay, (g, w, h, time) => {
  const playing = player.status === "playing", levels = player.levels;
  if (bay === 0) {
    if (playing) { spin = (spin + Math.min(0.1, Math.max(0, time - last)) * (9 + player.level * 26)) % 180; settle(); }
    last = time;
  }
  cols.forEach(([c, rows], k) => {
    const count = playing ? Math.round(Math.min(1, (levels[c] || 0) * 1.05) * rows.length) : 1;
    for (let i = 0; i < count; i++) {
      const x = k * DW, y = rows[i] * DH;
      g.color(TINT[Math.min(6, Math.floor(i / rows.length * 7))], playing ? 0.95 : 0.45).rect(x + 0.7, y + 0.7, DW - 1.4, DH - 1.4);
      g.color("#ffffff", playing ? 0.75 : 0.3).rect(x + 2.4, y + 2.2, DW - 4.8, DH * 0.34);
    }
  });
}));
