#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The per-share Move: the real share_mover on share sh, with Unraid's config files as each case writes them under /boot and
# /var/local/emhttp, lib.sh's move stand-in and an mdcmd stand-in. SM=<file> runs another copy of share_mover, WS=<file> another
# with_scripts, with the age_mover beside it.
. "$(dirname "$0")/lib.sh"
SM=$(realpath "${SM:-$PLUGIN/share_mover}") # run starts it from $T/cwd
WS=$(realpath "${WS:-$PLUGIN/with_scripts}")
CFG=/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
# the cases write under /boot, /var/local and /usr/local, /var/run/mover.pid and /etc/unraid-version: a mount at one (Unraid's
# flash drive) refuses
if ! awk '$5 ~ "^/(boot|var/local|usr/local)(/|$)" || $5 ~ "^/(var|usr|(var/)?run(/mover\\.pid)?|etc(/unraid-version)?)$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_share_mover.sh writes Unraid's paths and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
mkdir -p /usr/local/sbin
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
chmod 755 /usr/local/sbin/mdcmd
# age_mover forgetrecord, which share_mover runs before a move, reads it
echo 'version="7.2.0"' >/etc/unraid-version

# share <case> <shareUseCache> [key value]...: share sh on pool cache, two pools, and the shipped plugin defaults with these keys
# changed; the value - removes the key
share() {
    CASE=$1
    local use=$2
    shift 2
    rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /var/run/mover.pid "$T/mdcmd.calls"
    mkdir -p /mnt/cache /mnt/user0 /mnt/disk1 /boot/config/plugins/ca.mover.tuning /boot/config/shares /boot/config/pools /var/local/emhttp
    printf '%s\n' 'shareCacheEnabled="yes"' 'shareMoverLogging="yes"' >/boot/config/share.cfg
    printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg
    printf '%s\n' "shareUseCache=\"$use\"" 'shareCachePool="cache"' >/boot/config/shares/sh.cfg
    : >/boot/config/pools/cache.cfg
    : >/boot/config/pools/fast.cfg
    printf '%s\n' 'md_write_method="auto"' >/var/local/emhttp/var.ini
    cp "$PLUGIN/default.cfg" "$CFG"
    while [ $# -ge 2 ]; do
        grep -q "^$1=" "$CFG" || { echo "share: $1 is not in default.cfg" >&2; exit 2; }
        if [ "$2" = - ]; then sed -i "/^$1=/d" "$CFG"; else sed -i "s|^$1=.*|$1=\"$2\"|" "$CFG"; fi
        shift 2
    done
}

# bg <argv0> <command>...: the command in the background under that name, once it has replaced the forked test script, whose
# path holds "mover" too
bg() {
    local a0
    (exec -a "$1" "${@:2}") &
    for _ in {1..100}; do
        read -r -d '' a0 <"/proc/$!/cmdline"
        [ "$a0" = "$1" ] && return
        sleep 0.05
    done
    echo "bg: $1 did not start" >&2
    exit 2
}

# run <exit status> [stderr]: share_mover sh (or $NAME), through with_scripts when WRAP is set, as mover.php starts it; its output
# without mvlogger's date as the log; stderr must be exactly the given text, nothing by default
run() {
    local rc cmd=(bash "$SM")
    # with_scripts gets share_mover's path, as mover.php gives it
    [ -z "${WRAP:-}" ] || cmd=(bash "$WS" "$SM")
    (cd "$T/cwd" && "${cmd[@]}" "${NAME:-sh}") >"$T/out" 2>"$T/err"
    rc=$?
    sed -E 's/^[A-Z][a-z]{2} [ 0-9][0-9] [0-9:]{8} Share mover: //' "$T/out" >"$MOVER_LOG"
    check "$([ -n "${WRAP:-}" ] && echo with_scripts || echo share_mover) exited $1" "$1" "$rc"
    check "stderr held $([ -n "${2:-}" ] && echo only the expected text || echo nothing)" "${2:-}" "$(cat "$T/err")"
}
mdcmd_calls() { check "mdcmd calls: ${*:-none}" "$( (($#)) && printf 'mdcmd %s\n' "$@")" "$(cat "$T/mdcmd.calls" 2>/dev/null)"; }
# move_hook <command>: Unraid's move runs the command first, until move_unhook
move_hook() {
    mv /usr/libexec/unraid/move "$T/move.real"
    cat >/usr/libexec/unraid/move <<EOF
#!/bin/bash
$1
exec "$T/move.real" "\$@"
EOF
    chmod 755 /usr/libexec/unraid/move
}
move_unhook() { mv "$T/move.real" /usr/libexec/unraid/move; }

share 'a yes share in test mode, its version line spaced' yes testmode yes version 2026.01.02
sed -i 's/^version=.*/ version = "2026.01.02"/' "$CFG"
mk cache sh/d/a.txt
run 0
log_has 'Running in Test Mode: find "/mnt/cache/sh" -type f -depth'
log_has '/mnt/cache/sh/d/a.txt'
check 'the title line' '***************************************************** Mover Tuning Plugin version 2026.01.02 ****************************************************' \
    "$(grep -F 'Plugin version' "$MOVER_LOG")"
check 'the last line' '****************************************************************** WE ARE DONE ! ****************************************************************' \
    "$(tail -n 1 "$MOVER_LOG")"
cache_is sh sh/d sh/d/a.txt
array_is
mdcmd_calls

share 'a yes share' yes
mk cache sh/d/a.txt sh/b.txt
run 0
log_has 'Complete Mover Command: find "/mnt/cache/sh" -type f -depth | /usr/libexec/unraid/move -d 1'
log_count 2 'Success'
cache_is sh sh/d
array_is sh sh/b.txt sh/d sh/d/a.txt
mdcmd_calls

share 'no move at /usr/libexec/unraid, so the one in PATH' yes
mk cache sh/a.txt
mv /usr/libexec/unraid/move "$T/move.aside"
cp "$T/move.aside" "$T/bin/move"
run 0
mv "$T/move.aside" /usr/libexec/unraid/move
rm "$T/bin/move"
log_has "Complete Mover Command: find \"/mnt/cache/sh\" -type f -depth | $T/bin/move -d 1"
array_is sh sh/a.txt

# a move that fails: the run puts the write method back, then exits with move's status
share 'turbo on, move fails' yes enableTurbo yes
mk cache sh/a.txt
move_hook 'cat >/dev/null; exit 3'
run 3
move_unhook
log_has 'Move command failed: find exited 0, move exited 3'
mdcmd_calls 'set md_write_method 1' 'set md_write_method auto'
cache_is sh sh/a.txt

share 'no move anywhere' yes
mk cache sh/a.txt
mv /usr/libexec/unraid/move "$T/move.aside"
# shellcheck disable=SC2016 # the text of share_mover's move line
run 127 "$SM: line $(grep -nF '"$MOVE" -d' "$SM" | cut -d: -f1): : command not found"
mv "$T/move.aside" /usr/libexec/unraid/move
log_has 'move exited 127'
cache_is sh sh/a.txt

# find fails, as when a folder goes during the walk: the run exits with find's status, or move's when move fails too
mkdir -p "$T/wrap"
cat >"$T/wrap/find" <<'EOF'
#!/bin/bash
/usr/bin/find "$@"
exit 1
EOF
chmod 755 "$T/wrap/find"
for movetoo in no yes; do
    share "find fails$([ "$movetoo" = no ] || echo ', and move too')" yes
    mk cache sh/a.txt
    if [ "$movetoo" = no ]; then
        PATH=$T/wrap:$PATH run 1
        log_has 'Move command failed: find exited 1, move exited 0'
        array_is sh sh/a.txt
    else
        move_hook 'cat >/dev/null; exit 3'
        PATH=$T/wrap:$PATH run 3
        move_unhook
        log_has 'Move command failed: find exited 1, move exited 3'
        cache_is sh sh/a.txt
    fi
done
rm -rf "$T/wrap"

# /mnt/other is no array disk or pool, as Unassigned Devices' mounts: a folder there that only shares the name stays.
# disk10 is an array disk too
share 'a prefer share' prefer
mk disk1 sh/c.txt
mk disk2 sh/d.txt
mk disk10 sh/e.txt
mk user0 sh/u.txt
mk other sh/o.txt
run 0
log_has 'Complete Mover Command: find "/mnt/disk1/sh" "/mnt/disk2/sh" "/mnt/disk10/sh" -type f -depth | /usr/libexec/unraid/move -d 1'
cache_is sh sh/c.txt sh/d.txt sh/e.txt
holds disk1 sh
holds disk2 sh
holds disk10 sh
rm -rf /mnt/disk10
array_is sh sh/u.txt
holds other sh sh/o.txt

share 'a prefer share, from a second pool' prefer
: >/boot/config/pools/other.cfg
echo 'shareCachePool2="other"' >>/boot/config/shares/sh.cfg
mk other sh/o.txt
run 0
log_has 'Complete Mover Command: find "/mnt/other/sh" -type f -depth | /usr/libexec/unraid/move -d 1'
cache_is sh sh/o.txt
holds other sh

# find given no folder lists the one it runs in: the run must not reach it
share 'a prefer share, no array disk or other pool holds its folder' prefer enableTurbo yes
mk cache sh/a.txt
mkdir -p /mnt/user0/sh
touch "$T/cwd/stray.txt"
run 0
log_has 'No array disk or other pool holds a folder of the share: nothing to move'
log_lacks 'Complete Mover Command'
mdcmd_calls
cache_is sh sh/a.txt
check 'the folder the run starts in keeps its file' stray.txt "$(ls "$T/cwd")"
rm -f "$T/cwd/stray.txt"

for wm in 'auto Auto (read/modify/write)' '1 Turbo writes (Reconstruct)' '0 Read/modify/write'; do
    share "turbo on, md_write_method ${wm%% *}" yes enableTurbo yes
    printf 'md_write_method="%s"\n' "${wm%% *}" >/var/local/emhttp/var.ini
    mk cache sh/a.txt
    run 0
    log_has 'Forcing turbo write on'
    log_has "Restoring original turbo write mode ${wm#* }"
    mdcmd_calls 'set md_write_method 1' "set md_write_method ${wm%% *}"
    array_is sh sh/a.txt
done

share 'turbo on in test mode' yes enableTurbo yes testmode yes
mk cache sh/a.txt
run 0
log_has 'TEST MODE: Would force turbo write on'
log_has 'TEST MODE: Would restore original turbo write mode Auto (read/modify/write)'
log_lacks 'Forcing turbo write on'
log_lacks 'Restoring original turbo write mode'
mdcmd_calls
cache_is sh sh/a.txt

share 'turbo on, var.ini gives no write method' yes enableTurbo yes
: >/var/local/emhttp/var.ini
mk cache sh/a.txt
run 0
log_has 'Not forcing turbo write on: /var/local/emhttp/var.ini gives no write method (0, 1 or auto) to set back after'
log_lacks 'Restoring original turbo write mode'
mdcmd_calls
array_is sh sh/a.txt

# a save in Settings during the moves changes var.ini's write method: that one is set back, or the one read before
# when var.ini then gives none
for now in '0 Read/modify/write' ' Auto (read/modify/write)'; do
    share "turbo on, var.ini gives \"${now%% *}\" during the moves" yes enableTurbo yes
    mk cache sh/a.txt
    move_hook "echo 'md_write_method=\"${now%% *}\"' >/var/local/emhttp/var.ini"
    run 0
    move_unhook
    w=${now%% *}
    mdcmd_calls 'set md_write_method 1' "set md_write_method ${w:-auto}"
    log_count 1 "Restoring original turbo write mode ${now#* }"
    array_is sh sh/a.txt
done

# a stop of the run during the moves: it ends once the move does, and sets the write method back before its pid file goes.
# A second stop, at the read of var.ini for that, waits for it
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
w=\$(cat /var/run/mover.pid 2>/dev/null)
echo "mdcmd \$*\${w:+ (pid file there)}" >>$T/mdcmd.calls
EOF
mkdir -p "$T/wrap"
cat >"$T/wrap/grep" <<EOF
#!/bin/bash
if [ "\$2" = '^md_write_method=' ] && [ -e $T/stop2 ]; then rm -f $T/stop2; kill -TERM "\$(cat /var/run/mover.pid)"; fi
exec /usr/bin/grep "\$@"
EOF
chmod 755 "$T/wrap/grep"
for stops in one two; do
    share "turbo on, $stops stops during the moves" yes enableTurbo yes
    mk cache sh/a.txt
    # shellcheck disable=SC2016 # the hook expands it
    move_hook "$([ "$stops" = one ] || echo "touch $T/stop2;")"' kill -TERM "$(cat /var/run/mover.pid)"'
    PATH=$T/wrap:$PATH run 143
    move_unhook
    check 'the second stop came' '' "$(ls "$T/stop2" 2>/dev/null)"
    mdcmd_calls 'set md_write_method 1 (pid file there)' 'set md_write_method auto (pid file there)'
    log_count 1 'Restoring original turbo write mode Auto (read/modify/write)'
    check 'the run removed its pid file' '' "$(ls /var/run/mover.pid 2>/dev/null)"
    array_is sh sh/a.txt
done
rm -rf "$T/wrap"
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF

# the plugin's stop signals mdcmd before the run, so mdcmd can end before it sets the write method back (143 here): the
# run keeps its EXIT trap and tries again as it ends
share 'turbo on, mdcmd fails as the run puts the write method back' yes enableTurbo yes
mk cache sh/a.txt
touch "$T/fail_once"
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
[ "\$3" != auto ] || [ ! -e $T/fail_once ] || { rm -f $T/fail_once; exit 143; }
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
run 0
mdcmd_calls 'set md_write_method 1' 'set md_write_method auto'
log_count 1 'Could not restore original turbo write mode Auto (read/modify/write): mdcmd exited 143'
log_count 2 'Restoring original turbo write mode Auto (read/modify/write)'
array_is sh sh/a.txt

# a stop during the moves, and mdcmd fails to put the write method back: the EXIT trap tries once, before the pid file goes
share 'turbo on, a stop during the moves, mdcmd fails to put the write method back' yes enableTurbo yes
mk cache sh/a.txt
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
w=\$(cat /var/run/mover.pid 2>/dev/null)
echo "mdcmd \$*\${w:+ (pid file there)}" >>$T/mdcmd.calls
[ "\$3" != auto ]
EOF
# shellcheck disable=SC2016 # the hook expands it
move_hook 'kill -TERM "$(cat /var/run/mover.pid)"'
run 143
move_unhook
mdcmd_calls 'set md_write_method 1 (pid file there)' 'set md_write_method auto (pid file there)'
log_count 1 'Could not restore original turbo write mode Auto (read/modify/write): mdcmd exited 1'
check 'the run removed its pid file' '' "$(ls /var/run/mover.pid 2>/dev/null)"
array_is sh sh/a.txt

share 'turbo on, mdcmd fails to force it' yes enableTurbo yes
mk cache sh/a.txt
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
[ "\$3" != 1 ] || exit 1
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
run 0
mdcmd_calls 'set md_write_method auto'
log_count 1 'Could not force turbo write on: mdcmd exited 1'
log_count 1 'Restoring original turbo write mode Auto (read/modify/write)'
array_is sh sh/a.txt
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF

# a share name with shell in it is a name: the run moves its files and runs nothing
share 'a share name that holds a command' yes
# shellcheck disable=SC2016 # the name holds shell text on purpose
n='a $(touch ran)'
mv /boot/config/shares/sh.cfg "/boot/config/shares/$n.cfg"
mk cache "$n/b.txt"
NAME=$n run 0
log_has "Complete Mover Command: find \"/mnt/cache/$n\" -type f -depth | /usr/libexec/unraid/move -d 1"
check 'the name ran nothing' no "$([ -e "$T/cwd/ran" ] && echo yes || echo no)"
array_is "$n" "$n/b.txt"

share 'no enableTurbo or testmode in the plugin config' yes enableTurbo - testmode -
mk cache sh/a.txt
run 0
log_has 'No Turbo Mode argument provided, defaulting to no'
log_has 'No Test Mode argument provided, defaulting to yes'
log_has 'Running in Test Mode'
check 'enableTurbo="no" was written to the plugin config, testmode was not' 'enableTurbo="no"' "$(grep -E '^(enableTurbo|testmode)=' "$CFG")"
cache_is sh sh/a.txt

share 'another mover runs' yes
mk cache sh/a.txt
bg mover sleep 30
echo $! >/var/run/mover.pid
run 1
kill $! 2>/dev/null
wait $! 2>/dev/null
log_has 'already running'
log_lacks 'Processing sh share'
cache_is sh sh/a.txt

# in Test Mode: in a real run, forgetrecord's own check stops it first
share 'another mover runs and the log cannot be written, as on a full /var/log: a run in Test Mode still stops, leaving the pid file' yes testmode yes
mk cache sh/a.txt
bg mover sleep 30
echo $! >/var/run/mover.pid
(cd "$T/cwd" && bash "$SM" sh) >/dev/full 2>/dev/null
rc=$?
check 'share_mover exited 1' 1 "$rc"
check 'the pid file names the other mover' "$!" "$(cat /var/run/mover.pid 2>&1)"
kill $! 2>/dev/null
wait $! 2>/dev/null
cache_is sh sh/a.txt

share 'the pid file holds the running mover with spaces, then a second line' yes
mk cache sh/a.txt
bg mover sleep 30
printf ' %s \n99999999\n' $! >/var/run/mover.pid
run 1
kill $! 2>/dev/null
wait $! 2>/dev/null
log_has 'already running'
cache_is sh sh/a.txt

share 'the pid file names a process that is no mover' yes
mk cache sh/a.txt
bg sleep sleep 30
echo $! >/var/run/mover.pid
run 0
kill $! 2>/dev/null
wait $! 2>/dev/null
log_lacks 'already running'
array_is sh sh/a.txt

share 'an empty pid file' yes
mk cache sh/a.txt
: >/var/run/mover.pid
run 0
log_lacks 'already running'
array_is sh sh/a.txt

share 'no share.cfg' yes
rm /boot/config/share.cfg
mk cache sh/a.txt
run 2
check 'nothing was logged' '' "$(cat "$MOVER_LOG")"
cache_is sh sh/a.txt

share 'no plugin config' yes
rm "$CFG"
mk cache sh/a.txt
run 3
log_has "Fatal error: $CFG does not exist, check this."
log_lacks 'Plugin version'
cache_is sh sh/a.txt

share 'a plugin config that cannot be read' yes
# a failing flash drive: the config opens and its read fails (EIO)
ln -sfn /proc/self/mem "$CFG"
mk cache sh/a.txt
run 3
log_has "Fatal error: $CFG cannot be read, so nothing is moved."
log_lacks 'defaulting'
cache_is sh sh/a.txt
check 'no pid file' '' "$(cat /var/run/mover.pid 2>/dev/null)"

share 'a plugin config of NUL bytes, as a crash during a write can leave' yes
rm -f "$CFG" && head -c 4096 /dev/zero >"$CFG"
mk cache sh/a.txt
run 3
log_has "Fatal error: $CFG holds no settings, so nothing is moved."
log_lacks 'defaulting'
cache_is sh sh/a.txt
check 'the config left as it was' '4096 0' "$(wc -c <"$CFG") $(tr -d '\000' <"$CFG" | wc -c)"

share 'turbo on, saved with spaces around the =' yes
sed -i 's|^enableTurbo=.*|enableTurbo = "yes"|' "$CFG"
cp "$CFG" "$T/cfg.before"
mk cache sh/a.txt
run 0
mdcmd_calls 'set md_write_method 1' 'set md_write_method auto'
check 'the plugin config is as it was' "$(cat "$T/cfg.before")" "$(cat "$CFG")"
array_is sh sh/a.txt

for pools in 1 0; do
    share "$pools pool config(s), and no /mnt/user0 mount" yes
    rm /boot/config/pools/fast.cfg
    [ "$pools" = 1 ] || rm -r /boot/config/pools
    mk cache sh/a.txt
    run 5
    log_has 'Fatal error: cache not present, or only cache present, and less than 2 pools set up.'
    cache_is sh sh/a.txt
done

# with_scripts, as mover.php starts the per-share Move, the forced move and Move Now without the filters: age_mover
# forgetrecord, which share_mover runs once it has read its Test Mode and with_scripts before Unraid's mover, on the sync
# record at age_mover's own paths
RECORD=$(sed -n 's/^SYNC_RECORD="\(.*\)"$/\1/p' "${WS%/*}/age_mover")
FLASH=$(sed -n 's/^SYNC_RECORD_FLASH="\(.*\)"$/\1/p' "${WS%/*}/age_mover")
UNTRUSTED=$(sed -n 's/^SYNC_RECORD_UNTRUSTED="\(.*\)"$/\1/p' "${WS%/*}/age_mover")
STOPFILE=$(sed -n 's/^SOFTSTOPFILE="\(.*\)"$/\1/p' "${WS%/*}/age_mover")
[ -n "$RECORD" ] && [ -n "$FLASH" ] && [ -n "$UNTRUSTED" ] && [ -n "$STOPFILE" ] ||
    { echo "test_share_mover.sh: no SYNC_RECORD, SYNC_RECORD_FLASH, SYNC_RECORD_UNTRUSTED or SOFTSTOPFILE read from ${WS%/*}/age_mover" >&2; exit 2; }
cat >"$T/bin/logger" <<EOF
#!/bin/bash
printf '%s\n' "\${@: -1}" >>"$T/syslog"
EOF
mkdir -p "$T/stuck" "$T/scripts"
for s in before after; do printf '#!/bin/bash\necho %s >>%q\n' "$s" "$T/scripts/ran" >"$T/scripts/$s"; done
# a Before script that sets Test Mode to $TO, as Apply on the settings page while it runs
# shellcheck disable=SC2016 # the script expands its own $TO
printf '#!/bin/bash\necho before >>%q\nsed -i "s/^testmode=.*/testmode=\\"$TO\\"/" %q\n' "$T/scripts/ran" "$CFG" >"$T/scripts/toggle"
# a Before script that moves keep.txt's copy off the array, as an archiving script might
printf '#!/bin/bash\necho before >>%q\nmv /mnt/user0/sh/keep.txt %q\n' "$T/scripts/ran" "$T/archived.txt" >"$T/scripts/takecopy"
chmod 755 "$T/bin/logger" "$T/scripts/before" "$T/scripts/after" "$T/scripts/toggle" "$T/scripts/takecopy"
export MT_BEFORE_SCRIPT=$T/scripts/before MT_AFTER_SCRIPT=$T/scripts/after
# stuck <path>: an rm that removes the other operands and fails on that one, as on a flash drive gone read-only, for
# PATH=$T/stuck:$PATH
stuck() {
    # shellcheck disable=SC2016 # the stand-in expands its own $a, $hit and $@
    printf '#!/bin/bash\nargs=() hit=0\nfor a; do if [ "$a" = %q ]; then hit=1; else args+=("$a"); fi; done\n%q "${args[@]}" || exit\nexit $hit\n' \
        "$1" "$(command -v rm)" >"$T/stuck/rm"
    chmod 755 "$T/stuck/rm"
}
# no_mktemp: a mktemp that fails, as in a full /tmp, for PATH=$T/stuck:$PATH: syncRecordMerge cannot apply the changes
no_mktemp() { printf '#!/bin/sh\nexit 1\n' >"$T/stuck/mktemp" && chmod 755 "$T/stuck/mktemp"; }
# second_move: a mktemp, for PATH=$T/stuck:$PATH, whose first call (in forgetrecord's merge) starts a second forgetrecord,
# as a second click would, then puts a mover's pid in the pid file, as a move starting just then would
second_move() {
    cat >"$T/stuck/mktemp" <<EOF
#!/bin/bash
if [ ! -e "$T/second" ]; then
    : >"$T/second"
    "${WS%/*}/age_mover" forgetrecord >/dev/null 2>&1
    echo \$? >"$T/second"
    (exec -a mover sleep 30) >/dev/null 2>&1 &
    echo \$! >/var/run/mover.pid
fi
exec $(command -v mktemp) "\$@"
EOF
    chmod 755 "$T/stuck/mktemp"
}
# soft_stop: a mktemp, for PATH=$T/stuck:$PATH, whose first call (in forgetrecord's merge) asks for a soft stop, as the
# page's Soft Stop does while forgetrecord holds the pid file
soft_stop() {
    cat >"$T/stuck/mktemp" <<EOF
#!/bin/bash
[ -e "$T/second" ] || "${WS%/*}/age_mover" softstop >"$T/second" 2>&1
exec $(command -v mktemp) "\$@"
EOF
    chmod 755 "$T/stuck/mktemp"
}
# wrapped <case> [key value]...: share, with no sync record, syslog line, notice, script run, stand-in or soft stop
wrapped() {
    share "$@"
    rm -rf "${RECORD%/*}" "${FLASH%/*}" "$UNTRUSTED" "$T/syslog" "$NOTIFY_LOG" "$T/scripts/ran" "$T"/stuck/* "$T/second" "$T/seen" \
        "$T/archived.txt" "$STOPFILE"
}
# lost <case> [key value]...: wrapped, then on share sh: keep.txt synchronized, d.txt synchronized and then deleted from
# the pool, x.txt's copy on the array lost since its sync. The record holds keep.txt's and d.txt's lines and one of a
# storage that is not there, its changes x.txt's, and its copy on the flash drive all four
lost() {
    wrapped "$@"
    mk cache sh/keep.txt sh/d.txt sh/x.txt
    mkdir -p /mnt/user0/sh "${FLASH%/*}" && mkdir -m 700 "${RECORD%/*}"
    cp -a /mnt/cache/sh/keep.txt /mnt/cache/sh/d.txt /mnt/user0/sh/
    rm /mnt/cache/sh/d.txt
    {
        for f in keep d; do printf '%s|user0/sh/%s.txt\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/user0/sh/$f.txt")" "$f"; done
        echo '1|1.000000000|1.000000000|nopool/sh/z.txt'
        # the share's own line, as a run before this one wrote it
        printf 'cache|%s||user0/sh\n' "$(stat -c %.9W /mnt/cache/sh)"
    } >"$RECORD"
    printf '+%s|user0/sh/x.txt\n' "$(stat -c '%s|%.9Y|%.9Z' /mnt/cache/sh/x.txt)" >"$RECORD.changes"
    { cat "$RECORD"; sed 's/^+//' "$RECORD.changes"; } | gzip >"$FLASH"
}
# next_run: the next Mover Tuning run's prune of share sh, with the record it loads (after a restart, the flash drive's copy)
next_run() {
    local SYNC_RECORD=$RECORD SYNC_RECORD_FLASH=$FLASH SYNC_RECORD_UNTRUSTED=$UNTRUSTED
    fresh synchronizeCache yes
    syncRecordLoad >/dev/null
    PRUNE_SHARES='cache|user0|sh'
    : | list
    run_moves
}
# keys <what> <file> [key]...: the record (or its copy on the flash drive, a .gz) holds exactly these keys of files
keys() {
    check "$1 holds ${*:3}" "$(printf '%s\n' "${@:3}")" \
        "$( { if [[ "$2" == *.gz ]]; then gzip -dc -- "$2"; else cat -- "$2"; fi; } 2>&1 | sed -E 's/^([^|]*[|]){3}//' | grep '/.*/' | LC_ALL=C sort)"
}
syslog_is() { check "syslog: ${*:-nothing}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$T/syslog" 2>/dev/null)"; }
scripts_ran() { check "scripts run: ${*:-none}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$T/scripts/ran" 2>/dev/null)"; }
there() { check "$1 is there" yes "$([ -e "$1" ] && echo yes || echo no)"; }
gone() { check "$1 is gone" no "$([ -e "$1" ] && echo yes || echo no)"; }
SCRIPTS_LOG=("Launching before script: $MT_BEFORE_SCRIPT" 'Before script finished with result: OK'
    "Launching after script: $MT_AFTER_SCRIPT" 'After script finished with result: OK')
NOT_STARTED='The move did not start: it cannot remove %s, and with that file a later Mover Tuning run could remove a file the move puts on the secondary storage. Remove it, then start the move again.'
ALL=(nopool/sh/z.txt user0/sh/d.txt user0/sh/keep.txt user0/sh/x.txt)
KEPT=(nopool/sh/z.txt user0/sh/d.txt user0/sh/keep.txt)

lost 'with_scripts: the record drops only x.txt, whose copy was lost, so the next run keeps the x.txt the per-share Move puts there and still removes the copy of the deleted d.txt' yes
WRAP=1 run 0
keys 'the record' "$RECORD" "${KEPT[@]}"
gone "$RECORD.changes"
keys "the record's copy on the flash drive" "$FLASH" "${KEPT[@]}"
cache_is sh sh/keep.txt
array_is sh sh/d.txt sh/keep.txt sh/x.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]}"
notices ''
next_run
array_is sh sh/keep.txt sh/x.txt
counter STALEREMOVED 1

