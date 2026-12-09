#!/bin/sh
# Synthesizes the snippet corpus and scores it through the installed speech engine.
set -eu
cd "$(dirname "$0")/.."
sentences=testing/corpus/snippets.tsv
audio=testing/corpus/work/snippets-audio
mkdir -p "$audio"
while IFS="$(printf '\t')" read -r id kind speech; do
    for voice in Samantha Daniel Karen; do
        say -v "$voice" -o "$audio/$id-$voice.aiff" "$speech"
    done
done < "$sentences"
swift run --package-path packages/ReechoParakeet reecho-eval snippets \
    --audio "$audio" --sentences "$sentences" "$@"
