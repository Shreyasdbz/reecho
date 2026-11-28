#!/bin/sh
# Drives a running debug build of Reecho without a microphone: holds the pill
# in a phase, opens setup at a step, shows a health state. Local distributed
# notification only. Keys and values: Reecho/Interface/InterfaceDebug.swift.
#
#   debug-interface.sh pill=recording level=0.6
#   debug-interface.sh pill=live health=microphoneMissing
#   debug-interface.sh onboarding=model health=modelDownloading
set -eu
[ $# -gt 0 ] || { echo "usage: $0 key=value ..." >&2; exit 2; }
pairs=""
for pair in "$@"; do
    key=${pair%%=*}
    value=${pair#*=}
    pairs="$pairs\"$key\": \"$value\","
done
osascript -l JavaScript -e "
ObjC.import('Foundation');
$.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately(
    'app.reecho.mac.debug.interface', \$(), \$({ $pairs }), true);
" >/dev/null