lost 'with_scripts keeps the key of a copy stat cannot read, which syslog names, and of a copy that is a link leading nowhere' yes
ln -s gl /mnt/user0/sh/gl
ln -s /mnt/cache/sh/nowhere /mnt/user0/sh/dl.txt
printf '1|1.000000000|1.000000000|user0/sh/%s\n' gl/f.txt dl.txt >>"$RECORD"
{ cat "$RECORD"; sed 's/^+//' "$RECORD.changes"; } | gzip >"$FLASH"
WRAP=1 run 0
keys 'the record' "$RECORD" nopool/sh/z.txt user0/sh/d.txt user0/sh/dl.txt user0/sh/gl/f.txt user0/sh/keep.txt
keys "the record's copy on the flash drive" "$FLASH" nopool/sh/z.txt user0/sh/d.txt user0/sh/dl.txt user0/sh/gl/f.txt user0/sh/keep.txt
# coreutils 9 says "cannot statx"
check 'syslog names the copy stat cannot read' 1 "$(grep -c "^Mover Tuning: the sync record keeps \"/mnt/user0/sh/gl/f.txt\", as it cannot be checked: stat: cannot stat.* '/mnt/user0/sh/gl/f.txt': Too many levels of symbolic links$" "$T/syslog" 2>&1)"
check 'syslog has that line and the scripts' 5 "$(wc -l <"$T/syslog" 2>&1)"
scripts_ran before after

