"""Generate original, antialiased fluid art. Development only: requires Pillow.

The client animates atlas cells without sampling or measuring protected fills.
All atlas gutters duplicate their cell's border, avoiding adjacent-frame bleed.
No Lucid Vials artwork or code is used.
"""
from pathlib import Path
from math import sin, exp, pi, hypot
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MEDIA = ROOT / 'Media'
COLS, ROWS, CELL_W, CELL_H, PAD = 8, 16, 128, 64, 2
FRAMES = COLS * ROWS


def clamp(value):
    return max(0, min(1, value))


def smooth(value):
    value = clamp(value)
    return value * value * (3 - 2 * value)


def shade(v, potion=False, surface=0):
    depth = clamp((v - surface) / (1 - surface))
    if potion:
        return .32 + .38 * exp(-((depth - .15) / .22) ** 2) + .18 * exp(-((depth - .86) / .19) ** 2)
    return .66 + .30 * exp(-((v - .3) / .35) ** 2)


def pixel(tone, alpha=1):
    byte = round(clamp(tone) * 255)
    return byte, byte, byte, round(clamp(alpha) * 255)


def save(image, name):
    image.save(MEDIA / (name + '.tga'), compression=None)


def atlas(name, potion=False, edge=False):
    image = Image.new('RGBA', (COLS * CELL_W, ROWS * CELL_H))
    pixels = image.load()
    for frame in range(FRAMES):
        phase = frame / FRAMES * 2 * pi
        ox, oy = frame % COLS * CELL_W, frame // COLS * CELL_H
        for y in range(CELL_H):
            v = clamp((y - PAD + .5) / (CELL_H - PAD * 2))
            for x in range(CELL_W):
                u = clamp((x - PAD + .5) / (CELL_W - PAD * 2))
                surface = .18 + .055 * sin(2 * pi * u + phase) + .025 * sin(4 * pi * u - phase)
                if edge:
                    surface = .18 + .03 * sin(phase) + .012 * sin(u * pi)
                alpha = smooth((v - surface) * 64 + .7) if potion else 1
                tone = shade(v, potion, surface if potion else 0)
                if potion:
                    # The bright waterline and slower broad currents live inside
                    # the liquid's own alpha, so they never spill outside it.
                    tone += .25 * exp(-((v - surface - .018) / .025) ** 2)
                    # Continue the body's end color into the small cap; do not
                    # squeeze an entire current pattern into the rounded tip.
                    current_u = 1 if edge else u
                    tone += .055 * sin(4 * pi * current_u + 7 * v + phase) ** 4
                if edge:
                    amplitude = .018 if potion else .075
                    boundary = (.95 if potion else .90) - (.08 if potion else .12) * (2 * v - 1) ** 2
                    boundary += amplitude * sin(2 * pi * v + phase)
                    boundary += (.012 if potion else .02) * sin(4 * pi * v - phase)
                    distance = (boundary - u) * (CELL_W - PAD * 2)
                    alpha *= smooth(distance / 1.8 + .5)
                    tone += .14 * exp(-((distance - 1.8) / 2.5) ** 2)
                pixels[ox + x, oy + y] = pixel(tone, alpha)
    save(image, name)


def rect(x, y, left, right, top, bottom, radius=0):
    qx = abs(x - (left + right) / 2) - ((right - left) / 2 - radius)
    qy = abs(y - (top + bottom) / 2) - ((bottom - top) / 2 - radius)
    return hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - radius


def bottle_distance(x, y, side, inner=False):
    radius = .40 if inner else .46
    if side == 'left':
        return min(hypot(x - .5, y - .5) - radius, rect(x, y, .5, 16, .5-radius, .5+radius))
    return min(hypot(x - .15, y - .5) - radius, rect(x, y, -16, .15, .5-radius, .5+radius))


def glass_pixel(x, y, side):
    outer = bottle_distance(x, y, side) if side else max(.04-y, y-.96)
    inner = bottle_distance(x, y, side, True) if side else max(.10-y, y-.90)
    coverage = smooth(-outer * 128 + .5)
    wall = coverage * (1 - smooth(-inner * 128 + .5))
    rim = max(exp(-(outer/.012)**2), exp(-(inner/.012)**2))
    reflection = .38 * exp(-((y-.20)/.028)**2) + .10 * exp(-((y-.79)/.04)**2)
    alpha = clamp(wall*.9 + coverage*.035 + coverage*reflection)
    shine = .53 + .43*rim + .12*exp(-((y-.08)/.07)**2)
    color = [round(clamp(v*shine)*255) for v in (.72,.86,.94)]
    return *color, round(alpha*255)


