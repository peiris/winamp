let sent = false;
let heard = 0;

function submit(kind) {
  const token = winamp.store.get("token");
  const track = winamp.track;
  if (!token || !track || !track.title) return;
  const listen = {
    track_metadata: {
      artist_name: track.artist || "Unknown Artist",
      track_name: track.title,
      additional_info: { media_player: "Winamp for Mac" },
    },
  };
  if (track.album) listen.track_metadata.release_name = track.album;
  if (kind === "single") listen.listened_at = Math.floor(Date.now() / 1000) - Math.floor(heard);
  winamp.fetch(
    "https://api.listenbrainz.org/1/submit-listens",
    {
      method: "POST",
      headers: { Authorization: "Token " + token, "Content-Type": "application/json" },
      body: JSON.stringify({ listen_type: kind, payload: [listen] }),
    },
    status => {
      if (status === 401) winamp.flash("ListenBrainz did not accept the token");
    }
  );
}

winamp.menu("Set User Token…", () => {
  const token = winamp.ask("User Token", "From listenbrainz.org/settings");
  if (token) {
    winamp.store.set("token", token);
    winamp.flash("ListenBrainz token saved");
  }
});

winamp.on("track", () => {
  sent = false;
  heard = 0;
  submit("playing_now");
});

// ListenBrainz counts a song after half of it or four minutes, whichever comes first.
winamp.on("tick", () => {
  const track = winamp.track;
  if (winamp.status !== "playing" || !track || sent) return;
  heard += 1;
  const needed = track.duration > 0 ? Math.min(240, track.duration / 2) : 240;
  if (heard >= needed) {
    sent = true;
    submit("single");
  }
});
