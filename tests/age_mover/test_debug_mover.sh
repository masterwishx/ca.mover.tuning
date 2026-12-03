#!/bin/bash
# shellcheck disable=SC2034 # CASE is read by lib.sh's check
# debug_mover reads the log folder and the skip file list as age_mover does, and runs nothing a setting holds. zip is a
# stand-in that keeps what it was given in $T/zipped
. "$(dirname "$0")/lib.sh"
if ! awk '$5 ~ "^/(boot|mnt|tmp)(/|$)" || $5 ~ "^/usr/local(/emhttp(/plugins)?)?$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_debug_mover.sh writes /boot, /mnt/user, /tmp and Unraid's plugin folder, and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
cat >"$T/bin/zip" <<EOF
#!/bin/bash
rm -rf "$T/zipped" && cp -a . "$T/zipped"
EOF
chmod 755 "$T/bin/zip"
CFG=/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg

CASE='loggingFolder = "/mnt/user/logs" and filelistv = "/mnt/user/skip.txt"'
mkdir -p "${CFG%/*}" /mnt/user/logs/ca.mover.tuning
cp "$PLUGIN/default.cfg" "$CFG"
sed -i 's|^loggingFolder=.*|loggingFolder = "/mnt/user/logs"|; s|^filelistv=.*|filelistv = "/mnt/user/skip.txt"|' "$CFG"
# shellcheck disable=SC2016 # the line holds the command as written
printf '\nnote="$(touch %s/ran)"\n' "$T" >>"$CFG"
echo 'a log line' >/mnt/user/logs/ca.mover.tuning/Mover_tuning_2026-12-03.log
echo '/mnt/user/sh/keep.txt' >/mnt/user/skip.txt
timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
check "the log folder's log is in the package" "a log line" \
    "$(cat "$T/zipped/PLUGIN/Logs/Mover_tuning_2026-12-03.log.txt" 2>&1)"
check "the skip file list's one line is in the package" 1 "$(grep -vc '^# Warning' "$T/zipped/PLUGIN/mover_ignore.txt" 2>&1)"
CASE='a command saved in a setting'
check "it does not run" no "$([ -e "$T/ran" ] && echo yes || echo no)"

CASE='filelistv = " /mnt/user/My Files/skip.txt ": one path, spaces inside it and around it, as age_mover reads it'
cp "$PLUGIN/default.cfg" "$CFG"
sed -i 's|^filelistv=.*|filelistv=" /mnt/user/My Files/skip.txt "|' "$CFG"
mkdir -p "/mnt/user/My Files"
echo '/mnt/user/sh/keep.txt' >"/mnt/user/My Files/skip.txt"
rm -rf "$T/zipped"
timeout 120 "$PLUGIN/debug_mover" >"$T/debug.out" 2>&1
check "the skip file list's one line is in the package" 1 "$(grep -vc '^# Warning' "$T/zipped/PLUGIN/mover_ignore.txt" 2>&1)"
check "no skip file reported missing" 0 "$(grep -c '^# Warning' "$T/zipped/PLUGIN/mover_ignore.txt" 2>&1)"

rm -rf /boot/config /boot/logs /mnt/user/logs /mnt/user/skip.txt "/mnt/user/My Files" /usr/local/emhttp/plugins/ca.mover.tuning/debug "$T/zipped" \
    "$T/bin/zip" "$T/ran"
finish
