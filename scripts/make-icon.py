#!/usr/bin/env python3

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw


def find_mark_bbox(image: Image.Image) -> tuple[int, int, int, int]:
    pixels = image.load()
    xs: list[int] = []
    ys: list[int] = []
    for y in range(image.height):
        for x in range(image.width):
            red, green, blue = pixels[x, y]
            if red > 100 and green > 100 and blue > 100:
                xs.append(x)
                ys.append(y)
    if not xs:
        raise RuntimeError("На изображении не найден светлый логотип")
    return min(xs), min(ys), max(xs) + 1, max(ys) + 1


def make_app_icon(source: Image.Image, bbox: tuple[int, int, int, int], resources: Path) -> None:
    left, top, right, bottom = bbox
    mark_width = right - left
    mark_height = bottom - top
    center_x = (left + right) / 2
    center_y = (top + bottom) / 2

    side = int(round(max(mark_width, mark_height) * 1.86))
    crop_left = int(round(center_x - side / 2))
    crop_top = int(round(center_y - side / 2))
    crop_left = max(0, min(crop_left, source.width - side))
    crop_top = max(0, min(crop_top, source.height - side))
    crop = source.crop((crop_left, crop_top, crop_left + side, crop_top + side))

    canvas_size = 1024
    tile_size = 900
    margin = (canvas_size - tile_size) // 2
    radius = 205
    supersample = 4

    tile = crop.resize((tile_size * supersample, tile_size * supersample), Image.Resampling.LANCZOS).convert("RGBA")
    mask = Image.new("L", tile.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, tile.width - 1, tile.height - 1),
        radius=radius * supersample,
        fill=255,
    )
    tile.putalpha(mask)

    canvas = Image.new("RGBA", (canvas_size * supersample, canvas_size * supersample), (0, 0, 0, 0))
    canvas.alpha_composite(tile, (margin * supersample, margin * supersample))
    master = canvas.resize((canvas_size, canvas_size), Image.Resampling.LANCZOS)

    master_path = resources / "AppIcon-1024.png"
    master.save(master_path, "PNG")

    iconset = Path(tempfile.mkdtemp(prefix="antidub-icon-", suffix=".iconset"))
    try:
        icon_files = {
            "icon_16x16.png": 16,
            "icon_16x16@2x.png": 32,
            "icon_32x32.png": 32,
            "icon_32x32@2x.png": 64,
            "icon_128x128.png": 128,
            "icon_128x128@2x.png": 256,
            "icon_256x256.png": 256,
            "icon_256x256@2x.png": 512,
            "icon_512x512.png": 512,
            "icon_512x512@2x.png": 1024,
        }
        for name, size in icon_files.items():
            master.resize((size, size), Image.Resampling.LANCZOS).save(iconset / name, "PNG")
        subprocess.run(
            ["iconutil", "-c", "icns", str(iconset), "-o", str(resources / "AppIcon.icns")],
            check=True,
        )
    finally:
        shutil.rmtree(iconset, ignore_errors=True)


def make_menu_bar_icon(source: Image.Image, bbox: tuple[int, int, int, int], resources: Path) -> None:
    mark = source.crop(bbox).convert("L")
    pixels = mark.load()
    alpha = Image.new("L", mark.size, 0)
    alpha_pixels = alpha.load()
    for y in range(mark.height):
        for x in range(mark.width):
            value = max(0, min(255, int((pixels[x, y] - 8) * 255 / 243)))
            alpha_pixels[x, y] = value

    template = Image.new("RGBA", mark.size, (255, 255, 255, 0))
    template.putalpha(alpha)

    for scale, filename in ((1, "MenuBarIcon.png"), (2, "MenuBarIcon@2x.png")):
        side = 18 * scale
        target_height = 16 * scale
        target_width = max(1, int(round(target_height * template.width / template.height)))
        resized = template.resize((target_width, target_height), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (side, side), (255, 255, 255, 0))
        canvas.alpha_composite(
            resized,
            ((side - target_width) // 2, (side - target_height) // 2),
        )
        canvas.save(resources / filename, "PNG")


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(f"Использование: {sys.argv[0]} /путь/к/исходнику.jpg")

    source_path = Path(sys.argv[1])
    resources = Path(__file__).resolve().parent.parent / "Resources"
    source = Image.open(source_path).convert("RGB")
    bbox = find_mark_bbox(source)
    make_app_icon(source, bbox, resources)
    make_menu_bar_icon(source, bbox, resources)
    print(f"Готово: {resources / 'AppIcon.icns'}")


if __name__ == "__main__":
    main()
