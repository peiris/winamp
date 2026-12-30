let last = 0; const lit = [0, 0, 0, 0, 0]; let warm = 0;
const beat = () => {
  const live = player.status === "playing";
  for (let i = 0; i < 5; i++) {
    const want = live ? Math.max(player.levels[i * 4] || 0, player.levels[i * 4 + 1] || 0) : 0;
    lit[i] += (want - lit[i]) * (want > lit[i] ? 0.6 : 0.16);
    part("picture.fretGlow" + i).opacity(Math.min(1, lit[i] * 1.2));
  }
  warm += ((live ? 0.2 + player.bass * 0.8 : 0) - warm) * 0.25;
  part("picture.inside").opacity(Math.min(1, warm));
};
every(0.04, beat);
