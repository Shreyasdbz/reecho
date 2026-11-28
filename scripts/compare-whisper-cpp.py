#!/usr/bin/env python3
"""Runs a Whisper model through whisper.cpp on the eval corpus, as the comparison run.

whisper.cpp (MIT, https://github.com/ggml-org/whisper.cpp) is used as an external
tool: install it with `brew install whisper-cpp`. Nothing here is linked into the
app or into ReechoCore. The model (MIT, OpenAI Whisper weights converted to ggml,
https://huggingface.co/ggerganov/whisper.cpp) is downloaded to testing/corpus/work
and checked against a pinned SHA-256.

The script exports every corpus recording to 16 kHz mono WAV with `reecho-eval
export` (so both engines hear the same samples, including the derived noisy and
quiet recordings), starts `whisper-server` once so the model stays loaded, sends
each recording PASSES times, and writes a run file that `scripts/run-evals.sh
--compare` scores with the same code as Reecho's own run. The language is
detected by the model, as it is for Reecho.

Usage: scripts/compare-whisper-cpp.py [--model large-v3-turbo] [--passes 3]
"""

import argparse
import hashlib
import json
import pathlib
import subprocess
import sys
import time
import urllib.request
import uuid
import wave

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORK = ROOT / "testing" / "corpus" / "work"
MODEL_URL = "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-{}.bin"
MODEL_SHA256 = {
    "large-v3-turbo": "1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69",
    "small": "1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b",
    "base": "60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe",
}
PORT = 8177


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def model_path(name):
    path = WORK / f"ggml-{name}.bin"
    if not path.is_file():
        print(f"downloading the {name} model")
        urllib.request.urlretrieve(MODEL_URL.format(name), path)
    if sha256(path) != MODEL_SHA256[name]:
        sys.exit(f"error: {path} does not match the pinned SHA-256; delete it and run again")
    return path


def transcribe(wav):
    boundary = uuid.uuid4().hex
    fields = {"response_format": "json", "language": "auto", "temperature": "0.0"}
    body = b""
    for key, value in fields.items():
        body += f'--{boundary}\r\nContent-Disposition: form-data; name="{key}"\r\n\r\n{value}\r\n'.encode()
    body += (
        f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{wav.name}"\r\n'
        "Content-Type: audio/wav\r\n\r\n"
    ).encode() + wav.read_bytes() + f"\r\n--{boundary}--\r\n".encode()
    request = urllib.request.Request(
        f"http://127.0.0.1:{PORT}/inference", data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    start = time.perf_counter()
    with urllib.request.urlopen(request, timeout=600) as response:
        text = json.loads(response.read())["text"]
    return " ".join(text.split()), (time.perf_counter() - start) * 1000


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--model", default="large-v3-turbo", choices=sorted(MODEL_SHA256))
    parser.add_argument("--passes", type=int, default=3)
    arguments = parser.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    manifest_path = ROOT / "testing" / "corpus" / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    model = model_path(arguments.model)

    subprocess.run(["scripts/fetch-corpus.py"], cwd=ROOT, check=True)
    subprocess.run(
        ["swift", "build", "-c", "release", "--package-path", "packages/ReechoParakeet", "--product", "reecho-eval"],
        cwd=ROOT, check=True)
    wavs = WORK / "wav"
    subprocess.run(
        [ROOT / "packages/ReechoParakeet/.build/release/reecho-eval", "export", "--manifest", manifest_path,
         "--audio", ROOT / "testing/corpus/audio", "--out", wavs], check=True)

    version = subprocess.run(["brew", "list", "--versions", "whisper-cpp"], capture_output=True, text=True).stdout.strip()
    log = open(WORK / f"whisper-server-{arguments.model}.log", "w")
    server = subprocess.Popen(
        ["whisper-server", "-m", str(model), "--host", "127.0.0.1", "--port", str(PORT)], stdout=log, stderr=log)
    try:
        for _ in range(120):
            try:
                urllib.request.urlopen(f"http://127.0.0.1:{PORT}/", timeout=1)
                break
            except OSError:
                time.sleep(0.5)
        else:
            sys.exit("error: whisper-server did not start; see its log in testing/corpus/work")
        timings = {}
        texts = {}
        for index in range(max(1, arguments.passes)):
            for recording in manifest["recordings"]:
                text, elapsed = transcribe(wavs / f"{recording['id']}.wav")
                texts.setdefault(recording["id"], text)
                timings.setdefault(recording["id"], []).append(elapsed)
            print(f"pass {index + 1} of {arguments.passes} done")
    finally:
        server.terminate()

    results = []
    for recording in manifest["recordings"]:
        with wave.open(str(wavs / f"{recording['id']}.wav")) as audio:
            seconds = audio.getnframes() / audio.getframerate()
        times = timings[recording["id"]]
        results.append({
            "id": recording["id"], "tags": recording["tags"], "language": recording["language"],
            "audioSeconds": seconds, "reference": recording["reference"], "hypothesis": texts[recording["id"]],
            "firstPassMilliseconds": times[0], "warmMilliseconds": times[1:], "stageMilliseconds": {},
        })
    engine = f"whisper.cpp {version.split()[-1] if version else ''} {arguments.model}".replace("  ", " ")
    out = WORK / f"whisper-cpp-{arguments.model}.json"
    out.write_text(json.dumps(
        {"engine": engine, "corpusVersion": manifest["version"], "stages": [], "results": results},
        indent=2, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
    print(f"run written to {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
