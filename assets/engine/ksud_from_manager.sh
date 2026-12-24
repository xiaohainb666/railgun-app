#!/system/bin/sh
# Copy ksud from the installed ROOT manager's native library directory.
#
# Manager builds rename/lib-split their native libraries, so do not depend on
# a fixed filename such as librellrckzlc.so. Pick the largest *.so under
# <manager-apk-dir>/lib/arm64/ instead.
#
# Usage: ksud_from_manager.sh [manager-package] [output-path]

MGR="${1:-com.sukisu.nova}"
D="${D:-/data/local/tmp/ek99235}"
OUT="${2:-$D/ksud}"

APK="$(pm path "$MGR" 2>/dev/null | sed -n 's/^package://p' | head -1)"
if [ -z "$APK" ]; then
    echo "ERR manager $MGR is not installed"
    exit 1
fi
APK_DIR="$(dirname "$APK")"
echo "manager=$MGR apk=$APK"

LIB_DIR="$APK_DIR/lib/arm64"
if [ ! -d "$LIB_DIR" ]; then
    LIB_DIR="$APK_DIR/lib/arm64-v8a"
fi
if [ ! -d "$LIB_DIR" ]; then
    echo "ERR no native lib directory under $APK_DIR/lib/arm64"
    exit 1
fi

BEST=""
BEST_SIZE=0
for f in "$LIB_DIR"/*.so; do
    [ -f "$f" ] || continue
    SIZE="$(stat -c %s "$f" 2>/dev/null)"
    [ -n "$SIZE" ] || continue
    if [ "$SIZE" -gt "$BEST_SIZE" ]; then
        BEST="$f"
        BEST_SIZE="$SIZE"
    fi
done
if [ -z "$BEST" ]; then
    echo "ERR no .so files found in $LIB_DIR"
    exit 1
fi

OUT_DIR="$(dirname "$OUT")"
mkdir -p "$OUT_DIR" 2>/dev/null || true
TMP="$OUT.tmp.$$"
if ! cp -f "$BEST" "$TMP" 2>/dev/null || [ ! -s "$TMP" ]; then
    echo "ERR cannot copy $BEST"
    rm -f "$TMP"
    exit 1
fi
chmod 755 "$TMP" 2>/dev/null
if ! mv -f "$TMP" "$OUT" 2>/dev/null; then
    echo "ERR cannot write $OUT"
    rm -f "$TMP"
    exit 1
fi

echo "ksud=$OUT source=$BEST size=$BEST_SIZE"
