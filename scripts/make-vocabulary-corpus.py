#!/usr/bin/env python3
"""Synthesizes the vocabulary eval corpus with the macOS `say` command.

Usage: scripts/make-vocabulary-corpus.py <output-dir> [voice ...]
Writes `<id>-<voice>.aiff` for every sentence in
packages/ReechoEvals/Corpora/vocabulary/sentences.tsv and every voice.
"""

import pathlib
import subprocess
import sys

VOICES = ["Samantha", "Daniel", "Karen", "Moira", "Rishi", "Tessa"]


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = pathlib.Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    root = pathlib.Path(__file__).resolve().parent.parent
    sentences = root / "packages/ReechoEvals/Corpora/vocabulary/sentences.tsv"
    for line in sentences.read_text(encoding="utf-8").splitlines():
        identifier, _kind, _unused, written, spoken = (line.split("\t") + [""] * 5)[:5]
        for voice in sys.argv[2:] or VOICES:
            target = out / f"{identifier}-{voice}.aiff"
            subprocess.run(["say", "-v", voice, "-o", str(target), spoken or written], check=True)


if __name__ == "__main__":
    main()
