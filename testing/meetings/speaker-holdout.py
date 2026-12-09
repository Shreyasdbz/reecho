"""Generate invented Studio holdout recordings or score the shipped estimator's turn files."""
import argparse
import hashlib
import itertools
import json
import subprocess
import tempfile
import wave
from array import array
from collections import Counter, defaultdict
from pathlib import Path

RATE = 16000
FRAME = RATE // 100
SPEECH = {
    "sam": ("Samantha", "The blue notebook is on the second shelf near the window."),
    "dan": ("Daniel", "We can send the final copy on Friday and review it together on Monday."),
    "kar": ("Karen", "I think the early train leaves just before seven in the morning."),
    "tes": ("Tessa", "The garden gate is open and the large parcel is next to the steps."),
    "yes": ("Karen", "Yes."),
    "alex": ("Alex", "Please leave the folded map on the table by the entrance."),
    "moira": ("Moira", "The morning session begins after everyone has signed in."),
    "right": ("Tessa", "Right."),
    "hold": ("Tessa", "Let me check the next page before we decide where to meet."),
}
BRIEF_SPEAKERS = {"yes": "kar", "right": "hold"}

# Placements are fixed before inference (seconds, utterance, gain). Endpoints come from the rendered stems.
SCENES = {
    "01-clean": (20, [(1, "sam", 1), (6, "dan", 1), (11, "sam", 1), (16, "dan", 1)]),
    "02-overlap": (23, [(1, "sam", 1), (2, "dan", 1), (8, "dan", 1), (9.5, "sam", 1),
                        (15, "sam", 1), (17, "dan", .4)]),
    "03-sparse": (38, [(2, "sam", 1), (31, "dan", 1)]),
    "04-interruptions": (25, [(1, "sam", 1), (3, "yes", 1), (7, "dan", 1), (13, "sam", 1),
                              (18, "dan", 1), (23, "yes", 1)]),
    "05-similar": (24, [(1, "kar", 1), (6, "tes", 1), (11, "kar", 1), (16, "tes", 1)]),
    "06-mixed-boundaries": (62, [(1, "sam", 1), (6, "dan", 1), (9, "sam", 1), (10.5, "yes", 1),
                                  (18, "dan", 1), (19.5, "sam", .4), (28.5, "kar", 1), (30.5, "dan", 1),
                                  (39, "sam", 1), (48.5, "dan", 1), (50, "yes", 1), (57, "sam", 1)]),
    "08-tuning-mixed": (57, [(1, "dan", 1), (6, "sam", 1), (9, "kar", 1), (10, "dan", .5),
                             (15, "sam", 1), (17, "yes", 1), (25, "dan", 1), (29, "sam", 1),
                             (33, "kar", 1), (39, "dan", 1), (44, "yes", 1), (49, "sam", 1)]),
    "09-held-out-mixed": (66, [(1, "alex", 1), (6, "moira", 1), (9, "alex", 1), (10, "right", 1),
                               (16, "moira", 1), (19, "hold", 1), (27, "alex", 1), (29, "moira", .5),
                               (40, "right", 1), (46, "alex", 1), (48, "hold", 1),
                               (54, "moira", 1), (60, "alex", 1)]),
}
SPLITS = {
    "legacy": ("01-clean", "02-overlap", "03-sparse", "04-interruptions", "05-similar", "06-mixed-boundaries"),
    "tuning": ("01-clean", "03-sparse", "04-interruptions", "08-tuning-mixed"),
    "held-out": ("02-overlap", "05-similar", "06-mixed-boundaries", "09-held-out-mixed"),
}
BOUNDARIES = {
    "06-mixed-boundaries": (1000, 2000, 3000, 5000),
    "08-tuning-mixed": (1000, 3000, 4000, 5000),
    "09-held-out-mixed": (1000, 2000, 3000, 4000, 5000),
}


def audio_file(folder, name):
    return folder / f"{name}.Mix-Headset.wav"