lost 'with_scripts after a restart: the record comes back from its copy on the flash drive, without x.txt' yes
rm -rf "${RECORD%/*}"
WRAP=1 run 0
keys 'the record' "$RECORD" "${KEPT[@]}"
keys "the record's copy on the flash drive" "$FLASH" "${KEPT[@]}"
array_is sh sh/d.txt sh/keep.txt sh/x.txt

wrapped 'with_scripts, no recorded copy missing: the record and its copy on the flash drive stay as they were' yes
mk cache sh/a.txt
mkdir -p /mnt/user0/sh "${FLASH%/*}" && mkdir -m 700 "${RECORD%/*}"
cp -a /mnt/cache/sh/a.txt /mnt/user0/sh/a.txt
printf '%s|user0/sh/a.txt\n' "$(stat -c '%s|%.9Y|%.9Z' /mnt/user0/sh/a.txt)" >"$RECORD"
gzip -c "$RECORD" >"$FLASH"
touch -d @1000000000 "$RECORD" "$FLASH"
was=$(stat -c '%n %Y %s' "$RECORD" "$FLASH")
WRAP=1 run 0
check 'the record and its copy on the flash drive keep their dates and sizes' "$was" "$(stat -c '%n %Y %s' "$RECORD" "$FLASH" 2>&1)"
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt
cache_is sh sh/a.txt
array_is sh sh/a.txt
scripts_ran before after

