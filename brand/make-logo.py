#!/usr/bin/env python3
"""Draws the Loose Ends thread once and writes every file that uses it: SVGs, the app icon, and the path for the app's own code.
Needs rsvg-convert and iconutil. Run from anywhere: python3 brand/make-logo.py"""
import math, pathlib, shutil, subprocess, tempfile

HERE = pathlib.Path(__file__).resolve().parent
NIGHT_TOP, NIGHT, THREAD, TIP = '#26375F', '#131B2A', '#FFC043', '#F1F4F8'
START, CURVES = (60, 690), [((300, 690), (470, 650), (566, 520)), ((650, 404), (612, 250), (506, 250)),
                            ((398, 250), (372, 400), (420, 530)), ((466, 654), (566, 716), (660, 690)), ((752, 665), (800, 590), (752, 478))]
WIDTH, GAP = 76, 22

def sample(n=160):
    pts, a = [START], START
    for b, c, d in CURVES:
        for i in range(1, n + 1):
            t = i / n; u = 1 - t
            pts.append(tuple(u**3*a[k] + 3*u*u*t*b[k] + 3*u*t*t*c[k] + t**3*d[k] for k in (0, 1)))
        a = d
    return pts

def crossing(p):
    for i in range(len(p) - 1):
        for j in range(i + 40, len(p) - 1):
            (x1, y1), (x2, y2), (x3, y3), (x4, y4) = p[i], p[i+1], p[j], p[j+1]
            d = (x1-x2)*(y3-y4) - (y1-y2)*(x3-x4)
            if not d: continue
            t, u = ((x1-x3)*(y3-y4) - (y1-y3)*(x3-x4)) / d, ((x1-x3)*(y1-y2) - (y1-y3)*(x1-x2)) / d
            if 0 <= t < 1 and 0 <= u < 1: return i, j
    raise SystemExit('the thread no longer crosses itself')

P = sample(); over, under = crossing(P)

def along(i, distance, step):
    """The index a given length away from i."""
    gone = 0
    while 0 < i < len(P) - 1 and gone < distance:
        gone += math.dist(P[i], P[i + step]); i += step
    return i

def line(a, b): return 'M ' + ' L '.join(f'{x:.1f} {y:.1f}' for x, y in P[a:b + 1:4] + [P[b]])

# The first pass goes over. The second stops short on each side of it, which leaves a clean gap.
angle = lambda i: math.atan2(P[i+3][1] - P[i-3][1], P[i+3][0] - P[i-3][0])
need = (WIDTH / 2 + GAP) / abs(math.sin(angle(over) - angle(under))) 
tip = along(len(P) - 2, 70, -1)

def mark(thread, tipcolour):
    stroke = f'fill="none" stroke-width="{WIDTH}" stroke-linejoin="round"'
    cut = f'<mask id="cut" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><rect width="1024" height="1024" fill="#fff"/><path d="{line(along(over, 190, -1), along(over, 190, 1))}" fill="none" stroke="#000" stroke-width="{WIDTH + 2 * GAP}"/></mask>'
    mid = along(over, 330, 1)
    return (f'<defs>{cut}</defs><g mask="url(#cut)"><path d="{line(mid, tip)}" {stroke} stroke="{thread}"/>'
            f'<path d="{line(tip, len(P) - 1)}" {stroke} stroke="{tipcolour}" stroke-linecap="round"/><path d="{line(along(tip, WIDTH / 2 + 6, -1), tip)}" {stroke} stroke="{thread}"/></g>'
            f'<path d="{line(0, along(mid, 4, 1))}" {stroke} stroke="{thread}"/>')

def svg(body, box='0 0 1024 1024'): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{box}">{body}</svg>\n'
tile = lambda x, size, r: (f'<defs><clipPath id="tile"><rect x="{x}" y="{x}" width="{size}" height="{size}" rx="{r}"/></clipPath><linearGradient id="night" x1="0" y1="0" x2="0" y2="1">'
    f'<stop offset="0" stop-color="{NIGHT_TOP}"/><stop offset="1" stop-color="{NIGHT}"/></linearGradient></defs><g clip-path="url(#tile)"><rect x="{x}" y="{x}" width="{size}" height="{size}" fill="url(#night)"/>{mark(THREAD, TIP)}</g>')

(HERE / 'icon.svg').write_text(svg(tile(100, 824, 186)))
(HERE / 'mark-on-dark.svg').write_text(svg(mark(THREAD, TIP), '60 190 760 570'))
(HERE / 'mark-on-light.svg').write_text(svg(mark('#B87A00', NIGHT), '60 190 760 570'))
(HERE / 'mark-one-colour.svg').write_text(svg(mark('#000', '#000'), '60 190 760 570'))

with tempfile.TemporaryDirectory() as tmp:
    iconset = pathlib.Path(tmp) / 'AppIcon.iconset'; iconset.mkdir()
    for size in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            name = f'icon_{size}x{size}{"@2x" if scale == 2 else ""}.png'
            subprocess.run(['rsvg-convert', '-w', str(size * scale), str(HERE / 'icon.svg'), '-o', str(iconset / name)], check=True)
    subprocess.run(['iconutil', '-c', 'icns', str(iconset), '-o', str(HERE / 'AppIcon.icns')], check=True)
    shutil.copy(iconset / 'icon_512x512.png', HERE / 'icon.png')

# The app draws the same thread itself, so the menu bar and header stay sharp. Units: 0 to 1 across the mark, y down.
def c_points(a, b): return ', '.join(f'{{{(x-60)/760:.4f}, {(y-190)/760:.4f}}}' for x, y in P[a:b + 1:8] + [P[b]])
before, after = along(under, need, -1), along(under, need, 1)
(HERE.parent / 'src' / 'ThreadPath.h').write_text(f'''// Written by brand/make-logo.py. Do not edit.
static const CGFloat LEThreadWidth = {WIDTH / 760:.4f}, LEThreadHeight = {570 / 760:.4f};
static const CGPoint LEThreadOver[] = {{{c_points(0, before)}}};
static const CGPoint LEThreadUnder[] = {{{c_points(after, tip)}}};
static const CGPoint LEThreadTip[] = {{{c_points(tip, len(P) - 1)}}};
''')
