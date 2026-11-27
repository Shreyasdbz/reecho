#!/usr/bin/env bash
# Runs one cell of the insertion matrix against a debug build of Reecho that
# is already running: asks it to insert a sample text into whatever has focus
# and prints the outcome it logged, plus whether the pasteboard still holds
# what was on it before.
# Usage: testing/insertion-matrix/insert.sh <plain|unicode|multiline> [auto|accessibility|pasteboard|keyEvents] [delay-seconds]
set -euo pipefail

sample=${1:?sample: plain, unicode or multiline}
strategy=${2:-auto}
delay=${3:-0}
sentinel="pasteboard-before-$RANDOM"

printf '%s' "$sentinel" | pbcopy
start=$(date '+%Y-%m-%d %H:%M:%S')

osascript -l JavaScript - "$sample" "$strategy" "$delay" <<'JS' >/dev/null
ObjC.import('Foundation')
function run(argv) {
    const info = { sample: argv[0], delay: argv[2] }
    if (argv[1] !== 'auto') { info.strategy = argv[1] }
    $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately(
        'app.reecho.mac.debug.insert', $(), $(info), true)
}
JS

# The slowest outcome is a chain in which every strategy waits out its timeout.
sleep "$(awk "BEGIN { print $delay + 4 }")"
outcome=$(log show --info --start "$start" --predicate 'subsystem == "app.reecho.mac" && category == "insertion"' \
    --style compact 2>/dev/null | grep -v '^Timestamp' | tail -n 1 | sed 's/^.*\] //')
echo "${outcome:-no outcome logged (is a debug build of Reecho running?)}"
if [ "$(pbpaste)" = "$sentinel" ]; then echo "pasteboard: restored"; else echo "pasteboard: CHANGED"; fi