wrapped 'with_scripts, no sync record: the per-share Move runs as before' yes
mk cache sh/a.txt
WRAP=1 run 0
array_is sh sh/a.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]}"
notices ''

# testmode -: no testmode in the plugin config, which share_mover reads as yes
for mode in yes -; do
    lost "with_scripts in Test Mode (testmode $mode): the per-share Move lists its files and leaves the record and its copy on the flash drive as they were" yes testmode "$mode"
    WRAP=1 run 0
    keys 'the record' "$RECORD" "${KEPT[@]}"
    there "$RECORD.changes"
    keys "the record's copy on the flash drive" "$FLASH" "${ALL[@]}"
    cache_is sh sh/keep.txt sh/x.txt
    array_is sh sh/d.txt sh/keep.txt
    scripts_ran before after
done

lost 'with_scripts: a Before script that sets Test Mode on: the per-share Move lists its files and leaves the record and its copy on the flash drive as they were' yes testmode no
TO=yes MT_BEFORE_SCRIPT=$T/scripts/toggle WRAP=1 run 0
keys 'the record' "$RECORD" "${KEPT[@]}"
there "$RECORD.changes"
keys "the record's copy on the flash drive" "$FLASH" "${ALL[@]}"
cache_is sh sh/keep.txt sh/x.txt
array_is sh sh/d.txt sh/keep.txt
scripts_ran before after

