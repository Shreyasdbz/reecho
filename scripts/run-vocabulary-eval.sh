#!/bin/sh
# Runs the personal-dictionary eval on this machine and writes its report. Part of the eval
# suite (testing/README.md): the same tool and pipeline as scripts/run-evals.sh, on the
# vocabulary sentences in testing/corpus/vocabulary, which are synthesized with the macOS
# `say` command because no licensed recordings of these names and terms exist. Needs network
# only for the Parakeet model on first use.
#
# Usage: scripts/run-vocabulary-eval.sh [--out report.md] [--ctc-dir DIR]
#   --out      where to write the report (default packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md)
#   --ctc-dir  a directory holding the Parakeet CTC 110M Core ML model, fetched by hand; adds the
#              FluidAudio CTC rescoring arm that Reecho does not ship (ADR 0007)
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
out=packages/ReechoEvals/Reports/vocabulary-parakeet-v3.md
ctc=""
invocation="scripts/run-vocabulary-eval.sh"
while [ $# -gt 0 ]; do
    case "$1" in
        --out) out=$2; shift 2 ;;
        --ctc-dir) ctc=$2; invocation="$invocation --ctc-dir DIR"; shift 2 ;;
        *) echo "unknown option $1" >&2; exit 2 ;;
    esac
done

corpus=testing/corpus/vocabulary
audio=testing/corpus/work/vocabulary-audio
rm -rf "$audio"
scripts/make-vocabulary-corpus.py "$audio"
swift build -c release --package-path packages/ReechoParakeet --product reecho-eval
tool=packages/ReechoParakeet/.build/release/reecho-eval

machine="$(sysctl -n machdep.cpu.brand_string), $(sysctl -n hw.ncpu) cores, $(($(sysctl -n hw.memsize) / 1073741824)) GB,"
machine="$machine macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(swift --version 2>/dev/null | head -1)"
set -- vocabulary --audio "$audio" --sentences "$corpus/sentences.tsv" --dictionary "$corpus/dictionary.json" \
    --held-out Karen,Moira,Rishi,Tessa --machine "$machine" --out "$out" \
    --note "Command: \`$invocation\`. Reecho commit $(git rev-parse --short HEAD), release build of \`reecho-eval\`, one pass, model already on disk."
while read -r note; do
    set -- "$@" --note "$note"
done < "$corpus/report-notes.txt"
if [ -n "$ctc" ]; then
    set -- "$@" --ctc-dir "$ctc" \
        --note "The CTC arm's model (FluidInference/parakeet-ctc-110m-coreml at accdafd8) was fetched by hand for this run; Reecho does not download or ship it (ADR 0007)."
fi
"$tool" "$@"
echo "report written to $out"
