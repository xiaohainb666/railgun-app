#!/system/bin/sh
# Read-only preflight that does not touch the kernel write path.
D=${D:-/data/local/tmp/ek99235}
RELEASE=${CVE99235_RELEASE:-$(uname -r)}

# railgun selects its profile by release; do not force $D/profile.txt here.
SYSMAP=${CVE99235_SYSTEMMAP:-$D/maps/$RELEASE.map}
if [ ! -f "$SYSMAP" ] && [ -f "$D/System.map" ]; then
    SYSMAP="$D/System.map"
    echo "warning: using untagged $SYSMAP; verify it matches $RELEASE"
fi

if [ ! -x "$D/railgun" ]; then
    echo "missing $D/railgun (copy the package into $D first)" >&2
    exit 1
fi
echo "uname=$(uname -r)"
echo "uid=$(id -u) context=$(cat /proc/self/attr/current 2>/dev/null)"
echo "uhid=$([ -e /dev/uhid ] && echo yes || echo no) uhid_mode=$(stat -c %a /dev/uhid 2>/dev/null)"
echo "tracefs=$([ -d /sys/kernel/tracing ] && echo yes || echo no)"
echo "kptr=$(cat /proc/sys/kernel/kptr_restrict 2>/dev/null)"
echo "enforce=$(cat /sys/fs/selinux/enforce 2>/dev/null)"
echo "kernelsu=$(grep -c '^kernelsu ' /proc/modules 2>/dev/null)"
echo "hooks_defend=$(grep -c '^hooks_defend ' /proc/modules 2>/dev/null) vr=$(grep -c '^vr ' /proc/modules 2>/dev/null)"
echo "per_cpu_raw=$(ls -l /sys/kernel/tracing/per_cpu/cpu0/trace_pipe_raw 2>&1)"
echo "profile=${CVE99235_PROFILE:-auto by uname -r ($RELEASE)}"
echo "system.map=$SYSMAP"
[ -f "$SYSMAP" ] || echo "warning: missing $SYSMAP (railgun preflight can run, but chain.sh needs it)"
echo "--- slide-only test (no writes) ---"
env CVE99235_MODE=leak "$D/railgun" auto 400 2>&1