def bottle_art():
    # A simple clear chamber: both ends keep their radius as the body stretches.
    for name, side, width in [('PotionChamberLeft','left',.65), ('PotionChamberRight','right',.65), ('PotionChamberGlass',None,1)]:
        image = Image.new('RGBA',(128,128))
        for y in range(128):
            for x in range(128):
                image.putpixel((x,y), glass_pixel((x+.5)/128*width,(y+.5)/128,side))
        save(image,name)
    for side in ('left','right'):
        image = Image.new('RGBA',(1024,128))
        for y in range(128):
            v=(y+.5)/128
            for x in range(1024):
                u=(x+.5)/128
                distance = bottle_distance(u if side=='left' else u-7.35,v,side,True)
                image.putpixel((x,y),pixel(1,smooth(-distance*128+.5)))
        save(image,'PotionChamberMask'+side.title())
    spark=Image.new('RGBA',(64,64))
    for y in range(64):
        for x in range(64):
            u,v=(x+.5)/32-1,(y+.5)/32-1
            core=exp(-(u*u+v*v)/.025)
            cross=exp(-u*u/.003)*exp(-abs(v)*4)+exp(-v*v/.003)*exp(-abs(u)*4)
            spark.putpixel((x,y),pixel(1,clamp(core+cross*.8)))
    save(spark,'FluidSpark')
    fade=Image.new('RGBA',(512,64))
    for x in range(512):
        alpha=smooth((511-x)/(64*1.2))
        for y in range(64): fade.putpixel((x,y),pixel(1,alpha))
    save(fade,'FluidFade')


def potion_motion():
    # Four energy levels, 128 continuous phases each. Movement and absorb events
    # select an energy level; it damps down to small ripples while standing still.
    cols, rows = 16, 32
    image = Image.new('RGBA',(cols*CELL_W,rows*CELL_H))
    pixels=image.load()
    for frame in range(512):
        energy=(frame//128)/3
        phase=(frame%128)/128*2*pi
        ox,oy=frame%cols*CELL_W,frame//cols*CELL_H
        for y in range(CELL_H):
            v=clamp((y-PAD+.5)/(CELL_H-2*PAD))
            for x in range(CELL_W):
                u=clamp((x-PAD+.5)/(CELL_W-2*PAD))
                surface=.34 + energy*.18*(2*u-1)*sin(phase)
                surface+=(.035+energy*.055)*sin(2*pi*u-2*phase)+.018*sin(4*pi*u+phase)
                alpha=smooth((v-surface)*64+.7)
                tone=shade(v,True,surface)
                tone+=.30*exp(-((v-surface-.018)/.022)**2)
                tone+=.04*sin(4*pi*u+7*v+phase)**4
                pixels[ox+x,oy+y]=pixel(tone,alpha)
    save(image,'PotionMotion')


def build():
    MEDIA.mkdir(exist_ok=True)
    fill = Image.new('RGBA', (64, 64))
    for y in range(64):
        for x in range(64):
            fill.putpixel((x, y), pixel(shade((y + .5) / 64)))
    save(fill, 'FluidFill')
    atlas('LiquidEdge', edge=True)
    potion_motion()
    current = Image.new('RGBA', (256, 64))
    for y in range(64):
        v = (y + .5) / 64
        for x in range(256):
            u = (x + .5) / 256
            wave = (.5 + .5 * sin(4 * pi * u + .7 * sin(2 * pi * v) + .3 * sin(2 * pi * u))) ** 7
            alpha = wave * exp(-((v - .42) / .35) ** 2) * .6
            current.putpixel((x, y), pixel(1, alpha))
    save(current, 'FluidCurrent')
    bottle_art()
    print('Generated Liquid textures, Potion slosh atlas, rounded glass chamber, and interior masks.')


if __name__ == '__main__':
    build()
