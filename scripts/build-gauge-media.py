"""Draw the original shield gauge textures. Requires Pillow."""

from math import cos, radians, sin
from pathlib import Path

from PIL import Image, ImageDraw


SIZE = 256
SUPERSAMPLE = 4
OUTPUT = Path(__file__).resolve().parents[1] / "Media"


def point(radius, angle):
    angle = radians(angle)
    return (
        (SIZE / 2 + radius * cos(angle)) * SUPERSAMPLE,
        (SIZE / 2 - radius * sin(angle)) * SUPERSAMPLE,
    )


def band(draw, inner, outer, start, end, shade):
    steps = max(2, round(end - start))
    angles = [start + (end - start) * i / steps for i in range(steps + 1)]
    vertices = [point(outer, angle) for angle in angles]
    vertices.extend(point(inner, angle) for angle in reversed(angles))
    draw.polygon(vertices, fill=(shade, shade, shade, 255))


def arcs(draw):
    for side in (0, 180):
        for i in range(17):
            center = side - 57 + i * (114 / 16)
            inner = 103 if i in (0, 8, 16) else 106
            band(draw, inner - 1, 118, center - 2.6, center + 2.6, 97)
            band(draw, inner, 117, center - 2.2, center + 2.2, 215)
            band(draw, 114, 117, center - 2.2, center + 2.2, 255)


def halo(draw):
    for i in range(48):
        angle = i * 7.5
        x, y = point(112, angle)
        radius = (4.3 if i % 12 == 0 else 2.75) * SUPERSAMPLE
        draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=(229, 229, 229, 255))
        if i % 12 == 0:
            radius *= 0.56
            draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=(255, 255, 255, 255))


def crescent(draw):
    band(draw, 98, 112, -67, 67, 92)
    band(draw, 100, 110, -66, 66, 217)
    band(draw, 107, 110, -66, 66, 255)
    band(draw, 94, 96, -55, 55, 159)
    for angle in (-63, -32, 0, 32, 63):
        band(draw, 99, 110, angle - 0.6, angle + 0.6, 128)


for name, draw_shape in (("Arcs", arcs), ("Halo", halo), ("Crescent", crescent)):
    canvas = Image.new("RGBA", (SIZE * SUPERSAMPLE, SIZE * SUPERSAMPLE), (0, 0, 0, 0))
    draw_shape(ImageDraw.Draw(canvas))
    canvas.resize((SIZE, SIZE), Image.Resampling.LANCZOS).save(OUTPUT / f"ShieldGauge{name}.tga")