lost 'with_scripts: a Before script that sets Test Mode off: the record drops x.txt before the per-share Move, so the next run keeps the x.txt it puts there' yes testmode yes
TO=no MT_BEFORE_SCRIPT=$T/scripts/toggle WRAP=1 run 0
keys 'the record' "$RECORD" "${KEPT[@]}"
gone "$RECORD.changes"
keys "the record's copy on the flash drive" "$FLASH" "${KEPT[@]}"
array_is sh sh/d.txt sh/keep.txt sh/x.txt
scripts_ran before after
next_run
array_is sh sh/keep.txt sh/x.txt
counter STALEREMOVED 1

lost "with_scripts around Unraid's mover, which has no Test Mode: the record drops x.txt, whose copy was lost, before the mover starts" yes testmode yes
printf '#!/bin/bash\ncat %q %q 2>/dev/null | grep -c /x.txt >%q\nexit 0\n' "$RECORD" "$RECORD.changes" "$T/seen" >"$T/stuck/mover" && chmod 755 "$T/stuck/mover"
bash "$WS" "$T/stuck/mover" start >/dev/null 2>&1
check 'with_scripts exited' 0 "$?"
check "x.txt's keys when the mover started" 0 "$(cat "$T/seen" 2>&1)"
keys 'the record' "$RECORD" "${KEPT[@]}"
keys "the record's copy on the flash drive" "$FLASH" "${KEPT[@]}"
scripts_ran before after

