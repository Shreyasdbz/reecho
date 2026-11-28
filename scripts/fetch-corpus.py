#!/usr/bin/env python3
"""Downloads the eval corpus audio listed in testing/corpus/manifest.json.

Every file is fetched from its source, checked against the byte count and
SHA-256 in the manifest, and written to testing/corpus/audio (ignored by git).
Files that are already present and correct are not fetched again. Needs only
the Python standard library.

Usage:
  scripts/fetch-corpus.py            download what is missing and verify everything
  scripts/fetch-corpus.py --check    validate the manifest only; no network (used in CI)
  scripts/fetch-corpus.py --dest DIR write the audio somewhere else
"""

import argparse
import hashlib
import json
import pathlib
import re
import sys
import tarfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "testing" / "corpus" / "manifest.json"
USER_AGENT = "reecho-eval-corpus/1.0 (https://github.com/Shreyasdbz/reecho)"
# Licences a source may carry. Anything else (non-commercial, no-derivatives, unknown) is refused.
ALLOWED_LICENCES = {
    "CC BY 4.0",
    "CC BY-SA 4.0",
    "CC BY-SA 3.0",
    "CC0",
    "Public domain",
    "Open Speech Repository terms",
}
AUDIO_KINDS = {"file", "mix", "gain", "concatenate", "silence", "whiteNoise"}


def validate(manifest):
    """Returns a list of problems with the manifest; empty when it is sound."""
    problems = []
    if not re.fullmatch(r"\d+\.\d+\.\d+", str(manifest.get("version", ""))):
        problems.append("version must be MAJOR.MINOR.PATCH")
    sources = {}
    for source in manifest.get("sources", []):
        sources[source.get("id")] = source
        for key in ("id", "name", "homepage", "licence", "licenceURL", "attribution"):
            if not source.get(key):
                problems.append(f"source {source.get('id')}: missing {key}")
        if source.get("licence") not in ALLOWED_LICENCES:
            problems.append(f"source {source.get('id')}: licence {source.get('licence')!r} is not allowed")
    files = {}
    for entry in manifest.get("files", []):
        name = entry.get("id")
        if name in files:
            problems.append(f"file {name}: duplicate id")
        files[name] = entry
        if entry.get("source") not in sources:
            problems.append(f"file {name}: unknown source {entry.get('source')!r}")
        if not re.fullmatch(r"[0-9a-f]{64}", entry.get("sha256", "")):
            problems.append(f"file {name}: sha256 must be 64 hex digits")
        if not isinstance(entry.get("bytes"), int) or entry["bytes"] <= 0:
            problems.append(f"file {name}: bytes must be a positive integer")
        if not (entry.get("url") or (entry.get("archive") and entry.get("member"))):
            problems.append(f"file {name}: needs url, or archive and member")
        for key in ("url", "archive"):
            if entry.get(key) and not entry[key].startswith("https://"):
                problems.append(f"file {name}: {key} must be https")
    seen = set()
    for recording in manifest.get("recordings", []):
        name = recording.get("id")
        if name in seen:
            problems.append(f"recording {name}: duplicate id")
        seen.add(name)
        if not recording.get("tags"):
            problems.append(f"recording {name}: no tags")
        if "reference" not in recording or not recording.get("language"):
            problems.append(f"recording {name}: needs reference and language")
        if ("no-speech" in recording.get("tags", [])) != (recording.get("reference") == ""):
            problems.append(f"recording {name}: the no-speech tag and an empty reference go together")
        audio = recording.get("audio", {})
        if audio.get("kind") not in AUDIO_KINDS:
            problems.append(f"recording {name}: unknown audio kind {audio.get('kind')!r}")
        used = [audio.get(key) for key in ("file", "speech", "noise") if audio.get(key)] + audio.get("files", [])
        for used_file in used:
            if used_file not in files:
                problems.append(f"recording {name}: unknown file {used_file!r}")
    return problems


def is_correct(path, entry):
    if not path.is_file() or path.stat().st_size != entry["bytes"]:
        return False
    return hashlib.sha256(path.read_bytes()).hexdigest() == entry["sha256"]


def store(path, entry, data):
    digest = hashlib.sha256(data).hexdigest()
    if len(data) != entry["bytes"] or digest != entry["sha256"]:
        raise SystemExit(
            f"error: {entry['id']}: checksum mismatch (got {len(data)} bytes, sha256 {digest}; "
            f"expected {entry['bytes']} bytes, {entry['sha256']}). Nothing was written for this file."
        )
    path.write_bytes(data)


def open_url(url, byte_range=None):
    headers = {"User-Agent": USER_AGENT}
    if byte_range:
        headers["Range"] = f"bytes={byte_range[0]}-{byte_range[0] + byte_range[1] - 1}"
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=120)


def fetch(manifest, dest):
    dest.mkdir(parents=True, exist_ok=True)
    path_of = lambda entry: dest / f"{entry['id']}.{entry['format']}"
    missing = [entry for entry in manifest["files"] if not is_correct(path_of(entry), entry)]
    print(f"{len(manifest['files']) - len(missing)} of {len(manifest['files'])} files present and verified")
    archives = {}
    for entry in missing:
        if "archive" in entry:
            archives.setdefault(entry["archive"], {})[entry["member"]] = entry
            continue
        print(f"fetching {entry['id']}")
        with open_url(entry["url"], entry.get("byteRange")) as response:
            store(path_of(entry), entry, response.read())
    # Archives are read as a stream and left as soon as every wanted member has been seen,
    # so nothing but the listed recordings touches the disk.
    for url, wanted in archives.items():
        print(f"streaming {url} for {len(wanted)} files")
        with open_url(url) as response, tarfile.open(fileobj=response, mode="r|gz") as archive:
            for member in archive:
                entry = wanted.pop(member.name, None)
                if entry is None:
                    continue
                store(path_of(entry), entry, archive.extractfile(member).read())
                if not wanted:
                    break
        if wanted:
            raise SystemExit(f"error: {url} does not contain {sorted(wanted)}")
    bad = [entry["id"] for entry in manifest["files"] if not is_correct(path_of(entry), entry)]
    if bad:
        raise SystemExit(f"error: verification failed for {bad}")
    print(f"corpus {manifest['version']}: {len(manifest['files'])} files verified in {dest}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="validate the manifest and exit")
    parser.add_argument("--manifest", type=pathlib.Path, default=MANIFEST)
    parser.add_argument("--dest", type=pathlib.Path, default=ROOT / "testing" / "corpus" / "audio")
    arguments = parser.parse_args()
    manifest = json.loads(arguments.manifest.read_text(encoding="utf-8"))
    problems = validate(manifest)
    if problems:
        sys.exit("error: manifest is not valid:\n  " + "\n  ".join(problems))
    if arguments.check:
        print(f"manifest {manifest['version']}: {len(manifest['recordings'])} recordings, "
              f"{len(manifest['files'])} files, {len(manifest['sources'])} sources: valid")
        return
    fetch(manifest, arguments.dest)


if __name__ == "__main__":
    main()
