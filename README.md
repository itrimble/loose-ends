<p align="center"><img src="brand/icon.png" width="128" alt="Loose Ends icon: a yellow shoelace looping into a handwritten letter e"></p>
<h1 align="center">Loose Ends</h1>
<p align="center"><b>It remembers what you started.</b></p>

> **Status: in development.** There's no ready-made download yet. You can build it yourself with the steps below.

I've got ADHD, so I tend to forget stuff. A project gets sidelined before it's finished. Or I'm working on an app, it needs a website, and I need something to tell me.

So I made something to tell me. On 19 December 2026 I pointed Loose Ends at my own projects folder. It counted 129 projects, and 76 of them had something left hanging.

It didn't hand me a list of 76. It picked three.

<p align="center"><img src="docs/today.webp" width="420" alt="The Loose Ends panel. It says 11 projects, 7 with something left hanging. Under Pick one of these are three cards: Tidepool, waiting on you, pick a price before the store page goes up; Birdcall, going quiet, cut the quiz down to ten questions; Paper Lantern, sidelined, level 9 cannot be finished if you light the last lantern first. Each has Start session, Open project and Not today buttons."></p>
<p align="center"><i>The Today page with invented projects, captured on 19 December 2026.</i></p>

## What it does

Loose Ends is a Mac panel that lives on the right edge of one display.

1. **It reads what you already write.** Handover notes, status files and to-do lists in each project folder, plus what Git says you haven't committed or pushed.
2. **It picks three.** Press **Not today** and that project leaves you alone until tomorrow.
3. **It shows everything when you ask.** Bird's eye has every project as its own icon, with a count of what's left.
4. **It gets you going.** Tick one loose end, or several that belong together, and start a coding session on them. It opens Claude Code, Codex or a command of your own, in the right folder, with the goal already written.

You can add your own reminders, snooze a project for a week, or park it. The panel never edits your notes.

## Straight into the terminal

This is my favourite part. Tick the loose ends that go together, press **Start session**, and you're vibe coding: your terminal opens in the right folder, with a `/goal` already written from your own notes.

<p align="center"><img src="docs/session.webp" width="760" alt="A terminal beside the Loose Ends panel. Claude Code reports that the tide chart is fixed and tested, asks what price the store page should launch at, and says Goal achieved. The panel lists three loose ends."></p>
<p align="center"><i>A real Claude Code session on an invented project, captured on 19 December 2026. It took 31 seconds.</i></p>

The goal asks for proof that each thing is done. Anything that's your decision is marked **[needs me]**, so the session asks you and leaves it alone. At the end it takes the finished ones out of the notes, and they drop off the panel by themselves.

It opens iTerm2 if you have it, or Terminal. Your coding tool needs its own account, and its own permission settings still apply.

## Bird's eye

| Bird's eye says | Meaning |
|---|---|
| Moving | You touched it in the last week |
| Going quiet | Something's unfinished, and it's been more than a week |
| Sidelined | Something's unfinished, and it's been more than a month |
| Nothing pending | It found nothing left to do |

Each state has its own shape as well as its own colour. I don't see red and green well, so colour never has to do the job alone.

## It fits in

The panel sits just above the Dock and slides when the space changes. It copies the corners of the window beside it, or joins onto that window so the two look like one. It can take on that window's colour too, and the text stays readable: I checked 5,832 background colours, and the text never dropped below a 4.5 to 1 contrast.

<p align="center"><img src="docs/joined.webp" width="760" alt="A dark writing app with the Loose Ends panel joined to its right side. The panel has turned the same dark purple, and the two share one outline."></p>
<p align="center"><i>Joined to an invented writing app and matching its colour, captured on 19 December 2026.</i></p>

Copying exact corners and colours needs macOS's Screen Recording permission. It's off unless you choose it. Without it, you get the usual macOS corner, and light or dark mode.

## It keeps up by itself

You never press refresh. When a note changes or you commit something, the panel waits until that project has been quiet for three seconds, reads it again, and updates. Finish something, and it leaves the list. Anything you'd ticked or half typed stays where it was.

## Where's the AI?

In one small job. Plain code decides what's on the list. If a note is long and rambling, a small AI on your Mac turns it into one short instruction. Plain code then checks that against your note, and if it strayed, you see your own words instead. Your original always sits right underneath.

You can pick from two:

- **Qwen 3.5 4B**, if you add it. Press **Download Qwen** in Settings. It's a 2.7 GB download from Hugging Face, checked when it arrives. It also tells you when a note reads as if it's already finished.
- **Apple's built-in model**, if you don't. There's nothing to install, but Apple Intelligence has to be on.

On 19 December 2026 both got the same 40 long notes from my own projects. Claude, which helped me build this, read the answers without knowing which model wrote which:

| | Good | Misleading | Kept my own words |
|---|---|---|---|
| Apple's model | 9 | 14 | 17 |
| Qwen 3.5 4B | 20 | 7 | 13 |

Qwen's row includes a step Apple's doesn't have: it's asked first whether the note is still open. I added that after seeing the first results. Without it, Qwen got 20 good and 16 misleading. It's one run on one Mac, and 7 in 40 is still too many to trust blindly. So the AI never hides anything. It only says a note looks finished, and you decide.

Qwen used about 3 GB of memory while it worked, and the app puts it away after a minute of quiet.

## What it won't do

- **Send your notes anywhere.** There's no account and no tracking. It goes online only when you press something: a coding session talks to whatever service your coding tool uses, **Visit** opens a project's website in your browser, and **Download Qwen** fetches the model.
- **Read your mind.** If nothing is written down and Git is clean, it can't know.
- **Trust a stranger's project.** A folder can carry Git settings that run programs. Loose Ends switches those off before it looks, and skips the check if it can't be sure.

## Build it

You need a Mac with Apple silicon, macOS 26 and a current Xcode. The first build also fetches [llama.cpp](https://github.com/ggml-org/llama.cpp), the engine that runs Qwen, and checks that it's the exact release it expects.

```sh
scripts/build.sh                  # runs the tests, then makes build/Loose Ends.app
scripts/test-app.sh open          # opens it with invented projects
scripts/test-app.sh clicks        # presses every button and reports. Leave the keyboard alone while it runs
```

To fix a name, website or icon it got wrong, add `~/Library/Application Support/LooseEnds/projects.json`:

```json
{
  "names": { "trail-notes": "Trail Notes" },
  "sites": { "trail-notes": "trailnotes.example" },
  "logos": { "trail-notes": "art/icon.png" },
  "symbols": { "bus-stop": "bus" }
}
```

Each key is a folder name. Logos are paths inside the project, and symbols are SF Symbols names.

It's written in Objective-C, with one Swift file for Apple's model. On my M4 Max it used under 1% of one core over two minutes, with other work going on in the folder it watches. The film on the website comes from `demo/`, with the same invented projects: `record.sh` records it, `voice.py` speaks the narration with a voice that runs on the Mac, and `edit.py` cuts it. `music.py` works out every note, so there's no music to license.

Made by Ian Trimble at [Remnant Security](https://remnantsecurity.com). [MIT licence](LICENSE).
