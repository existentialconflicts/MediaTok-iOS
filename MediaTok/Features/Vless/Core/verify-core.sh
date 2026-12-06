#!/bin/bash
# Checks a built app that the VLESS core can not start the Go runtime unless the VPN is switched on:
#   1. MTXrayCore.framework is in Frameworks/ and exports the bridge;
#   2. no binary of the app (main executable, frameworks, extensions) has a load command for it;
#   3. no binary other than the core carries Go runtime or bridge symbols (nothing linked it statically).
# If all three hold, the only way the runtime gets into the process is MTVless's dlopen.
#
#   MediaTok/Features/Vless/Core/verify-core.sh bazel-bin/Telegram/Telegram.ipa
#   MediaTok/Features/Vless/Core/verify-core.sh path/to/Telegram.app

set -euo pipefail
export LC_ALL=C

input="${1:?usage: verify-core.sh <Telegram.ipa | Telegram.app>}"
if [ -d "$input" ]; then
    app="$input"
else
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    unzip -q "$input" -d "$tmp"
    app="$(find "$tmp/Payload" -maxdepth 1 -type d -name '*.app' | head -n 1)"
fi
core="$app/Frameworks/MTXrayCore.framework/MTXrayCore"
status=0
NM="$(xcrun -f nm)"
OTOOL="$(xcrun -f otool)"

if [ -f "$core" ]; then
    if { "$NM" -gUp "$core" 2>/dev/null || true; } | awk '$NF == "_mtxc_start" { found=1; exit } END { exit !found }'; then
        echo "ok: MTXrayCore.framework is bundled and exports the bridge"
    else
        echo "FAIL: MTXrayCore does not export _mtxc_start"; status=1
    fi
else
    echo "note: MTXrayCore.framework is not bundled (build-core.sh was not run); the VPN screen will say so"
fi

while IFS= read -r -d '' binary; do
    if [ "$binary" = "$core" ]; then
        continue
    fi
    if ! file -b "$binary" | grep -Fq 'Mach-O'; then
        continue
    fi
    if { "$OTOOL" -L "$binary" || true; } | grep -Fq 'MTXrayCore'; then
        echo "FAIL: $binary links MTXrayCore (the runtime would start at launch)"; status=1
    fi
    if { "$NM" -gUp "$binary" 2>/dev/null || true; } | awk '$NF == "_mtxc_start" || $NF == "_x_cgo_init" || $NF == "_runtime.sysmon" { found=1; exit } END { exit !found }'; then
        echo "FAIL: $binary contains Go runtime or bridge symbols"; status=1
    fi
done < <(find "$app" -type f \( -perm -u+x -o -name '*.dylib' \) \
    ! -name '*.png' ! -name '*.jpg' ! -name '*.jpeg' ! -name '*.plist' \
    ! -name '*.strings' ! -name '*.ttf' ! -name '*.otf' ! -name '*.car' \
    ! -name '*.nib' ! -name '*.json' ! -name '*.tgs' ! -name '*.webp' \
    ! -name '*.svg' ! -name '*.wav' ! -name '*.m4a' ! -name '*.mp3' \
    -print0)

if [ "$status" -eq 0 ]; then
    echo "ok: nothing links the core; the Go runtime starts only when the VPN is switched on"
fi
exit "$status"