lost "with_scripts around Unraid's mover: the record drops the key of a copy the Before script moves away, before the mover starts" yes
printf '#!/bin/bash\ncat %q %q 2>/dev/null | grep -c /keep.txt >%q\nexit 0\n' "$RECORD" "$RECORD.changes" "$T/seen" >"$T/stuck/mover" && chmod 755 "$T/stuck/mover"
MT_BEFORE_SCRIPT=$T/scripts/takecopy bash "$WS" "$T/stuck/mover" start >/dev/null 2>&1
check 'with_scripts exited' 0 "$?"
check "keep.txt's keys when the mover started" 0 "$(cat "$T/seen" 2>&1)"
scripts_ran before after

lost "with_scripts around Unraid's mover: the record's copy on the flash drive cannot be removed, so the mover does not start" yes
stuck "$FLASH"
printf '#!/bin/bash\n: >%q\n' "$T/seen" >"$T/stuck/mover" && chmod 755 "$T/stuck/mover"
PATH=$T/stuck:$PATH bash "$WS" "$T/stuck/mover" start >/dev/null 2>&1
check 'with_scripts exited' 1 "$?"
gone "$T/seen"
keys "the record's copy on the flash drive" "$FLASH" "${ALL[@]}"
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$FLASH\"}" "${SCRIPTS_LOG[@]:2}"
notices "warning|${NOT_STARTED/\%s/$FLASH}"

