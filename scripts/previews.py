"""Restore the exact mesh shading in previews exported by scripts/check.sh --previews."""

import base64
import io
import json
import re
from pathlib import Path

from pypdf import PdfReader, PdfWriter
from pypdf.generic import DictionaryObject, NameObject


def export(name):
    src = Path(".build") / name
    page = PdfReader(src.with_suffix(".pdf")).pages[0]
    parts = json.loads(src.with_suffix(".json").read_text())
    stream = page.get_contents()
    resources = page["/Resources"]
    if "/Shading" not in resources:
        resources[NameObject("/Shading")] = DictionaryObject()
    shaders = resources["/Shading"]
    loaded = {}
    commands = []
    for part in parts:
        key = part["mesh"]
        if key not in loaded:
            doc = PdfReader(io.BytesIO(base64.b64decode(key)))
            shader = doc.pages[0]["/Resources"]["/Shading"]["/M"]
            loaded[key] = NameObject(f"/Mesh{len(loaded)}")
            shaders[loaded[key]] = shader.indirect_reference
        transform = " ".join(f"{v:.9f}" for v in part["matrix"])
        commands.append(f"q {transform} cm {loaded[key]} sh Q".encode())

    # Quartz wraps multiply-blended bezels in a form. Keep the clip and blend state.
    draws = rb"q\s+[-.\d\s]+cm\s*/Im\d+\s+Do\s*Q|/Fm\d+\s+Do"
    it = iter(commands)
    output, count = re.subn(draws, lambda _: next(it), stream.get_data())
    if not commands or count != len(commands) or re.search(rb"\sDo\b", output):
        raise ValueError(f"Unexpected Quartz output for {name}")
    del resources["/XObject"]
    stream.set_data(output)
    page[NameObject("/Contents")] = stream
    if name.startswith(("reference-", "theme-")):
        return page
    writer = PdfWriter()
    writer.add_page(page)
    writer.write(Path("Docs") / f"{name}.pdf")
    if name == "icons-150":
        detail = PdfWriter()
        keys = detail.add_blank_page(width=92, height=26)
        keys.merge_translated_page(page, -259, 129 - page.mediabox.height)
        detail.write(Path("Docs") / "panel-keys.pdf")
    print(name, count, "mesh draws")


if __name__ == "__main__":
    for preview in ["ticker", "eq", "player", "playing", "wide", "visualization", "playlist", "icons-150", "icons-active", "eq-active", "library", "options", "themes", "shade", "shade-wide", "music-search", "suggestions", "video-frame"]:
        export(preview)

    player = export("reference-player")
    queue = export("reference-list")
    writer = PdfWriter()
    stacked = writer.add_blank_page(width=player.mediabox.width, height=player.mediabox.height + queue.mediabox.height)
    stacked.merge_translated_page(player, 0, queue.mediabox.height)
    stacked.merge_page(queue)
    writer.write(Path("Docs") / "stacked.pdf")

    writer = PdfWriter()
    sheet = writer.add_blank_page(width=732, height=1448)
    for i in range(10):
        page = export(f"theme-{i}")
        assert not page.images
        if i == 7:
            grapes = PdfWriter()
            grapes.add_page(page)
            grapes.write(Path("Docs") / "grapes.pdf")
        sheet.merge_translated_page(page, 8 + (i % 2) * 362, 8 + (4 - i // 2) * 288)
    writer.write(Path("Docs") / "palettes.pdf")
