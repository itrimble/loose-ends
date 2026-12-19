#!/usr/bin/env python3
"""Makes a folder of invented projects, for tests, screenshots and the video. Nothing in it is real.

Usage: python3 demo/make-demo.py FOLDER     (FOLDER must not exist yet)
Makes FOLDER/projects and FOLDER/state. Start the app with LE_PROJECTS and LE_STATE_DIR set to them.
Needs git, and rsvg-convert for the icons."""
import json, os, pathlib, subprocess, sys, time

DAY = 86400
NOW = time.time()
GIT = ['git', '-c', 'user.name=Sam', '-c', 'user.email=sam@example.invalid', '-c', 'commit.gpgsign=false']
ENV = dict(os.environ, GIT_CONFIG_GLOBAL='/dev/null', GIT_CONFIG_SYSTEM='/dev/null')

# Simple shapes on a 100 x 100 square: background, then drawing.
ICONS = {
    'tidepool': ('#0E5A6B', '<path d="M0 62q12-10 25 0t25 0 25 0 25 0v38H0z" fill="#58C4C9"/><path d="M50 18l7 16 17 2-13 12 4 17-15-9-15 9 4-17-13-12 17-2z" fill="#FFB35C"/>'),
    'birdcall': ('#F4D35E', '<path d="M24 58c0-20 14-32 32-32 10 0 16 5 19 12l11 5-11 5c-2 18-14 28-30 28H20l12-8c-5-2-8-6-8-10z" fill="#1F3B57"/><circle cx="62" cy="41" r="4" fill="#F4D35E"/>'),
    'paper-lantern': ('#3A2350', '<ellipse cx="50" cy="50" rx="27" ry="30" fill="#FF8552"/><path d="M50 20v60M37 23c-8 16-8 38 0 54M63 23c8 16 8 38 0 54" stroke="#3A2350" stroke-width="3" fill="none" opacity=".55"/><path d="M40 18h20M40 82h20" stroke="#FFE3B3" stroke-width="6" stroke-linecap="round"/>'),
    'recipe-box': ('#E8EEF2', '<rect x="20" y="40" width="60" height="40" rx="5" fill="#C8553D"/><path d="M28 40V24h30l14 0v16" fill="#FFF" stroke="#588B8B" stroke-width="4"/><path d="M36 32h26" stroke="#588B8B" stroke-width="4" stroke-linecap="round"/><circle cx="50" cy="60" r="6" fill="#FFD5C2"/>'),
    'trail-notes': ('#2F5D3A', '<path d="M8 80l28-46 16 24 10-14 30 36z" fill="#A7D49B"/><path d="M36 34l9 14-9 5-8-6z" fill="#FFF"/><circle cx="74" cy="26" r="9" fill="#F9DC5C"/>'),
    'pocket-organ': ('#7A1F3D', '<rect x="16" y="46" width="68" height="34" rx="4" fill="#FFF"/><path d="M33 46v34M50 46v34M67 46v34" stroke="#7A1F3D" stroke-width="3"/><path d="M28 46h10v18H28zM45 46h10v18H45zM62 46h10v18H62z" fill="#2B0B16"/><path d="M26 36V22M38 36V16M50 36V22M62 36V16M74 36V22" stroke="#F2C14E" stroke-width="6" stroke-linecap="round"/>'),
    'window-box': ('#BFD7EA', '<path d="M18 62h64l-6 22H24z" fill="#8D5524"/><path d="M34 62V40M50 62V30M66 62V42" stroke="#3B7A57" stroke-width="5"/><circle cx="34" cy="36" r="9" fill="#E4572E"/><circle cx="50" cy="26" r="10" fill="#F3A712"/><circle cx="66" cy="38" r="9" fill="#E4572E"/>'),
    'night-garden': ('#10162F', '<path d="M64 18a24 24 0 1 0 14 40 28 28 0 0 1-14-40z" fill="#F5F0C8"/><path d="M26 84c0-20 2-30 8-38M34 84c0-12 8-20 18-24" stroke="#5FB49C" stroke-width="5" fill="none" stroke-linecap="round"/>'),
}

