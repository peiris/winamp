player.on("click", "button.louder", () => player.setVolume(Math.min(100, player.volume + 5)));
player.on("click", "button.softer", () => player.setVolume(Math.max(0, player.volume - 5)));
