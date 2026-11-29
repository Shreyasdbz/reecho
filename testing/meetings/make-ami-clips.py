"""Start a fresh diarizer on three annotated, contiguous minutes with different speaker counts."""
import sys
import wave
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile

WINDOWS = [("ES2004b", 240, "Solo"), ("EN2002b", 780, "Pair"), ("EN2002b", 660, "Trio")]


def make_clips(corpus, output):
    output.mkdir(parents=True, exist_ok=True)
    name = "ami_public_manual_1.6.2.zip"
    with ZipFile(corpus / name) as source, ZipFile(output / name, "w") as target:
        for meeting, start, label in WINDOWS:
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
    make_clips(Path(sys.argv[1]), Path(sys.argv[2]))