lost 'with_scripts while another mover runs: the per-share Move does not start, and the record stays' yes
bg mover sleep 30
echo $! >/var/run/mover.pid
WRAP=1 run 1
kill $! 2>/dev/null
wait $! 2>/dev/null
log_has 'already running'
cache_is sh sh/keep.txt sh/x.txt
array_is sh sh/d.txt sh/keep.txt
there "$RECORD.changes"
keys "the record's copy on the flash drive" "$FLASH" "${ALL[@]}"
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]}"
notices ''

lost 'with_scripts holds the pid file while the record changes: a second move refuses, and a pid file another move takes stays' yes
second_move
PATH=$T/stuck:$PATH WRAP=1 run 1
check 'the second forgetrecord exited' 1 "$(cat "$T/second" 2>&1)"
mover=$(cat /var/run/mover.pid 2>&1)
check "the pid file names the other move" 'mover 30' "$(ps -o args= -p "$mover" 2>&1)"
kill "$mover" 2>/dev/null
keys 'the record' "$RECORD" "${KEPT[@]}"
keys "the record's copy on the flash drive" "$FLASH" "${KEPT[@]}"
# share_mover finds the other move
array_is sh sh/d.txt sh/keep.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: another move is running' "${SCRIPTS_LOG[@]:2}"

