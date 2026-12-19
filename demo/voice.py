#!/usr/bin/env python3
"""Speaks demo/narration.json: python3 demo/voice.py FOLDER [VOICE] [SPEED]

Writes FOLDER/PART.wav for each line. Uses a Kokoro server on this Mac (LE_VOICE_URL), so nothing is sent anywhere. Needs ffmpeg."""
import json, os, pathlib, subprocess, sys, urllib.request

out, voice = pathlib.Path(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else 'af_heart'
speed = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
url = os.environ.get('LE_VOICE_URL', 'http://127.0.0.1:18761/v1/audio/speech')
trim = 'silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse'
out.mkdir(parents=True, exist_ok=True)
for line in json.loads((pathlib.Path(__file__).parent / 'narration.json').read_text()):
    body = {'model': 'mlx-community/Kokoro-82M-bf16', 'voice': voice, 'input': line['say'], 'speed': speed, 'lang_code': voice[0], 'response_format': 'wav'}
    request = urllib.request.Request(url, json.dumps(body).encode(), {'Content-Type': 'application/json'})
    sound = urllib.request.urlopen(request, timeout=120).read()
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', '-', '-af', f'{trim},highpass=f=70,acompressor=threshold=-20dB:ratio=2.5:attack=5:release=90', '-ar', '48000', '-ac', '1', out / f"{line['part']}.wav"], input=sound, check=True)
