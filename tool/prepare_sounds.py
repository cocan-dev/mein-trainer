#!/usr/bin/env python3
"""Turns the files downloaded from the sound service into the app's sound pack.

    python tool/prepare_sounds.py --in <folder with sfx/ and voice/> [--out assets/soundpack]

Each file is trimmed, brought to the loudness of its kind (see RULES, the numbers
of docs/sound-design.md), checked for a seam if it is a loop, and encoded to Ogg
Vorbis, 48 kHz. A manifest.json lists what there is, so the app plays only what
it finds. Needs ffmpeg on the PATH and nothing else.

The pack is not committed: the terms of the service do not allow its sound
effects as loose files in a public place. See docs/sound-design.md, section 5.3.
"""

import argparse
import array
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

# (name starts with, loudness in LUFS, channels, loops). Ambience is the quietest;
# events sit a little above it; the voice is the loudest. Mono sounds can be
# placed left or right by the app. These are the first numbers: they are set by
# ear on the devices.
RULES = [
    ("place_", -26, 2, True),
    ("air_", -30, 2, True),
    ("bike_", -26, 1, True),
    ("pedal_stroke_", -22, 1, False),
    ("thunder_", -24, 2, False),
    ("finish_", -20, 2, False),
    ("bird_", -24, 1, False),
    ("cow_far_", -26, 1, False),
    ("cowbell_", -22, 1, False),
    ("pass_", -22, 1, False),
    ("passed_", -24, 1, False),
    ("start_", -22, 1, False),
    ("goat_", -20, 1, False),
]
VOICE = (-18, 1, False)
TRUE_PEAK = -1.5
SOUND_TYPES = {".mp3", ".wav", ".flac", ".ogg", ".m4a", ".aac"}
BUDGET_MB = 10


def run(args):
    return subprocess.run(args, capture_output=True, text=True, check=False)


def rule_for(stem, voice):
    if voice:
        return VOICE
    for prefix, lufs, channels, loops in RULES:
        if stem.startswith(prefix):
            return lufs, channels, loops
    return None


def duration(path):
    out = run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
               "-of", "csv=p=0", str(path)]).stdout.strip()
    return float(out)


def measure(path, target):
    """Reads the loudness of [path], the first pass of ffmpeg's loudnorm."""
    result = run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af",
                  f"loudnorm=I={target}:TP={TRUE_PEAK}:LRA=11:print_format=json",
                  "-f", "null", "-"])
    blocks = re.findall(r"\{[^{}]*\}", result.stderr)
    return json.loads(blocks[-1]) if blocks else None


def trimmed(source, work):
    """Takes the silence off both ends, keeping a hair of it."""
    gate = "silenceremove=start_periods=1:start_threshold=-55dB:start_silence=0.02"
    out = work / "trim.wav"
    result = run(["ffmpeg", "-hide_banner", "-y", "-i", str(source), "-af",
                  f"{gate},areverse,{gate},areverse", "-ar", "48000",
                  "-c:a", "pcm_f32le", str(out)])
    return out if result.returncode == 0 and out.exists() else None


def seam(path):
    """How far apart the first and the last sample of a loop are, 0 to 2."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1",
                          "-ar", "48000", "-f", "f32le", "-"],
                         capture_output=True).stdout
    samples = array.array("f")
    samples.frombytes(raw[: len(raw) // 4 * 4])
    if len(samples) < 200:
        return 0.0
    head = sum(samples[:50]) / 50
    tail = sum(samples[-50:]) / 50
    return abs(head - tail)


def process(source, out_dir, voice):
    stem = source.stem
    rule = rule_for(stem, voice)
    if rule is None:
        return None, "no rule for this name"
    lufs, channels, loops = rule
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        if loops:
            wav = work / "loop.wav"
            if run(["ffmpeg", "-hide_banner", "-y", "-i", str(source), "-ar",
                    "48000", "-c:a", "pcm_f32le", str(wav)]).returncode:
                return None, "ffmpeg could not read it"
        else:
            wav = trimmed(source, work)
            if wav is None:
                return None, "ffmpeg could not read it"
        seconds = duration(wav)
        if seconds < 0.15:
            return None, "nothing left after trimming"
        before = measure(wav, lufs)
        if before is None:
            return None, "could not measure the loudness"
        norm = (f"loudnorm=I={lufs}:TP={TRUE_PEAK}:LRA=11"
                f":measured_I={before['input_i']}:measured_TP={before['input_tp']}"
                f":measured_LRA={before['input_lra']}"
                f":measured_thresh={before['input_thresh']}"
                f":offset={before['target_offset']}:linear=true")
        filters = [norm]
        if not loops:
            filters.insert(0, "afade=t=in:d=0.01")
            filters.append(f"afade=t=out:st={max(seconds - 0.08, 0):.3f}:d=0.08")
        target = out_dir / f"{stem}.ogg"
        done = run(["ffmpeg", "-hide_banner", "-y", "-i", str(wav), "-af",
                    ",".join(filters), "-ac", str(channels), "-ar", "48000",
                    "-c:a", "libvorbis", "-q:a", "5", str(target)])
        if done.returncode:
            return None, "ffmpeg could not encode it"
        note = ""
        if loops:
            jump = seam(target)
            if jump > 0.05:
                note = f"seam {jump:.2f}: listen to the loop point"
        return (stem, round(seconds, 1), before["input_i"], target.stat().st_size,
                note), None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--in", dest="source", required=True, type=Path)
    parser.add_argument("--out", type=Path, default=Path("assets/soundpack"))
    args = parser.parse_args()

    manifest = {"sfx": [], "voice": []}
    total = 0
    problems = 0
    for kind, voice in (("sfx", False), ("voice", True)):
        folder = args.source / kind
        out_dir = args.out / kind
        files = sorted(p for p in folder.glob("*") if p.suffix.lower() in SOUND_TYPES)
        if not files:
            print(f"{kind}: no files in {folder}")
            continue
        out_dir.mkdir(parents=True, exist_ok=True)
        print(f"{kind}: {len(files)} files")
        for source in files:
            result, why = process(source, out_dir, voice)
            if result is None:
                problems += 1
                print(f"  SKIPPED {source.name}: {why}")
                continue
            stem, seconds, was, size, note = result
            manifest[kind].append(stem)
            total += size
            print(f"  {stem:<44} {seconds:>5}s  {was:>7} LUFS  "
                  f"{size / 1024:>6.0f} KB  {note}")
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "manifest.json").write_text(
        json.dumps(manifest, indent=1), encoding="utf-8")
    print(f"\n{len(manifest['sfx'])} sounds, {len(manifest['voice'])} voice files, "
          f"{total / 1e6:.1f} MB; {problems} skipped")
    if total > BUDGET_MB * 1e6:
        print(f"Over the budget of {BUDGET_MB} MB: drop some variations.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