def generate(folder, split):
    folder.mkdir(parents=True, exist_ok=True)
    manifest = {}
    scenes = {name: SCENES[name] for name in SPLITS[split]}
    needed = {utterance for _, placements in scenes.values() for _, utterance, _ in placements}
    with tempfile.TemporaryDirectory() as temporary:
        stems = {}
        for name, (voice, phrase) in SPEECH.items():
            if name not in needed:
                continue
            source = str(Path(temporary) / f"{name}.aiff")
            subprocess.run(["say", "-v", voice, "-r", "185", "-o", source, phrase], check=True)
            data = subprocess.check_output(
                ["ffmpeg", "-v", "error", "-i", source, "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"]
            )
            samples = array("h", data)
            peak = max(map(abs, samples))
            if peak == 0:
                raise ValueError(f"Silent speech stem: {name}")
            active = [i for i, value in enumerate(samples) if abs(value) >= peak * .02]
            stems[name] = [int(value * 10_000 / peak) for value in samples[active[0]:active[-1] + 1]]

        def publish(name, samples, marks):
            path = audio_file(folder, name)
            with wave.open(str(path), "wb") as wav:
                wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
                wav.writeframes(array("h", samples).tobytes())
            manifest[name] = {"sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "marks": marks}

        for name, (duration, placements) in scenes.items():
            samples = [0] * (duration * RATE)
            marks = []
            for seconds, utterance, gain in placements:
                start = round(seconds * RATE)
                end = start + len(stems[utterance])
                if end > len(samples):
                    raise ValueError(f"{utterance} at {seconds}s exceeds {name}")
                for i, value in enumerate(stems[utterance], start=start):
                    samples[i] += round(value * gain)
                marks.append({
                    "start": start, "end": end, "speaker": BRIEF_SPEAKERS.get(utterance, utterance),
                    "brief": utterance in BRIEF_SPEAKERS,
                })
            publish(name, samples, marks)
            if name == "06-mixed-boundaries":
                end = RATE * 24
                publish("07-independent-excerpt", samples[:end],
                        [m | {"end": min(m["end"], end)} for m in marks if m["start"] < end])
    (folder / "annotations.json").write_text(json.dumps(manifest, indent=2) + "\n")


def mark(frames, start, end, label):
    for index in range(max(0, start), min(len(frames), end)):
        frames[index].add(label)


def match_speakers(reference, prediction):
    # Same recording-wide, one-to-one objective as score-ami.py. These fixtures have at most three voices.
    refs = sorted(set().union(*reference))
    hyps = sorted(set().union(*prediction))
    overlap = Counter((r, h) for ref, hyp in zip(reference, prediction) for r in ref for h in hyp)
    padded = hyps + [None] * max(0, len(refs) - len(hyps))
    best = max(itertools.permutations(padded, len(refs)),
               key=lambda candidate: sum(overlap[r, h] for r, h in zip(refs, candidate)))
    return {h: r for r, h in zip(refs, best) if h is not None}


def group_score(reference, prediction, brief, labels, boundaries=()):
    metrics = defaultdict(Counter)
    for frame, (ref, hyp, is_brief) in enumerate(zip(reference, prediction, brief)):
        conditions = ["total", ["silence", "single", "overlap"][min(2, len(ref))]]
        if is_brief:
            conditions.append("interruption")
        if any(abs(frame - boundary) < 50 for boundary in boundaries):
            conditions.append("boundary")
        correct = sum(labels.get(h) in ref for h in hyp)
        miss = max(0, len(ref) - len(hyp))
        extra = max(0, len(hyp) - len(ref))
        for condition in conditions:
            metrics[condition].update(
                frames=1, ref=len(ref), miss=miss, extra=extra, wrong=len(ref) - miss - correct,
                active=bool(hyp), brief=len(is_brief), brief_correct=sum(labels.get(h) in is_brief for h in hyp))
    return metrics


def score(folder, split):
    manifest = json.loads((folder / "annotations.json").read_text())
    expected = set(SPLITS[split])
    if "06-mixed-boundaries" in expected:
        expected.add("07-independent-excerpt")
    if set(manifest) != expected:
        raise ValueError(f"Annotations in {folder} do not match the {split} split")
    report = {}
    totals = defaultdict(Counter)
    for name, fixture in sorted(manifest.items()):
        audio = audio_file(folder, name)
        if hashlib.sha256(audio.read_bytes()).hexdigest() != fixture["sha256"]:
            raise ValueError(f"Audio no longer matches the frozen annotations: {audio}")
        with wave.open(str(audio)) as wav:
            assert wav.getframerate() == RATE
            frames = round(wav.getnframes() / FRAME)
        reference, prediction, brief = ([set() for _ in range(frames)] for _ in range(3))
        for cue in fixture["marks"]:
            start, end = (round(cue[key] / FRAME) for key in ("start", "end"))
            mark(reference, start, end, cue["speaker"])
            if cue["brief"]:
                mark(brief, start, end, cue["speaker"])
        for turn in json.loads(audio.with_suffix(".turns.json").read_text()):
            mark(prediction, round(turn["start"] * 100), round(turn["end"] * 100), turn["speaker"])
        labels = match_speakers(reference, prediction)
        groups = group_score(reference, prediction, brief, labels, BOUNDARIES.get(name, ()))
        for cue in fixture["marks"]:
            if not cue["brief"]:
                continue
            start, end = (round(cue[key] / FRAME) for key in ("start", "end"))
            attributed = sum(any(labels.get(h) == cue["speaker"] for h in frame) for frame in prediction[start:end])
            groups["interruption"].update(brief_turns=1, brief_turns_correct=2 * attributed >= end - start)
        report[name] = {
            "ref_voices": len(set().union(*reference)), "estimated_voices": len(set().union(*prediction)),
            "groups": groups,
        }
        if not name.endswith("independent-excerpt"):
            for key, counts in groups.items():
                totals[key].update(counts)
    print(json.dumps({"split": split, "recordings": report, "aggregate_excluding_excerpt": totals}, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("generate", "score"))
    parser.add_argument("folder", type=Path)
    parser.add_argument("--split", choices=SPLITS, default="legacy")
    args = parser.parse_args()
    {"generate": generate, "score": score}[args.action](args.folder, args.split)
