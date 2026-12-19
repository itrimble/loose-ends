#!/usr/bin/env python3
"""Cuts the raw recording into the captioned film: python3 demo/edit.py FOLDER FONTS OUT.mp4

FOLDER holds raw.mov and beats.txt from demo/record.sh. FONTS is a folder with Public Sans as .ttf files.
The waits while the panel notices its neighbour's new colour are shortened. Nothing else is changed. Needs ffmpeg and rsvg-convert."""
import pathlib, re, subprocess, sys, tempfile, os

FPS, W, FILM, BAR = 30, 1600, 790, 110
folder, fonts, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).resolve(), sys.argv[3]
raw, brand = folder / 'raw.mov', pathlib.Path(__file__).resolve().parent.parent / 'brand'
beat = {name: float(t) for t, name in (line.split() for line in (folder / 'beats.txt').read_text().splitlines())}

if not list(fonts.glob('*.ttf')): sys.exit(f'No .ttf files in {fonts}')

def pixels(crop, rate, *more):
    data = subprocess.run(['ffmpeg', '-v', 'error', '-i', raw, *more, '-vf', f'fps={rate},crop={crop},scale=1:1,format=rgb24', '-f', 'rawvideo', '-'], capture_output=True, check=True).stdout
    return [tuple(data[i:i + 3]) for i in range(0, len(data), 3)]

paper = pixels('12:12:2092:700', 10) # an empty patch of the panel, ten times a second
def changes(after):
    first = int(after * 10)
    return next(i / 10 for i in range(first, len(paper)) if max(abs(a - b) for a, b in zip(paper[i], paper[first])) > 40)
night = '%02X%02X%02X' % pixels('8:8:8:8', 1, '-t', '1')[0]

# Which parts of the recording are kept, in seconds
dark, light = changes(beat['dark']), changes(beat['light'])
keep = [(1, beat['started'] + 2.3), (beat['beside'] + 0.2, beat['dark'] + 0.4), (dark - 0.2, dark + 2.6), (beat['light'] - 0.3, beat['light'] + 0.4), (light - 0.2, beat['end'] - 0.1)]
def when(t): # a time in the recording, as a time in the film
    done = 0
    for a, b in keep:
        if t <= b: return done + max(0, t - a)
        done += b - a
    return done
length = when(1e9)

captions = [(0, 'It reads the notes you already keep, and picks three things.'), (when(beat['birds-eye'] - .2), 'Every project at a glance, with a count of what’s left.'),
            (when(beat['project'] - .2), 'Open one to see what’s left hanging.'), (when(beat['ticked'] - 1.3), 'Tick the ones that go together.'),
            (when(beat['started'] - .8), 'Start one coding session on all of them.'), (when(beat['beside'] + .2), 'It sits beside whatever you’re working in.'),
            (when(beat['joined']), 'It can join onto that window…'), (when(beat['dark']), '…and take on its colour.')]

# The camera: closer for the pages, pulled back for the corners. Places are in pixels of the recording after it is padded to the film's shape.
wide = round(1800 * W / FILM / 2) * 2; left = (wide - 3200) // 2; near = 1800 / 1240
top, foot, back = (near, left + 3120 - wide / near, 50), (near, left + 3120 - wide / near, 530), (1, 0, 0)
moves = [(when(beat['project'] + .5), foot), (when(beat['beside'] + .2) - .01, back)]
def track(i):
    text, last = str(top[i]), top[i]
    for at, view in moves:
        u = f'clip((on/{FPS}-{at:.3f})/0.7,0,1)'
        text += f'+({view[i] - last:.4f})*({u}*{u}*(3-2*{u}))'; last = view[i]
    return text

work = pathlib.Path(tempfile.mkdtemp())
(work / 'fonts.conf').write_text(f'<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd"><fontconfig><dir>{fonts}</dir><cachedir>{work}</cachedir></fontconfig>')
def draw(name, width, height, body):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" font-family="Public Sans" text-anchor="middle">{body}</svg>'
    subprocess.run(['rsvg-convert', '-o', work / name], input=svg.encode(), check=True, env=dict(os.environ, FONTCONFIG_FILE=str(work / 'fonts.conf'), PANGOCAIRO_BACKEND='fontconfig'))
for i, (_, words) in enumerate(captions):
    draw(f'{i}.png', W, BAR, f'<text x="{W / 2}" y="62" font-size="38" font-weight="600" fill="#FBF3E2">{words}</text>')
mark = re.sub(r'<\?xml.*?\?>', '', (brand / 'mark-on-dark.svg').read_text())
mark = re.sub(r'<svg ', '<svg x="650" y="190" ', re.sub(r'(<svg[^>]*?)\s(width|height)="[^"]*"', r'\1', re.sub(r'(<svg[^>]*?)\s(width|height)="[^"]*"', r'\1', mark)), count=1).replace('<svg ', '<svg width="300" height="220" ', 1)
draw('end.png', W, FILM + BAR, f'<rect width="100%" height="100%" fill="#{night}"/>{mark}<text x="{W / 2}" y="520" font-size="84" font-weight="700" fill="#FFF">Loose Ends</text>'
     f'<text x="{W / 2}" y="596" font-size="42" fill="#FBF3E2">It remembers what you started.</text><text x="{W / 2}" y="690" font-size="28" fill="#F5C04A">In development</text>')

graph = ''.join(f'[0:v]trim={a:.3f}:{b:.3f},setpts=PTS-STARTPTS,fps={FPS}[k{i}];' for i, (a, b) in enumerate(keep))
graph += ''.join(f'[k{i}]' for i in range(len(keep))) + f'concat=n={len(keep)},pad={wide}:1800:{left}:0:0x{night},zoompan=z={track(0)!r}:x={track(1)!r}:y={track(2)!r}:d=1:fps={FPS}:s={W}x{FILM},pad={W}:{FILM + BAR}:0:0:0x{night},format=yuv444p[v0];'
for i, (at, _) in enumerate(captions):
    to = captions[i + 1][0] if i + 1 < len(captions) else 1e6
    graph += f"[v{i}][{i + 1}:v]overlay=0:{FILM}:enable='between(t,{at:.3f},{to - .001:.3f})'[v{i + 1}];"
graph += f'[v{len(captions)}]settb=1/{FPS}[film];[{len(captions) + 1}:v]fps={FPS},format=yuv444p,settb=1/{FPS}[end];[film][end]xfade=duration=0.5:offset={length - .5:.3f},format=yuv420p[out]'
inputs = [x for i in range(len(captions)) for x in ('-loop', '1', '-t', str(length), '-i', work / f'{i}.png')] + ['-loop', '1', '-t', '3.5', '-i', work / 'end.png']
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw, *inputs, '-filter_complex', graph, '-map', '[out]', '-an', '-c:v', 'libx264', '-crf', '14', '-preset', 'fast', out], check=True)
print(f'{out}: {length + 3:.1f} seconds'); print('captions at', ', '.join(f'{t:.1f}' for t, _ in captions))
