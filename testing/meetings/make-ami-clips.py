"""Prepare independent one-minute AMI clips for recording-level speaker evaluation."""
import argparse
import json
import wave
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile

WINDOWS = [("ES2004b", 240, "Solo"), ("EN2002b", 780, "Pair"), ("EN2002b", 660, "Trio")]


# The first non-overlapping minute with each count, with at least one annotated
# second per voice. Chosen from annotations before running the candidate.
HELD_OUT = [
    ("EN2001a", 0, "EN2001a-3"), ("EN2001a", 300, "EN2001a-2"),
    ("ES2005a", 300, "ES2005a-1"), ("IS1000a", 0, "IS1000a-2"),
    ("IS1000a", 60, "IS1000a-3"), ("IS1000a", 300, "IS1000a-1"),
    ("TS3004a", 180, "TS3004a-1"), ("TS3004a", 300, "TS3004a-3"),
]


CONFIRMATION = [
    ("EN2003a", 0, "EN2003a-3"), ("ES2006a", 120, "ES2006a-1"),
    ("ES2006a", 180, "ES2006a-2"), ("ES2006a", 420, "ES2006a-3"),
    ("IS1002b", 60, "IS1002b-1"), ("IS1002b", 180, "IS1002b-3"),
    ("IS1002b", 360, "IS1002b-2"), ("TS3005a", 0, "TS3005a-1"),
    ("TS3005a", 120, "TS3005a-2"), ("TS3005a", 600, "TS3005a-3"),
]


def make_clips(corpus, output, windows):
    output.mkdir(parents=True, exist_ok=True)
    name = "ami_public_manual_1.6.2.zip"
    with ZipFile(corpus / name) as source, ZipFile(output / name, "w") as target:
        for meeting, start, label in windows:
            with wave.open(str(corpus / (meeting + ".Mix-Headset.wav"))) as audio:
                with wave.open(str(output / (label + ".Mix-Headset.wav")), "wb") as clip:
                    clip.setparams(audio.getparams())
                    audio.setpos(start * audio.getframerate())
                    clip.writeframes(audio.readframes(60 * audio.getframerate()))
            for path in source.namelist():
                if not (path.startswith(f"words/{meeting}.") and path.endswith(".words.xml")):
                    continue
                words = ElementTree.Element("words")
                for word in ElementTree.fromstring(source.read(path)).findall("w"):
                    if "starttime" in word.attrib and "endtime" in word.attrib:
                        left = max(0, float(word.attrib["starttime"]) - start)
                        right = min(60, float(word.attrib["endtime"]) - start)
                        if left < right:
                            ElementTree.SubElement(words, "w", starttime=str(left), endtime=str(right))
                target.writestr(path.replace(meeting, label), ElementTree.tostring(words))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("corpus", type=Path)
    parser.add_argument("output", type=Path)
    cohorts = {"regression": WINDOWS, "validation": HELD_OUT, "confirmation": CONFIRMATION}
    parser.add_argument("--cohort", choices=cohorts, default="regression")
    args = parser.parse_args()
    make_clips(args.corpus, args.output, cohorts[args.cohort])
    if args.cohort == "regression":
        counts = {label + ".Mix-Headset.wav": n for label, n in [("Solo", 1), ("Pair", 2), ("Trio", 3)]}
        (args.output / "expected-speakers.json").write_text(json.dumps(counts) + "\n")