for cmd in share_mover mover; do
    lost "with_scripts around $cmd: a soft stop asked for while the record changes keeps the move from starting, and its stop file goes" yes
    soft_stop
    if [ "$cmd" = share_mover ]; then
        PATH=$T/stuck:$PATH WRAP=1 run 1
        cache_is sh sh/keep.txt sh/x.txt
        array_is sh sh/d.txt sh/keep.txt
    else
        printf '#!/bin/bash\n: >%q\n' "$T/seen" >"$T/stuck/mover" && chmod 755 "$T/stuck/mover"
        PATH=$T/stuck:$PATH bash "$WS" "$T/stuck/mover" start >/dev/null 2>&1
        check 'with_scripts exited' 1 "$?"
        gone "$T/seen"
    fi
    gone "$STOPFILE"
    syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: a soft stop was asked for' "${SCRIPTS_LOG[@]:2}"
done

lost "with_scripts: the record's copy on the flash drive cannot be removed, so the per-share Move does not start" yes
stuck "$FLASH"
PATH=$T/stuck:$PATH WRAP=1 run 1
log_lacks 'Complete Mover Command'
# or the page shows a move running, and a forced move never starts
gone /var/run/mover.pid
cache_is sh sh/keep.txt sh/x.txt
array_is sh sh/d.txt sh/keep.txt
keys "the record's copy on the flash drive" "$FLASH" "${ALL[@]}"
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$FLASH\"}" "${SCRIPTS_LOG[@]:2}"
notices "warning|${NOT_STARTED/\%s/$FLASH}"

lost "with_scripts: the record's copy on the flash drive cannot be removed, with notices and logging off" yes notify no logging no
stuck "$FLASH"
PATH=$T/stuck:$PATH WRAP=1 run 1
cache_is sh sh/keep.txt sh/x.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$FLASH\"}" "${SCRIPTS_LOG[@]:2}"
notices ''

lost 'with_scripts: a record that cannot drop only x.txt goes whole, and the move runs' yes
no_mktemp
PATH=$T/stuck:$PATH WRAP=1 run 0
gone "$RECORD"
gone "$RECORD.changes"
gone "$FLASH"
array_is sh sh/d.txt sh/keep.txt sh/x.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: removed the sync record \"$RECORD\", as it cannot drop only the files whose copy on the secondary storage is missing: the next run checks each synchronized file again" "${SCRIPTS_LOG[@]:2}"
notices ''

for left in "$RECORD" "$RECORD.changes"; do
    lost "with_scripts: a record that cannot drop only x.txt, nor go whole, as $([ "$left" = "$RECORD" ] && echo 'the record' || echo 'its changes') cannot be removed, so the per-share Move does not start" yes
    no_mktemp
    stuck "$left"
    PATH=$T/stuck:$PATH WRAP=1 run 1
    cache_is sh sh/keep.txt sh/x.txt
    array_is sh sh/d.txt sh/keep.txt
    # the flash drive's copy goes first: a record left is never restored over the moves
    gone "$FLASH"
    for f in "$RECORD" "$RECORD.changes"; do
        if [ "$f" = "$left" ]; then there "$f"; else gone "$f"; fi
    done
    scripts_ran before after
    syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$left\"}" "${SCRIPTS_LOG[@]:2}"
    notices "warning|${NOT_STARTED/\%s/$left}"
done

lost "with_scripts: a record in a folder the mover does not trust is marked, so the move runs, and the run that trusts the folder again removes it first" yes
chmod 777 "${RECORD%/*}"
WRAP=1 run 0
there "$RECORD"
there "$UNTRUSTED"
# a restart would bring back x.txt's key from it
gone "$FLASH"
cache_is sh sh/keep.txt
array_is sh sh/d.txt sh/keep.txt sh/x.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]}"
notices ''
chmod 700 "${RECORD%/*}"
next_run
gone "$UNTRUSTED"
# the record went unread: its d.txt key would remove that copy. The x.txt the move put there stays
array_is sh sh/d.txt sh/keep.txt sh/x.txt
counter STALEREMOVED 0

lost "with_scripts: a record in a folder the mover does not trust, which cannot be marked, so the per-share Move does not start" yes
chmod 777 "${RECORD%/*}"
mkdir "$UNTRUSTED"
WRAP=1 run 1
there "$RECORD"
there "$RECORD.changes"
# a restart would bring back x.txt's key from it
gone "$FLASH"
cache_is sh sh/keep.txt sh/x.txt
array_is sh sh/d.txt sh/keep.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$RECORD\"}" "${SCRIPTS_LOG[@]:2}"
notices "warning|${NOT_STARTED/\%s/$RECORD}"

wrapped 'with_scripts: a folder the mover does not trust, with no record in it: the move runs' yes
mk cache sh/a.txt
mkdir -m 777 "${RECORD%/*}"
WRAP=1 run 0
there "$UNTRUSTED"
array_is sh sh/a.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]}"
notices ''

rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /var/run/mover.pid /usr/local/sbin/mdcmd "$T/cfg.before" /etc/unraid-version "${RECORD%/*}" \
    "${FLASH%/*}" "$UNTRUSTED" "$T/bin/logger" "$STOPFILE"
finish
