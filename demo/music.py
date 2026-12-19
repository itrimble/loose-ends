"""The film's music and mix. Every note is worked out here, so there is nothing to download or license. Needs numpy.

mix(OUT.wav, length, lines, marks): lines are (seconds, voice file), marks are the moments the music turns on."""
import subprocess, wave
import numpy as np

RATE = 48000
# D major, one chord a bar: D, Bm7, Gmaj7, A. Notes are MIDI numbers, lowest first.
CHORDS = [(38, 57, 62, 66, 69), (35, 57, 62, 66, 69), (31, 59, 62, 66, 71), (33, 57, 61, 64, 69)]
# A tune that keeps leaving its last note hanging, until the end: (bar, beat, note)
TUNE = [(0, 0, 78), (0, 1.5, 76), (0, 2.5, 74), (1, 1, 73), (1, 2, 74), (2, 0, 78), (2, 1.5, 79), (2, 2.5, 78), (3, 1, 76), (3, 2.5, 73)]
hertz = lambda note: 440 * 2 ** ((note - 69) / 12)
def clock(seconds): return np.arange(int(seconds * RATE)) / RATE

def pluck(note, seconds=1.6): # a soft wooden key
    t, f = clock(seconds), hertz(note)
    return sum(a * np.sin(2 * np.pi * f * h * t) * np.exp(-t * d) for h, a, d in ((1, 1, 3.2), (2, .28, 5), (3.98, .16, 14))) * np.minimum(1, t / .004)
def pad(notes, seconds):
    t = clock(seconds)
    tone = sum(np.sin(2 * np.pi * hertz(n) * (1 + c) * t + n) + .25 * np.sin(4 * np.pi * hertz(n) * (1 - c) * t) for n in notes for c in (-.0012, .0012))
    return tone / len(notes) * np.minimum(1, t / .7) * np.minimum(1, (seconds - t) / .9)
def bass(note, seconds):
    t = clock(seconds)
    return np.tanh(1.5 * np.sin(2 * np.pi * hertz(note) * t)) * np.exp(-t * 1.4) * np.minimum(1, t / .01) * np.minimum(1, (seconds - t) / .05)
def kick():
    t = clock(.35)
    return np.sin(2 * np.pi * (46 * t + 5 * (1 - np.exp(-t * 28)))) * np.exp(-t * 11)
def tick(dice):
    t = clock(.05)
    return np.diff(dice.normal(size=len(t) + 1)) * np.exp(-t * 110)

def music(length, marks):
    """marks: pulse (keys start moving), drive (bass and drums come in), home (the last chord)."""
    dice, sound, bpm = np.random.default_rng(7), np.zeros((int((length + 3) * RATE), 2)), 96
    def put(x, at, gain, pan=0.):
        i = int(at * RATE)
        if i >= 0 and i < len(sound):
            x = x[:len(sound) - i]; sound[i:i + len(x)] += x[:, None] * gain * np.array([1 - max(0, pan), 1 + min(0, pan)])
    bars = max(1, round(marks['home'] / (240 / bpm))); bar = marks['home'] / bars; beat = bar / 4 # whole bars, so the last chord lands on the end card
    for n in range(bars):
        at, chord = n * bar, CHORDS[n % 4]
        put(pad(chord[1:], bar + .9), at, .15)
        if at + bar / 2 >= marks['pulse']:
            for k in range(8): put(pluck(chord[1 + (0, 2, 1, 3, 2, 1, 3, 2)[k]] + (12 if k % 4 == 3 else 0)), at + k * beat / 2, .10, -.35 if k % 2 else .35)
        for b, when, note in TUNE:
            if b == n % 4 and n >= 2: put(pluck(note, 2.2), at + when * beat, .13, .1)
        if at + bar / 2 >= marks['drive']:
            for k in (0, 1.5, 2): put(bass(chord[0], beat * 1.3), at + k * beat, .22)
            for k in (0, 2): put(kick(), at + k * beat, .42)
            for k in range(8): put(tick(dice), at + k * beat / 2, .035 if k % 2 else .015, .25)
    home = marks['home']
    put(pad((50, 57, 62, 66, 69), length + 2.5 - home), home, .22); put(bass(38, 2.5), home, .22)
    for k, note in enumerate((62, 66, 69, 74, 78, 86)): put(pluck(note, 3), home + k * .09, .15, (-.3, .3)[k % 2]) # the thread, tied off
    for delay, gain in ((.21, .20), (.34, .13), (.55, .07)): # a small room
        d = int(delay * RATE); sound[d:] += sound[:-d, ::-1].copy() * gain
    sound = sound[:int(length * RATE)]
    t = np.arange(len(sound)) / RATE
    return sound * (np.minimum(1, t / .4) * np.minimum(1, (length - t) / 1.2))[:, None]

def read(path):
    with wave.open(str(path)) as w:
        assert w.getframerate() == RATE and w.getnchannels() == 1 and w.getsampwidth() == 2, path
        return np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768

def mix(out, length, lines, marks):
    tune = music(length, marks); tune *= .12 / np.sqrt(np.mean(tune ** 2))
    voice, duck = np.zeros(len(tune)), np.ones(len(tune))
    for at, path in lines:
        x = read(path); x = x * (.14 / np.sqrt(np.mean(x ** 2))); i = int(at * RATE); x = x[:len(voice) - i]
        voice[i:i + len(x)] += x
        duck[max(0, i - int(.15 * RATE)):i + len(x) + int(.25 * RATE)] = .30
    box = np.ones(int(.2 * RATE)); duck = np.convolve(np.pad(duck, len(box) // 2, mode='edge'), box / len(box), 'valid')[:len(tune)]
    both = tune * duck[:, None] + voice[:, None]
    both = np.tanh(both / max(1, np.abs(both).max() / .95))
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', '2', '-i', '-', '-af', 'loudnorm=I=-16:TP=-1.5:LRA=11', '-ar', str(RATE), '-c:a', 'pcm_s16le', out], input=both.astype('<f4').tobytes(), check=True)
