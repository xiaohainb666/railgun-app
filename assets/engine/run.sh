#!/system/bin/sh
# Launch CVE-2026-99235 as the shell user (uid 2000).
# After the manager loads, the engine verifies KSU su, restores its original
# creds, closes the UHID fds and exits.  If that fails it stays in PARKING
# holding the UHID fake cred: DO NOT KILL IT then; reboot clears everything.
D=${D:-/data/local/tmp/ek99235}
MGR=${MGR:-com.sukisu.nova}
KMI=${KMI:-android16-6.12}
RELEASE=${CVE99235_RELEASE:-$(uname -r)}

# railgun selects its profile by release: explicit CVE99235_PROFILE, then
# $D/profiles/<release>.txt next to the binary, then the compiled-in 12.8/12.9
# fallback.  Do not force a single profile.txt here: that would break the
# other kernel build.  Select the matching System.map for ksud_bind the same
# way; CVE99235_SYSTEMMAP overrides the lookup.
SYSMAP=${CVE99235_SYSTEMMAP:-}
if [ -z "$SYSMAP" ]; then
    SYSMAP="$D/maps/$RELEASE.map"
fi
if [ ! -f "$SYSMAP" ] && [ -f "$D/System.map" ]; then
    SYSMAP="$D/System.map"
    echo "warning: using untagged $SYSMAP; verify it matches $RELEASE" >&2
fi
case "$SYSMAP" in
    /*) ;;
    *) SYSMAP="$(pwd)/$SYSMAP" ;;
esac
export CVE99235_SYSTEMMAP="$SYSMAP"

for f in railgun ksud_bind ksud_from_manager.sh chain.sh; do
    if [ ! -f "$D/$f" ]; then
        echo "missing $D/$f (copy the package into $D first)" >&2
        exit 1
    fi
done
if [ ! -f "$SYSMAP" ]; then
    echo "missing System.map for $RELEASE: expected $D/maps/$RELEASE.map (or set CVE99235_SYSTEMMAP)" >&2
    exit 1
fi
rm -f "$D/run.log" "$D/chain.log" "$D/DONE"
chmod 755 "$D/railgun" "$D/chain.sh" "$D/ksud_bind" 2>/dev/null
[ -f "$D/ksud" ] && chmod 755 "$D/ksud"

CMD="D=$D MGR=$MGR KMI=$KMI sh $D/chain.sh"
echo "profile: ${CVE99235_PROFILE:-auto by uname -r ($RELEASE)}"
echo "system.map: $SYSMAP"
echo "launching: CVE99235_MODE=chain ... railgun auto 400"
setsid env CVE99235_MODE=chain CVE99235_SLIDE_FILE="$D/slide" CVE99235_CMD="$CMD" \
    "$D/railgun" auto 400 > "$D/run.log" 2>&1 < /dev/null &
echo "pid=$!"
echo "logs: $D/run.log  $D/chain.log"
