let left = 0;

function arm(minutes) {
  left = minutes * 60;
  winamp.flash(minutes ? "Sleep in " + minutes + " minutes" : "Sleep timer off");
}

for (const minutes of [15, 30, 45, 60, 90]) winamp.menu("Stop in " + minutes + " Minutes", () => arm(minutes));
winamp.menu("Turn Off", () => arm(0));

winamp.on("tick", () => {
  if (left <= 0 || winamp.status !== "playing") return;
  left -= 1;
  if (left === 60) winamp.flash("Sleeping in a minute");
  if (left <= 0) winamp.fadeStop();
});
