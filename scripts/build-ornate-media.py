"""Prepare original generated frame artwork as three game-native TGA slices.

Development only: requires Pillow. Keep the original PNG as the reproducible
source; no Lucid Vials graphics are included. This only trims and slices the
source for the same stretchable geometry used by the simple chamber.
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def build():
    source = Image.open(ROOT / 'assets/ornate-potion-shell.png').convert('RGBA')
    bounds = source.getchannel('A').point(lambda value: 255 if value >= 64 else 0).getbbox()
    if not bounds:
        raise ValueError('The frame source has no visible artwork')
    source = source.crop(bounds)
    width, height = source.size
    cap = round(height * .65)
    center = width // 2
    pieces = {
        'OrnatePotionLeft': source.crop((0, 0, cap, height)),
        'OrnatePotionRight': source.crop((width-cap, 0, width, height)),
        'OrnatePotionGlass': source.crop((center-64, 0, center+64, height)),
    }
    for name, image in pieces.items():
        image.resize((128, 128), Image.Resampling.LANCZOS).save(ROOT / 'Media' / (name + '.tga'), compression=None)
    print('Prepared three original ornate Potion frame slices.')


if __name__ == '__main__':
    build()
