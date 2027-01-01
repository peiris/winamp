#!/usr/bin/env python3
"""Play NetEase Cloud Music in the real app with empty settings and no sound.

Run `OUTPUT_DIR=.build SWIFT_FLAGS="-O -D CHECKS" scripts/build.sh` or `scripts/check.sh` first.
The settings of an installed Winamp stay untouched, because the app gets a home folder of its own.
"""
import os
import pathlib
import subprocess
import sys
import tempfile

mac_folder = pathlib.Path(__file__).resolve().parent.parent
app_binary = mac_folder / ".build/Winamp.app/Contents/MacOS/Winamp"


def run_player(home_folder, *extra_flags):
    player_env = dict(os.environ, CFFIXED_USER_HOME=home_folder, HOME=home_folder)
    player_command = [str(app_binary), "--netease", "--secondary", *extra_flags]
    return subprocess.run(player_command, cwd=mac_folder, env=player_env, timeout=150).returncode


def main():
    with tempfile.TemporaryDirectory() as home_folder:
        # The lockdown lets the player write inside these folders but not create them. Every Mac has them.
        for folder_name in ["Application Support", "WebKit", "Caches"]:
            os.makedirs(os.path.join(home_folder, "Library", folder_name))
        sys.exit(run_player(home_folder) or run_player(home_folder, "--relaunched"))


if __name__ == "__main__":
    main()
