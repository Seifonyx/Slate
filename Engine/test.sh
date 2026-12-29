#!/bin/bash
# Builds and runs the autocorrect's tests, side by side. On this PC: wsl -d Ubuntu -- bash Engine/test.sh [-v]
cd "$(dirname "$0")" || exit 1
if ! command -v swiftc > /dev/null; then
    export LD_LIBRARY_PATH=$HOME/toolchains/compat PATH=$HOME/toolchains/swift-6.2-RELEASE-ubuntu24.04/usr/bin:$PATH
fi
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
swiftc -O -wmo -swift-version 5 -o "$OUT/tests" Sources/*.swift Tests/*.swift || { echo "engine checks: did not build -- FAIL"; exit 1; }
PARTS="fingers franko blind typos english typing swiping"
for p in $PARTS; do ("$OUT/tests" "$PWD" $p "$@" > "$OUT/$p.txt" 2>&1; echo $? > "$OUT/$p.exit") & done
wait
bad=0
for p in $PARTS; do cat "$OUT/$p.txt"; [ "$(cat "$OUT/$p.exit")" = 0 ] || bad=1; done
exit $bad
