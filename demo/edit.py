#!/usr/bin/env python3
"""Cuts the raw recording into the captioned film: python3 demo/edit.py FOLDER FONTS OUT.mp4 [--no-voice]

FOLDER holds raw.mov and beats.txt from demo/record.sh. FONTS is a folder with Public Sans as .ttf files.
FOLDER/voice holds the narration from demo/voice.py. The waits are shortened and most of the coding session is sped up, with the speed on screen. Needs ffmpeg, rsvg-convert and numpy."""
import json, pathlib, re, subprocess, sys, tempfile, os
import music

FPS, W, FILM, BAR = 30, 1600, 790, 110
GOAL, READ, DONE = 1.4, 3.6, 8.3 # the goal is on screen this long after the terminal appears, and stays for the next; the session finishes this long before it has been quiet for a while
END = 3.6 # how long the last card stays
voiced = '--no-voice' not in sys.argv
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

# Which parts of the recording are kept: from, to (in seconds), and how fast they play
dark, light = changes(beat['dark']), changes(beat['light'])
goal, done = beat['terminal'] + GOAL, beat['session-done'] - DONE
fast = round((done - goal - READ) / 6.2, 1)
GONE = (beat['gone'] - 2, beat['gone'] + 2.8, 1) # the list gets shorter by itself, about when the session ends. The film shows the two one after the other
keep = [(1, beat['birds-eye'] - 1.4, 1), (beat['birds-eye'] - 0.9, beat['project'] - 1.8, 1), (beat['project'] - 0.9, beat['started'] + 1.4, 1),
        (goal, goal + READ, 1), (goal + READ, done, fast), (done, done + 5, 1), GONE,
        (beat['beside'] + 0.2, beat['dark'] + 0.4, 1), (dark - 0.2, dark + 2.2, 1), (beat['light'] - 0.3, beat['light'] + 0.4, 1), (light - 0.2, beat['end'] - 0.1, 1)]
def when(t): # a time in the recording, as a time in the film
    at = 0
    for a, b, speed in keep:
        if t <= b and (a, b, speed) != GONE: return at + max(0, t - a) / speed
        at += (b - a) / speed
    return at
length = when(1e9)

starts = {'today': 0, 'birds-eye': when(beat['birds-eye'] - .2), 'project': when(beat['project'] - .2), 'started': when(beat['started'] - .8), 'goal': when(goal), 'working': when(goal + READ + .01),
          'achieved': when(done + .01), 'checked': sum((b - a) / speed for a, b, speed in keep[:keep.index(GONE)]) + .1, 'beside': when(beat['beside'] + .2), 'end': length - .2}
script = json.loads((pathlib.Path(__file__).parent / 'narration.json').read_text())
captions = [(starts[line['part']], line['show']) for line in script if line['show']]

# The camera: closer for the pages and the terminal, pulled back for the corners. Places are in pixels of the recording after it is padded to the film's shape.
wide = round(1800 * W / FILM / 2) * 2; left = (wide - 3200) // 2; near = 1800 / 1240; close = wide / 2010
top, foot, back = (near, left + 3120 - wide / near, 50), (near, left + 3120 - wide / near, 530), (1, 0, 0)
shell_top, shell_foot = (close, left + 128, 150), (close, left + 128, 1715 - 1800 / close)
moves = [(starts['project'] + .7, foot), (starts['goal'] - .05, shell_top), (starts['working'], shell_foot), (starts['checked'] - .2, foot), (starts['beside'] - .01, back)]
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
draw('speed.png', W, 64, f'<rect x="{W - 270}" y="8" width="250" height="48" rx="24" fill="#F5C04A"/><text x="{W - 145}" y="41" font-size="26" font-weight="700" fill="#1A2440">Sped up {fast:g}×</text>')
mark = re.sub(r'<\?xml.*?\?>', '', (brand / 'mark-on-dark.svg').read_text())
mark = re.sub(r'<svg ', '<svg x="650" y="190" ', re.sub(r'(<svg[^>]*?)\s(width|height)="[^"]*"', r'\1', re.sub(r'(<svg[^>]*?)\s(width|height)="[^"]*"', r'\1', mark)), count=1).replace('<svg ', '<svg width="300" height="220" ', 1)
draw('end.png', W, FILM + BAR, f'<rect width="100%" height="100%" fill="#{night}"/>{mark}<text x="{W / 2}" y="520" font-size="84" font-weight="700" fill="#FFF">Loose Ends</text>'
     f'<text x="{W / 2}" y="596" font-size="42" fill="#FBF3E2">It remembers what you started.</text><text x="{W / 2}" y="690" font-size="28" fill="#F5C04A">In development</text>')

graph = ''.join(f'[0:v]trim={a:.3f}:{b:.3f},setpts=(PTS-STARTPTS)/{speed},fps={FPS}[k{i}];' for i, (a, b, speed) in enumerate(keep))
graph += ''.join(f'[k{i}]' for i in range(len(keep))) + f'concat=n={len(keep)},pad={wide}:1800:{left}:0:0x{night},zoompan=z={track(0)!r}:x={track(1)!r}:y={track(2)!r}:d=1:fps={FPS}:s={W}x{FILM},pad={W}:{FILM + BAR}:0:0:0x{night},format=yuv444p[v0];'
for i, (at, _) in enumerate(captions):
    to = captions[i + 1][0] if i + 1 < len(captions) else 1e6
    graph += f"[v{i}][{i + 1}:v]overlay=0:{FILM}:enable='between(t,{at:.3f},{to - .001:.3f})'[v{i + 1}];"
graph += f"[v{len(captions)}][{len(captions) + 2}:v]overlay=0:12:enable='between(t,{starts['working']:.3f},{starts['achieved'] - .001:.3f})'[sped];"
graph += f'[sped]settb=1/{FPS}[film];[{len(captions) + 1}:v]fps={FPS},format=yuv444p,settb=1/{FPS}[end];[film][end]xfade=duration=0.5:offset={length - .5:.3f},format=yuv420p[out]'
inputs = [x for i in range(len(captions)) for x in ('-loop', '1', '-t', str(length), '-i', work / f'{i}.png')] + ['-loop', '1', '-t', str(END + .5), '-i', work / 'end.png', '-loop', '1', '-t', str(length), '-i', work / 'speed.png']
lines = [(starts[line['part']] + .25, folder / 'voice' / f"{line['part']}.wav") for line in script] if voiced else []
talk = [(at, at + len(music.read(path)) / music.RATE) for at, path in lines]
for (_, over), (next_, _) in zip(talk, talk[1:] + [(length + END, 0)]):
    if over > next_: sys.exit(f'The line that ends at {over:.1f} runs into the next one at {next_:.1f}.')
music.mix(work / 'sound.wav', length + END, lines, {'pulse': starts['birds-eye'], 'drive': starts['goal'], 'home': length})
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw, *inputs, '-i', work / 'sound.wav', '-filter_complex', graph, '-map', '[out]', '-map', f'{len(captions) + 3}:a', '-c:a', 'aac', '-b:a', '192k', '-c:v', 'libx264', '-crf', '14', '-preset', 'fast', '-movflags', '+faststart', out], check=True)
print(f'{out}: {length + END:.1f} seconds, session sped up {fast:g} times'); print(', '.join(f'{name} {t:.1f}' for name, t in starts.items()))
