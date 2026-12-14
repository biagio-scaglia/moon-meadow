"""Rigenera le immagini del README.

    python docs/tools/make_media.py "C:/percorso/Godot_v4.7.exe"
"""
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
MEDIA = ROOT / "docs" / "media"
FPS = 15


def gif(frames_dir: Path, name: str, size, colors=160, resample=Image.NEAREST) -> None:
    frames = [Image.open(f).convert("RGB").resize(size, resample) for f in sorted(frames_dir.glob(f"{name}_[0-9]*.png"))]
    # Palette unica senza dithering: niente sfarfallio e file più leggeri
    sample = Image.new("RGB", (size[0], size[1] * 12))
    for i in range(12):
        sample.paste(frames[i * len(frames) // 12], (0, i * size[1]))
    palette = sample.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
    out = [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in frames]
    out[0].save(MEDIA / f"{name}.gif", save_all=True, append_images=out[1:], duration=round(1000 / FPS), loop=0, optimize=True)


def map_image(src: Path) -> None:
    img = Image.open(src).convert("RGB")
    side = img.height
    img = img.crop(((img.width - side) // 2, 0, (img.width + side) // 2, side))
    draw = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("arialbd.ttf", 22)
    except OSError:
        font = ImageFont.load_default()
    scale = side / 64.0  # la camera inquadra 64 m
    for text, x, z in [("Santuario del tè", 0, -10.8), ("Lago lunare", 18, -16), ("Rovine", -18, -17),
                       ("Belvedere", 0, 20), ("Spawn", 5, 1), ("Camposanto", 21, 22)]:
        at = (side / 2 + x * scale, side / 2 + z * scale)
        draw.text(at, text, font=font, fill="white", anchor="mm", stroke_width=3, stroke_fill=(15, 18, 35))
    img.save(MEDIA / "mappa.png")


def main() -> None:
    godot = sys.argv[1]
    MEDIA.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([godot, "--path", str(ROOT / "vespera_meadow_godot"), "--fixed-fps", str(FPS),
                        "-s", str(ROOT / "docs" / "tools" / "capture.gd"), "--", tmp], check=True)
        frames = Path(tmp)
        gif(frames, "intro", (480, 270), colors=96)
        gif(frames, "magia", (480, 270), colors=220)
        gif(frames, "anim", (960, 440))
        gif(frames, "cavaliere", (960, 440))
        map_image(frames / "mappa_raw.png")
    for f in sorted(MEDIA.iterdir()):
        print(f"{f.name}: {f.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
