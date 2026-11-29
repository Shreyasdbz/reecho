#!/bin/sh
# Runs all three shipped profiles on the same versioned audio and compares their transcripts and warm latency.
# Optional: --models DIR to use a separate verified weight cache. First use downloads about 2.1 GB.
set -eu
if [ "$#" -ne 0 ] && { [ "$#" -ne 2 ] || [ "$1" != "--models" ]; }; then
    echo "Usage: $0 [--models DIRECTORY]" >&2
    exit 2
fi
cd "$(dirname "$0")/.."
work=testing/corpus/work
mkdir -p "$work"
scripts/fetch-corpus.py
swift build -c release --package-path packages/ReechoParakeet --product reecho-eval
tool=packages/ReechoParakeet/.build/release/reecho-eval
for profile in balanced fast accurate; do
    "$tool" run --profile "$profile" --manifest testing/corpus/manifest.json --audio testing/corpus/audio \
        --passes 3 --out "$work/profile-$profile.json" "$@"
done
"$tool" report --manifest testing/corpus/manifest.json --run "$work/profile-balanced.json" \
    --compare "$work/profile-fast.json" --compare "$work/profile-accurate.json" \
    --machine "$(sysctl -n machdep.cpu.brand_string), macOS $(sw_vers -productVersion)" \
    --command "scripts/eval-speech-profiles.sh" --out "$work/speech-profiles.md" \
    --note "Three passes per profile. All use the app's model factory and the same audio preprocessing and formatter. Insertion and microphone capture are separate checks."
echo "Comparison written to $work/speech-profiles.md"
