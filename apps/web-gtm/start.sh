#!/bin/sh
# Promotes staged release files to the Railway volume before serving the export.
set -eu

if [ -d release-seed ]; then
    if [ "${RAILWAY_VOLUME_MOUNT_PATH:-}" != "$PWD/out/downloads" ] || [ ! -d out/downloads ]; then
        echo "Release seed requires a Railway volume mounted at $PWD/out/downloads." >&2
        exit 1
    fi
    for asset in release-seed/*; do
        [ -f "$asset" ] || continue
        target="out/downloads/${asset##*/}"
        if [ -e "$target" ]; then
            cmp "$asset" "$target"
        else
            install -m 0644 "$asset" "$target.tmp"
            mv "$target.tmp" "$target"
        fi
    done
fi

exec serve out --listen "tcp://0.0.0.0:${PORT:-3000}"