# folder, days since the last commit, is it an app, website, uncommitted files, unpushed commits, notes
PROJECTS = [
    ('tidepool', 41, True, None, 3, 2, 'Handoff.md', """# Tidepool handover

## Next steps
1. Fix the tide chart. It is an hour out after the clocks change, because the station times are saved in local time and then shifted again when they are drawn.
2. Sam to pick a price before the store page goes up.
3. Record the opening sound again without the fridge in the background.
4. Try the new map on the smallest iPad.
"""),
    ('birdcall', 19, True, None, 1, 0, 'HANDOVER.md', """# Birdcall

## Still to do
- [x] Wren, robin and blackbird recordings
- [ ] Waiting on the sound library to answer about the licence for the owl recordings.
- [ ] Cut the quiz down to ten questions, because the long version loses people around question fourteen and nobody in the test group saw the results page.
- [ ] Write the help page.
"""),
    ('paper-lantern', 63, True, 'lantern.example', 0, 4, 'Handoff.md', """# Paper Lantern

## Pending
- Level 9 cannot be finished if you light the last lantern first.
- Send the new trailer to the festival.
"""),
    ('recipe-box', 3, True, 'recipebox.example', 2, 0, 'TODO.md', """# To do
- [ ] Import from a photo of a recipe card.
- [ ] Scale a recipe for a different number of people.
"""),
    ('trail-notes', 28, True, None, 0, 0, 'Handoff.md', """# Trail Notes

## Next
- Waiting for Sam to choose between the two map styles.
- Make the offline maps smaller. The Lakes download is 1.4 GB.
"""),
    ('pocket-organ', 9, True, 'pocketorgan.example', 0, 1, 'NEXT.md', """## Next
- Pedal notes stop early when three keys are held.
"""),
    ('window-box', 1, False, 'windowbox.example', 1, 0, 'TODO.md', """## Next
- Add watering reminders for holidays.
"""),
    ('night-garden', 120, True, None, 0, 0, 'Handoff.md', """# Night Garden

## Remaining
- Moths fly through the greenhouse glass.
- Choose the music for the last scene.
- Hand the save file to the new loader.
"""),
    ('bus-stop', 6, False, None, 0, 0, None, ''),
    ('letterpress', 75, False, None, 0, 0, None, ''),
    ('morning-list', 15, False, None, 2, 0, None, ''),
]
# Tidepool has a small real bug, so the film can show a real coding session fixing it.
FILES = {'tidepool': {
    '.gitignore': '__pycache__/\n',
    'tides.json': """{
  "station": "Harbour wall",
  "zone": "Europe/London",
  "low_water": ["2026-01-14T16:05", "2026-07-14T16:05"]
}
""",
    'chart.py': """\"\"\"Draws the tide chart.\"\"\"
import json, pathlib
from datetime import datetime
from zoneinfo import ZoneInfo


def label(saved, zone):
    \"\"\"The time to print on the chart.\"\"\"
    when = datetime.fromisoformat(saved).replace(tzinfo=ZoneInfo(zone))
    return (when + when.dst()).strftime('%H:%M')


def draw(tides):
    print(f"Low water at the {tides['station'].lower()}")
    for saved in tides['low_water']:
        print(f"  {saved[:10]}  {label(saved, tides['zone'])}")


if __name__ == '__main__':
    draw(json.loads(pathlib.Path('tides.json').read_text()))
""",
    'test_chart.py': """import unittest
from chart import label


class ChartTests(unittest.TestCase):
    def test_winter(self):
        self.assertEqual(label('2026-01-14T16:05', 'Europe/London'), '16:05')


if __name__ == '__main__':
    unittest.main()
""",
}}
SYMBOLS = {'bus-stop': 'bus', 'letterpress': 'printer', 'morning-list': 'sunrise'}
NAMES = {f: f.replace('-', ' ').title() for f in [p[0] for p in PROJECTS]}


def git(path, *args, ago=0):
    when = f'{int(NOW - ago * DAY)} +0000'
    subprocess.run(GIT + ['-C', str(path), *args], check=True, stdout=subprocess.DEVNULL,
                   env=dict(ENV, GIT_AUTHOR_DATE=when, GIT_COMMITTER_DATE=when))


def age(path, days):
    os.utime(path, (NOW - days * DAY,) * 2)


def icon(path, colour, shape):
    folder = path / 'App/Assets.xcassets/AppIcon.appiconset'
    folder.mkdir(parents=True)
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><rect width="100" height="100" fill="{colour}"/>{shape}</svg>'
    subprocess.run(['rsvg-convert', '-w', '256', '-o', str(folder / 'icon.png')], input=svg.encode(), check=True)


def make(root, name, days, is_app, site, dirty, unpushed, notes, text):
    path = root / 'projects' / name
    path.mkdir(parents=True)
    git(path, 'init', '-q', '-b', 'main')
    (path / 'README.md').write_text(f'# {NAMES[name]}\n\nAn invented project.\n')
    if is_app:
        (path / 'project.yml').write_text(f'name: {name}\n')
    if site:
        (path / 'docs').mkdir()
        (path / 'docs/CNAME').write_text(site + '\n')
    if name in ICONS:
        icon(path, *ICONS[name])
    for i in range(dirty):
        (path / f'draft-{i + 1}.txt').write_text('first version\n')
    for file, body in FILES.get(name, {}).items():
        (path / file).write_text(body)
    if notes:
        (path / notes).write_text(text)
    git(path, 'add', '-A', ago=days)
    git(path, 'commit', '-qm', 'Start', ago=days + 30)
    if unpushed:
        bare = root / 'remotes' / f'{name}.git'
        subprocess.run(GIT + ['clone', '-q', '--bare', str(path), str(bare)], check=True, env=ENV, stderr=subprocess.DEVNULL)
        git(path, 'remote', 'add', 'origin', str(bare))
        git(path, 'fetch', '-q', 'origin')
        git(path, 'branch', '-q', '-u', 'origin/main')
    for i in range(max(unpushed, 1)):
        (path / 'log.txt').write_text(f'change {i + 1}\n')
        git(path, 'add', 'log.txt')
        git(path, 'commit', '-qm', f'Work on {NAMES[name]}', ago=days)
    for i in range(dirty):
        draft = path / f'draft-{i + 1}.txt'
        draft.write_text('second version\n')
        age(draft, days)
    if notes:
        age(path / notes, days)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    root = pathlib.Path(sys.argv[1]).resolve()
    if root.exists():
        sys.exit(f'{root} already exists')
    for project in PROJECTS:
        make(root, *project)
    (root / 'state').mkdir()
    (root / 'state/projects.json').write_text(json.dumps({'names': NAMES, 'symbols': SYMBOLS}, indent=1))
    print(root)


if __name__ == '__main__':
    main()
