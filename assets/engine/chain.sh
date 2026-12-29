#!/system/bin/sh
# Runs inside the 99235 root window (uid 0, SELinux permissive, vendor gates
# cleared). The installed SukiSU Nova manager's own ksud performs late-load.
D=${D:-/data/local/tmp/ek99235}
MGR=${MGR:-com.sukisu.nova}
KMI=${KMI:-android16-6.12}
LOG=$D/chain.log
KS=$D/ksud

: > "$LOG" 2>/dev/null
exec >>"$LOG" 2>&1

say() { echo "$*"; }
RELEASE=${CVE99235_RELEASE:-$(uname -r)}
SYSMAP=${CVE99235_SYSTEMMAP:-$D/maps/$RELEASE.map}
if [ ! -f "$SYSMAP" ] && [ -f "$D/System.map" ]; then
    SYSMAP="$D/System.map"
    say "warning: using untagged $SYSMAP; verify it matches $RELEASE"
fi
say "=== chain $(date) uid=$(id -u 2>/dev/null) release=$RELEASE map=$SYSMAP ==="
say "enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
say "modules_before=$(grep -c '^kernelsu ' /proc/modules 2>/dev/null)"

# ksud is not bundled. Always resolve it from the installed manager's
# lib/arm64 directory; manager builds can rename the native library.
KSUD_HELPER="$D/ksud_from_manager.sh"
if [ ! -f "$KSUD_HELPER" ]; then
    say "ERR missing $KSUD_HELPER"
    echo fail > "$D/DONE"
    exit 11
fi
if ! sh "$KSUD_HELPER" "$MGR" "$KS"; then
    say "ERR no ksud from manager $MGR (install the manager, then retry after reboot)"
    echo fail > "$D/DONE"
    exit 11
fi
if [ ! -x "$KS" ]; then
    say "ERR ksud was not created at $KS"
    echo fail > "$D/DONE"
    exit 11
fi
say "ksud=$("$KS" --version 2>&1 | head -1)"

# ksud's manual loader (ksuinit) needs real symbol addresses.  On this user
# build kptr_restrict=2 hides them even from root, and writing the real
# kptr_restrict sysctl is denied.  ksud_bind() runs ksud in a private mount
# namespace with a synthetic /proc/kallsyms (System.map + this boot's slide)
# and a writable kptr_restrict dummy.
SLIDE=$(cat "$D/slide" 2>/dev/null | tr -d ' \r\n')
if [ -z "$SLIDE" ]; then
    SLIDE=$(grep '^auto slide=' "$D/run.log" 2>/dev/null | tail -1 | sed 's/.*=//' | tr -d ' \r\n')
fi
say "slide=$SLIDE"
if [ -z "$SLIDE" ] || [ ! -f "$SYSMAP" ] || [ ! -x "$D/ksud_bind" ]; then
    say "ERR missing slide/System.map/ksud_bind (release=$RELEASE map=$SYSMAP)"
    echo fail > "$D/DONE"
    exit 10
fi

loaded() { grep -q '^kernelsu ' /proc/modules 2>/dev/null; }

if loaded; then
    say "kernelsu already loaded"
else
    say "late-load start"
    "$D/ksud_bind" "$SYSMAP" "$SLIDE" "$D" "$D/ksud" \
        late-load --allow-shell --kmi "$KMI" --package-name "$MGR" &
    LP=$!
    i=0
    while [ $i -lt 120 ]; do
        loaded && break
        sleep 1
        i=$((i+1))
    done
    if ! loaded; then
        kill "$LP" 2>/dev/null
    fi
    wait "$LP" 2>/dev/null
    say "late-load wait=${i}s loaded=$(loaded && echo 1 || echo 0)"
fi

if ! loaded; then
    say "RESULT=FAIL module_not_loaded"
    echo fail > "$D/DONE"
    exit 12
fi

# SukiSU Nova v3.0.0 does not install /data/adb/ksu/bin/su.  Root is exposed
# via the module's su_compat (/system/bin/su) or `ksud debug su`; the chain's
# job is only to get kernelsu.ko live.  Do not wait for a fixed su path.
say "module_loaded=1"
say "enforce_after=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
say "RESULT=OK module_loaded=1"
echo ok > "$D/DONE"
exit 0
