"""Score Studio turns against AMI manual word intervals on 10 ms frames, including overlap."""
import argparse
import json
import wave
import zipfile
from collections import Counter
from pathlib import Path
from xml.etree import ElementTree


def mark(frames, start, end, label):
    for index in range(max(0, round(start * 100)), min(len(frames), round(end * 100))):
        frames[index].add(label)


def score(audio, annotations):
    meeting = audio.name.split(".")[0]
    with wave.open(str(audio)) as wav:
        duration = wav.getnframes() / wav.getframerate()
    count = round(duration * 100)
    reference, prediction = ([set() for _ in range(count)] for _ in range(2))
    for filename in annotations.namelist():
        if filename.startswith(f"words/{meeting}.") and filename.endswith(".words.xml"):
            speaker = filename.split(".")[1]
            for word in ElementTree.fromstring(annotations.read(filename)).findall("w"):
                if "starttime" in word.attrib and "endtime" in word.attrib:
                    mark(reference, float(word.attrib["starttime"]), float(word.attrib["endtime"]), speaker)
    for turn in json.loads(audio.with_suffix(".turns.json").read_text()):
        mark(prediction, turn["start"], turn["end"], turn["speaker"])
    refs, hyps = sorted(set.union(*reference)), sorted(set.union(*prediction))
    overlaps = Counter((a, b) for r, h in zip(reference, prediction) for a in r for b in h)
    if not refs:
        raise ValueError(f"No annotated speech in {meeting}")
    # Match each estimated voice to at most one reference voice over this recording.
    from scipy.optimize import linear_sum_assignment
    rows, cols = linear_sum_assignment([[-overlaps[a, b] for b in hyps] for a in refs]) if hyps else ([], [])
    correct = sum(overlaps[refs[i], hyps[j]] for i, j in zip(rows, cols))
    total = sum(map(len, reference))
    miss = sum(max(0, len(r) - len(h)) for r, h in zip(reference, prediction))
    false = sum(max(0, len(h) - len(r)) for r, h in zip(reference, prediction))
    confused = total - miss - correct
    print(f"{meeting} {duration:.1f}s ref={len(refs)} hyp={len(hyps)} "
          f"miss={miss/total:.1%} false={false/total:.1%} confusion={confused/total:.1%} "
          f"DER={(miss+false+confused)/total:.1%}")
    return Counter(seconds=duration, ref=total, miss=miss, false=false, confusion=confused)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("corpus", type=Path)
    folder = parser.parse_args().corpus
    with zipfile.ZipFile(folder / "ami_public_manual_1.6.2.zip") as archive:
        aggregate = Counter()
        recordings = sorted(folder.glob("*.Mix-Headset.wav"))
        if not recordings:
            parser.error("No Mix-Headset recordings found")
        for audio in recordings:
            aggregate.update(score(audio, archive))
        errors = sum(aggregate[key] for key in ("miss", "false", "confusion"))
        print(f"{len(recordings)} recordings, {aggregate['seconds']/3600:.2f} hours; "
              f"speaker-time-weighted DER={errors/aggregate['ref']:.1%}")
