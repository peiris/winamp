for (let n = 1; n <= 10; n++) player.on("click", "button.n" + n, () => { if (n <= player.count) player.playTrack(n - 1); else player.message("No track " + n); });
player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.quieter", () => player.setVolume(Math.max(0, player.volume - 5)));
