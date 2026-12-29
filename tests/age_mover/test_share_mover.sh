#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The per-share Move: the real share_mover on share sh, with Unraid's config files as each case writes them under /boot and
# /var/local/emhttp, lib.sh's move stand-in and an mdcmd stand-in. SM=<file> runs another copy of share_mover, WS=<file> another
# with_scripts, with the age_mover beside it.
. "$(dirname "$0")/lib.sh"
SM=$(realpath "${SM:-$PLUGIN/share_mover}") # run starts it from $T/cwd
WS=$(realpath "${WS:-$PLUGIN/with_scripts}")
unraid_paths
mkdir -p /usr/local/sbin
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
chmod 755 /usr/local/sbin/mdcmd
# age_mover forgetrecord, which share_mover runs before a move, reads it
echo 'version="7.2.0"' >/etc/unraid-version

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

share 'a yes share in test mode, its version line spaced' yes testmode yes version 2026.01.02
sed -i 's/^version=.*/ version = "2026.01.02"/' "$CFG"
mk cache sh/d/a.txt
run 0
log_has 'Running in Test Mode: find "/mnt/cache/sh" -depth -type f,l,d'
check 'test mode lists the files and folders' "$(printf '%s\n' /mnt/cache/sh/d/a.txt /mnt/cache/sh/d /mnt/cache/sh)" "$(grep '^/mnt/' "$MOVER_LOG")"
check 'the title line' '***************************************************** Mover Tuning Plugin version 2026.01.02 ****************************************************' \
    "$(grep -F 'Plugin version' "$MOVER_LOG")"
check 'the last line' '****************************************************************** WE ARE DONE ! ****************************************************************' \
    "$(tail -n 1 "$MOVER_LOG")"
cache_is sh sh/d sh/d/a.txt
array_is
mdcmd_calls

# as Unraid's mover: the folders go too, after their files, an empty one included
share 'a yes share' yes
mk cache sh/d/a.txt sh/b.txt
mkdir /mnt/cache/sh/e
run 0
log_has 'Complete Mover Command: find "/mnt/cache/sh" -depth -type f,l,d | /usr/libexec/unraid/move -d 1'
log_count 5 'Success'
cache_is
array_is sh sh/b.txt sh/d sh/d/a.txt sh/e
mdcmd_calls

# as Unraid's mover: a symbolic link goes too, wherever it leads, and names of one file are still one after the move
share 'a yes share holding symbolic links, one leading nowhere, a file of two names and a link of two' yes
mk cache sh/d/a.txt sh/c.txt
ln /mnt/cache/sh/d/a.txt /mnt/cache/sh/b.txt
ln -s a.txt /mnt/cache/sh/d/l1
ln -P /mnt/cache/sh/d/l1 /mnt/cache/sh/l2
ln -s nowhere /mnt/cache/sh/dl
run 0
cache_is
array_is sh sh/b.txt sh/c.txt sh/d sh/d/a.txt sh/d/l1 sh/dl sh/l2
check 'the names on the array that are one file or one link' "$(printf '%s\n' b.txt d/a.txt d/l1 l2)" \
    "$(find /mnt/user0/sh ! -type d -links 2 -printf '%P\n' | LC_ALL=C sort)"

share "a yes share, stat gives an error for a file that is there: Unraid's move still gets it, to move it or to log why not" yes
mk cache sh/a.txt sh/b.txt
# shellcheck disable=SC2016 # the stand-in expands its own $*
standin stat '[[ "$*" != *%d:%i:%h*/b.txt ]] || { echo "stat: cannot statx ${*: -1}: Input/output error" >&2; exit 1; }'
run 0
rm "$T/bin/stat"
hash -r
cache_is
array_is sh sh/a.txt sh/b.txt

# a named pipe stays on the pool, and so its folder
share 'a yes share holding a named pipe' yes
mk cache sh/d/a.txt
mkfifo /mnt/cache/sh/d/p
run 0
cache_is sh sh/d sh/d/p
array_is sh sh/d sh/d/a.txt

share 'a yes share in test mode holding a named pipe and a symbolic link' yes testmode yes
mk cache sh/d/a.txt
mkfifo /mnt/cache/sh/d/p
ln -s nowhere /mnt/cache/sh/d/l
run 0
check 'test mode lists the files, links and folders alone' "$(printf '%s\n' /mnt/cache/sh /mnt/cache/sh/d /mnt/cache/sh/d/a.txt /mnt/cache/sh/d/l)" \
    "$(grep '^/mnt/' "$MOVER_LOG" | LC_ALL=C sort)"

# with no .zfs to leave out, the walk is find -depth's, in its order
share 'a share on no ZFS dataset, in test mode' yes testmode yes
mk cache sh/d/a.txt sh/e.txt sh/f/b.txt
run 0
check "test mode lists what find -depth does, in its order" "$(find /mnt/cache/sh -depth)" "$(grep '^/mnt/' "$MOVER_LOG")"

# snapdir=visible shows a dataset's snapshots in its .zfs, a child dataset's in its own: move gets none of them. A plain
# folder's .zfs is a folder like any other. The named pipe q stays, as with no dataset
for mode in test real; do
    share "a yes share on a ZFS dataset, with a child dataset and a plain folder's .zfs, $mode" yes \
        testmode "$([ $mode = test ] && echo yes || echo no)"
    mk cache sh/a.txt sh/.zfs/snapshot/s1/a.txt sh/c/b.txt sh/c/.zfs/snapshot/s1/b.txt sh/p/.zfs/k.txt
    mkfifo /mnt/cache/sh/q
    ln -s nowhere /mnt/cache/sh/l
    printf '%s\n' /mnt/cache/sh /mnt/cache/sh/c >"$T/zfs"
    run 0
    snaps=(sh/.zfs sh/.zfs/snapshot sh/.zfs/snapshot/s1 sh/.zfs/snapshot/s1/a.txt sh/c/.zfs sh/c/.zfs/snapshot sh/c/.zfs/snapshot/s1
        sh/c/.zfs/snapshot/s1/b.txt)
    if [ $mode = test ]; then
        log_has "Running in Test Mode: find \"/mnt/cache/sh\" (folders last, deepest first; a ZFS dataset's .zfs left out)"
        check 'test mode lists the files and links, then the folders deepest first, and no snapshot' \
            "$(printf '%s\n' /mnt/cache/sh/a.txt /mnt/cache/sh/c/b.txt /mnt/cache/sh/l /mnt/cache/sh/p/.zfs/k.txt /mnt/cache/sh/p/.zfs \
                /mnt/cache/sh/p /mnt/cache/sh/c /mnt/cache/sh)" \
            "$(grep '^/mnt/' "$MOVER_LOG" >"$T/listed"; head -n 4 "$T/listed" | LC_ALL=C sort; tail -n +5 "$T/listed")"
        cache_is sh sh/a.txt sh/c sh/c/b.txt sh/l sh/p sh/p/.zfs sh/p/.zfs/k.txt sh/q "${snaps[@]}"
        array_is
    else
        log_has "Complete Mover Command: find \"/mnt/cache/sh\" (folders last, deepest first; a ZFS dataset's .zfs left out) | /usr/libexec/unraid/move -d 1"
        # a dataset's folder stays: rmdir refuses a mountpoint
        cache_is sh sh/c sh/q "${snaps[@]}"
        array_is sh sh/a.txt sh/c sh/c/b.txt sh/l sh/p sh/p/.zfs sh/p/.zfs/k.txt
    fi
done

share 'findmnt fails: one warning, and the walk goes into the snapshots as before' yes testmode yes
mk cache sh/.zfs/snapshot/s1/a.txt
echo /mnt/cache/sh >"$T/zfs"
touch "$T/zfs.findmnt.fail"
run 0
log_count 1 "Warning: findmnt cannot list the mounts, so a walk may go into a ZFS dataset's .zfs and mount each snapshot snapdir=visible shows there"
log_has 'Running in Test Mode: find "/mnt/cache/sh" -depth -type f,l,d'
log_lacks 'left out'
log_count 1 /mnt/cache/sh/.zfs/snapshot/s1/a.txt
rm -f "$T/zfs" "$T/zfs.findmnt.fail"

# Unraid 6.12's place, and the one before it
for at in /usr/local/bin /usr/local/sbin; do
    share "Unraid's move in $at" yes
    mk cache sh/a.txt
    mv /usr/libexec/unraid/move "$at/move"
    run 0
    mv "$at/move" /usr/libexec/unraid/move
    log_has "Complete Mover Command: find \"/mnt/cache/sh\" -depth -type f,l,d | $at/move -d 1"
    array_is sh sh/a.txt
done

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
# shellcheck disable=SC2016 # the text of cfg.sh's move line
line="${SM%/*}/cfg.sh: line $(grep -nF '| "${MOVE_CMD[@]}"' "${SM%/*}/cfg.sh" | cut -d: -f1): /usr/local/sbin/move: No such file or directory"
# the file, then its folder
run 127 "$line"$'\n'"$line"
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
# as find in a folder that gives no types of its entries, as on some XFS and ext4 disks, but slower: it looks at each before it
# prints the name, and one gone by then makes it exit 1. A file's names go together, with the first
cat >"$T/wrap/find" <<'EOF'
#!/bin/bash
[ "$2" = -depth ] || exec /usr/bin/find "$@"
rc=0
while IFS= read -r p; do
    sleep 0.3
    if [ -e "$p" ]; then echo "$p"; else echo "find: '$p': No such file or directory" >&2 && rc=1; fi
done < <(/usr/bin/find "$@")
exit "$rc"
EOF
share "find fails on a name that has gone: none goes during the walk, so a hardlinked file's second name does not fail it" yes
mk cache sh/a.txt
ln /mnt/cache/sh/a.txt /mnt/cache/sh/b.txt
PATH=$T/wrap:$PATH run 0
log_lacks 'Move command failed'
array_is sh sh/a.txt sh/b.txt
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
log_has 'Complete Mover Command: find "/mnt/disk1/sh" "/mnt/disk2/sh" "/mnt/disk10/sh" -depth -type f,l,d | /usr/libexec/unraid/move -d 1'
cache_is sh sh/c.txt sh/d.txt sh/e.txt
holds disk1
holds disk2
holds disk10
rm -rf /mnt/disk10
array_is sh sh/u.txt
holds other sh sh/o.txt

share 'a prefer share, from a second pool' prefer
: >/boot/config/pools/other.cfg
echo 'shareCachePool2="other"' >>/boot/config/shares/sh.cfg
mk other sh/o.txt
run 0
log_has 'Complete Mover Command: find "/mnt/other/sh" -depth -type f,l,d | /usr/libexec/unraid/move -d 1'
cache_is sh sh/o.txt
holds other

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

# move_ends: until no move runs, at most 10 s; one that Unraid's stop leaves takes its file in hand to the end
move_ends() { for _ in $(seq 100); do pgrep -f "^/bin/bash (/usr/libexec/unraid|$T/real)/move" >/dev/null || return; sleep 0.1; done; }
# a stop of the run alone during the moves, as Unraid 7.4's mover stop, which KILLs a run still there 2 s later: the run ends in
# that time and sets the write method back before its pid file goes. A second stop, at the read of var.ini for that, waits for it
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
    share "turbo on, $stops stops of the run alone during its first move, of a file of two names: both go, and nothing after them" yes enableTurbo yes
    mk cache sh/a1.txt sh/b1.txt
    mkdir /mnt/cache/sh/d
    for f in a b; do ln "/mnt/cache/sh/${f}1.txt" "/mnt/cache/sh/d/${f}2.txt"; done
    # shellcheck disable=SC2016 # the hook expands it
    move_hook "$([ "$stops" = one ] || echo "touch $T/stop2;")"' date +%s%N >'"$T/stopped.at"'; kill -TERM "$(cat /var/run/mover.pid)"; sleep 3'
    PATH=$T/wrap:$PATH run 143
    check 'the run ended within 2 s of the stop' yes "$([ $(($(date +%s%N) - $(cat "$T/stopped.at"))) -lt 2000000000 ] && echo yes)"
    move_ends
    move_unhook
    check 'the second stop came' '' "$(ls "$T/stop2" 2>/dev/null)"
    mdcmd_calls 'set md_write_method 1 (pid file there)' 'set md_write_method auto (pid file there)'
    log_count 1 'Restoring original turbo write mode Auto (read/modify/write)'
    check 'the run removed its pid file' '' "$(ls /var/run/mover.pid 2>/dev/null)"
    check 'one file is on the array and one on the pool, each with its two names' '2 2' \
        "$(find /mnt/user0/sh -type f -links 2 | wc -l) $(find /mnt/cache/sh -type f -links 2 | wc -l)"
done
rm -rf "$T/wrap" "$T/stopped.at"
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
move_ends
move_unhook
mdcmd_calls 'set md_write_method 1 (pid file there)' 'set md_write_method auto (pid file there)'
log_count 1 'Could not restore original turbo write mode Auto (read/modify/write): mdcmd exited 1'
check 'the run removed its pid file' '' "$(ls /var/run/mover.pid 2>/dev/null)"
array_is sh sh/a.txt

# mdcmd notes a call as it ends: the one that forces turbo write on takes a second, and the stop comes in it
share 'turbo on, a stop of the run alone as mdcmd forces it on: the write method set last is the one before the run' yes enableTurbo yes
mk cache sh/a.txt
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
[ "\$3" != 1 ] || { kill -TERM "\$(cat /var/run/mover.pid)"; sleep 1; }
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
run 143
mdcmd_calls 'set md_write_method 1' 'set md_write_method auto'
cache_is sh sh/a.txt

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
log_has "Complete Mover Command: find \"/mnt/cache/$n\" -depth -type f,l,d | /usr/libexec/unraid/move -d 1"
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
check 'the run removed the pid file it took' '' "$(ls /var/run/mover.pid 2>/dev/null)"
cache_is sh sh/a.txt

for folder in empty gone; do
    share "a yes share whose pool is set up but not mounted, its folder under /mnt $folder: skipped, with no advice to remove its settings" yes
    unmounted /mnt/cache
    [ $folder = gone ] && rm -rf /mnt/cache
    run 0
    log_has '"/mnt/cache" is not mounted: the share is skipped and none of its files are moved.'
    log_lacks 'Consider removing'
done

share 'a yes share on a pool removed from the server, no folder and no settings left: skipped, with the advice to remove its settings' yes
sed -i 's/^shareCachePool=.*/shareCachePool="gone"/' /boot/config/shares/sh.cfg
run 0
log_has '"/mnt/gone" does not exist. Is the pool still used? Consider removing /boot/config/shares/sh.cfg if not.'
log_lacks 'is not mounted'

share 'a prefer share whose pool is not mounted, its share folder left in RAM: its file stays on the array' prefer
unmounted /mnt/cache
mkdir /mnt/cache/sh
# /mnt/user0 shows the share's folder on disk1
mk disk1 sh/f.txt
mkdir /mnt/user0/sh
run 0
log_has '"/mnt/cache" is not mounted: the share is skipped'
holds disk1 sh sh/f.txt
cache_is sh

for second in other user0; do
    share "a yes share whose secondary $second is not mounted: its file stays on the pool" yes
    unmounted "/mnt/$second"
    [ $second = other ] && : >/boot/config/pools/other.cfg && echo 'shareCachePool2="other"' >>/boot/config/shares/sh.cfg
    mk cache sh/a.txt
    run 0
    log_has "\"/mnt/$second\" is not mounted: the share is skipped"
    cache_is sh sh/a.txt
    array_is
done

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
    unmounted /mnt/user0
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
STOPFILE=$(sed -n 's/^SOFTSTOPFILE="\(.*\)"$/\1/p' "${WS%/*}/cfg.sh")
[ -n "$RECORD" ] && [ -n "$FLASH" ] && [ -n "$UNTRUSTED" ] ||
    { echo "test_share_mover.sh: no SYNC_RECORD, SYNC_RECORD_FLASH or SYNC_RECORD_UNTRUSTED read from ${WS%/*}/age_mover" >&2; exit 2; }
[ -n "$STOPFILE" ] || { echo "test_share_mover.sh: no SOFTSTOPFILE read from ${WS%/*}/cfg.sh" >&2; exit 2; }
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
# wrapped <case> [key value]...: share, with no sync record, syslog line, notice, script run, stand-in, soft stop or Mover
# Tuning log, and the log folder in $T/logs
wrapped() {
    share "$@" loggingFolder "$T/logs"
    rm -rf "${RECORD%/*}" "${FLASH%/*}" "$UNTRUSTED" "$T/syslog" "$NOTIFY_LOG" "$T/scripts/ran" "$T"/stuck/* "$T/second" "$T/seen" \
        "$T/archived.txt" "$STOPFILE" "$T/logs" "$T/bin/rsync"
    hash -r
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
scripts_ran() { check "scripts run: ${*:-none}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$T/scripts/ran" 2>/dev/null)"; }
SCRIPTS_LOG=("Launching before script: $MT_BEFORE_SCRIPT" 'Before script finished with result: OK'
    "Launching after script: $MT_AFTER_SCRIPT" 'After script finished with result: OK')
NOT_MOVED="The move did not start: the Mover Tuning run before it, for the shares that synchronize, exited %s"
NOT_STARTED='The move did not start: it cannot remove %s, and with that file a later Mover Tuning run could remove a file the move puts on the secondary storage. Remove it, then start the move again.'
ALL=(nopool/sh/z.txt user0/sh/d.txt user0/sh/keep.txt user0/sh/x.txt)
KEPT=(nopool/sh/z.txt user0/sh/d.txt user0/sh/keep.txt)

lost 'with_scripts: the record drops only x.txt, whose copy was lost, so the next run keeps the x.txt the per-share Move puts there, and the copy of the deleted d.txt as the share shows it' yes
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
array_is sh sh/d.txt sh/keep.txt sh/x.txt
counter STALESHOWN 1

lost 'with_scripts keeps the key of a copy stat cannot read, which syslog names, and of a copy that is a link, which it does not follow' yes
ln -s gl /mnt/user0/sh/gl
ln -s /mnt/cache/sh/nowhere /mnt/user0/sh/dl.txt
# a look through the link l sets the access time of hop, the link l leads to
rm -rf "$T/outside" && mkdir -p "$T/outside/dir" && ln -s dir "$T/outside/hop" && touch -h -a -d 2020-01-01 "$T/outside/hop"
ln -s "$T/outside/hop" /mnt/user0/sh/l
printf '1|1.000000000|1.000000000|user0/sh/%s\n' gl/f.txt dl.txt l >>"$RECORD"
{ cat "$RECORD"; sed 's/^+//' "$RECORD.changes"; } | gzip >"$FLASH"
WRAP=1 run 0
keys 'the record' "$RECORD" nopool/sh/z.txt user0/sh/d.txt user0/sh/dl.txt user0/sh/gl/f.txt user0/sh/keep.txt user0/sh/l
keys "the record's copy on the flash drive" "$FLASH" nopool/sh/z.txt user0/sh/d.txt user0/sh/dl.txt user0/sh/gl/f.txt user0/sh/keep.txt user0/sh/l
check 'hop was last read on' 2020-01-01 "$(stat -c %x "$T/outside/hop" | cut -d ' ' -f 1)"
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

wrapped 'with_scripts, no sync record: the per-share Move runs as before, after no Mover Tuning run' yes
mk cache sh/a.txt
WRAP=1 run 0
array_is sh sh/a.txt
check 'no Mover Tuning log' '' "$(ls "$T/logs/ca.mover.tuning" 2>/dev/null)"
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
array_is sh sh/d.txt sh/keep.txt sh/x.txt
counter STALESHOWN 1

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

lost 'with_scripts while another mover runs: neither the scripts nor the per-share Move start, and the record stays' yes
bg mover sleep 30
echo $! >/var/run/mover.pid
WRAP=1 run 1
kill $! 2>/dev/null
wait $! 2>/dev/null
log_lacks 'already running'
cache_is sh sh/keep.txt sh/x.txt
array_is sh sh/d.txt sh/keep.txt
there "$RECORD.changes"
keys "the record's copy on the flash drive" "$FLASH" "${ALL[@]}"
scripts_ran
syslog_is 'Mover Tuning: the move did not start: another move is running'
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
# share_mover finds the other move, which only Unraid's own mover can be
array_is sh sh/d.txt sh/keep.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: another move is running' 'The move exited 1' "${SCRIPTS_LOG[@]:2}"

for cmd in share_mover mover; do
    lost "with_scripts around $cmd: a soft stop asked for while the record changes keeps the move from starting, and its stop file goes" yes
    soft_stop
    EXITED=""
    if [ "$cmd" = share_mover ]; then
        EXITED='The move exited 1'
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
    syslog_is "${SCRIPTS_LOG[@]:0:2}" 'Mover Tuning: the move did not start: a soft stop was asked for' \
        ${EXITED:+"$EXITED"} "${SCRIPTS_LOG[@]:2}"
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
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$FLASH\"}" 'The move exited 1' "${SCRIPTS_LOG[@]:2}"
notices "warning|${NOT_STARTED/\%s/$FLASH}"

lost "with_scripts: the record's copy on the flash drive cannot be removed, with notices and logging off" yes notify no logging no
stuck "$FLASH"
PATH=$T/stuck:$PATH WRAP=1 run 1
cache_is sh sh/keep.txt sh/x.txt
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$FLASH\"}" 'The move exited 1' "${SCRIPTS_LOG[@]:2}"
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
    syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$left\"}" 'The move exited 1' "${SCRIPTS_LOG[@]:2}"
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
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: ${NOT_STARTED/\%s/\"$RECORD\"}" 'The move exited 1' "${SCRIPTS_LOG[@]:2}"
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

# synced <case> <shareUseCache> [key value]...: wrapped, Synchronize on unless a key says otherwise; on sh, a.txt synced, its
# copy recorded, then changed on the pool, and d/b.txt not synced; lastCacheSync 1000; runs log to stdout, as under cron
synced() {
    wrapped "$1" "$2" synchronizeCache yes "${@:3}"
    mk cache sh/a.txt sh/d/b.txt
    mkdir -p /mnt/user0/sh "${FLASH%/*}" && mkdir -m 700 "${RECORD%/*}"
    cp -a /mnt/cache/sh/a.txt /mnt/user0/sh/a.txt
    printf '%s|user0/sh/a.txt\n' "$(stat -c '%s|%.9Y|%.9Z' /mnt/user0/sh/a.txt)" >"$RECORD"
    printf 'changed\n' >/mnt/cache/sh/a.txt
    cfg_set "$CFG" lastCacheSync 1000
}
sh2() { printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >/boot/config/shares/sh2.cfg && mk cache sh2/c.txt; }
export MOVER_RUN_METHOD=cron
PASS="Before Unraid's move, which leaves a file whose copy is already on the secondary storage: this run moves the files of the cache:yes shares that synchronize, whatever the filters and thresholds"

# the plugin's own script settings too, as mover.php reads them: the scripts still run once
synced "with_scripts, Synchronize on: Mover Tuning first moves every file of the shares that synchronize, a synchronized one whose copy is on the array included, and syncs nothing, removes no stale copy, keeps the last sync date and Run once" \
    yes resynchronizeCache run-once beforeScript "$MT_BEFORE_SCRIPT" afterScript "$MT_AFTER_SCRIPT"
sh2
mk user0 sh/gone.txt
printf '%s|user0/sh/gone.txt\n' "$(stat -c '%s|%.9Y|%.9Z' /mnt/user0/sh/gone.txt)" >>"$RECORD"
WRAP=1 run 0
log_has "$PASS"
# the per-share Move of sh moves its folder too; Mover Tuning leaves a share's own
cache_is sh2
array_is sh sh/a.txt sh/d sh/d/b.txt sh/gone.txt sh2 sh2/c.txt
content_is /mnt/user0/sh/a.txt changed
check 'the record has no line for a.txt' '' "$(grep -F user0/sh/a.txt "$RECORD" 2>&1)"
check 'the record keeps the stale copy gone.txt' 1 "$(grep -c -F user0/sh/gone.txt "$RECORD" 2>&1)"
log_lacks 'none of the files recorded as synchronized is left'
check 'lastCacheSync is still 1000' 1000 "$(cfg_read "$CFG" lastCacheSync)"
check 'Resynchronize is still on Run once' run-once "$(cfg_read "$CFG" resynchronizeCache)"
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]}"
check 'one notice: the files Mover Tuning moved' 'normal|3 files and 0 folders' "$(cut -d' ' -f1-5 "$NOTIFY_LOG" 2>&1)"

synced 'with_scripts in Test Mode: neither Mover Tuning moving first nor the per-share Move moves a file' yes testmode yes
WRAP=1 run 0
log_has "$PASS"
log_has 'Running in Test Mode: find "/mnt/cache/sh" -depth -type f,l,d'
cache_is sh sh/a.txt sh/d sh/d/b.txt
array_is sh sh/a.txt
content_is /mnt/user0/sh/a.txt x
scripts_ran before after

synced "with_scripts, a share's own Move Now: Mover Tuning moves the files of that share alone" yes
sh2
MOVER_SHARE=sh WRAP=1 run 0
log_has "=> Skipping: before Unraid's move, Mover Tuning moves only the share sh, if it is a cache:yes share that synchronizes"
cache_is sh2 sh2/c.txt
array_is sh sh/a.txt sh/d sh/d/b.txt
content_is /mnt/user0/sh/a.txt changed

synced "with_scripts, Synchronize on in sh's override alone: Mover Tuning moves its files first, and none of sh2's" yes synchronizeCache no
sh2
mkdir -p /boot/config/plugins/ca.mover.tuning/shareOverrideConfig
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' >/boot/config/plugins/ca.mover.tuning/shareOverrideConfig/sh.cfg
WRAP=1 run 0
log_has "$PASS"
cache_is sh2 sh2/c.txt
content_is /mnt/user0/sh/a.txt changed

synced 'with_scripts, Turbo Mode on: Mover Tuning moving first forces turbo write and puts it back, and so does the per-share Move' yes enableTurbo yes
WRAP=1 run 0
log_has 'Forcing turbo write on'
mdcmd_calls 'set md_write_method 1' 'set md_write_method auto' 'set md_write_method 1' 'set md_write_method auto'

# mover.php's forced move sets the write method around with_scripts: put back after Mover Tuning, Unraid's move would lose it
synced 'with_scripts on the forced move, Turbo Mode on: Mover Tuning moving first leaves the write method to mover.php' yes enableTurbo yes
MT_TURBO_FORCED=yes WRAP=1 run 0
log_has "Not forcing turbo write on: the forced move sets the write method itself, before and after Unraid's move"
# the per-share Move's own two
mdcmd_calls 'set md_write_method 1' 'set md_write_method auto'
array_is sh sh/a.txt sh/d sh/d/b.txt

# as after Unraid's mover stop, which removes the pid file of a run it does not signal, and a run that starts then
synced 'Mover Tuning moving first, a run takes the pid file meanwhile: that run keeps it' yes movefilesTool move
move_hook "[ -e $T/other ] || { (exec -a mover sleep 30) >/dev/null 2>&1 & echo \$! >$T/other; cp $T/other /var/run/mover.pid; }"
"${WS%/*}/age_mover" movesynced >"$T/out" 2>&1
check 'movesynced exited 0' 0 "$?"
move_unhook
check 'the pid file still names the other run' "$(cat "$T/other")" "$(cat /var/run/mover.pid 2>&1)"
kill "$(cat "$T/other")"
rm -f "$T/other" /var/run/mover.pid

wrapped 'with_scripts, Synchronize on and nothing on the pool: Mover Tuning moves nothing first, and sends no notice' yes synchronizeCache yes
mkdir -p /mnt/cache/sh
WRAP=1 run 0
log_has "$PASS"
notices ''

synced 'with_scripts, Synchronize on in a share override turned off: no Mover Tuning run, and the per-share Move leaves a.txt' yes synchronizeCache no
mkdir -p /boot/config/plugins/ca.mover.tuning/shareOverrideConfig
printf '%s\n' 'moverOverride="no"' 'synchronizeCache="yes"' >/boot/config/plugins/ca.mover.tuning/shareOverrideConfig/sh.cfg
WRAP=1 run 0
check 'no Mover Tuning log' '' "$(ls "$T/logs/ca.mover.tuning" 2>/dev/null)"
cache_is sh sh/a.txt
array_is sh sh/a.txt sh/d sh/d/b.txt

# a soft stop of the Mover Tuning run ends the move asked for: the per-share Move does not start
synced 'with_scripts, a soft stop of Mover Tuning moving first: no per-share Move, and the after script still runs' yes
# a cache:yes share moves oldest first by the second, then by inode: a.txt a minute older moves first on any file system
touch -d '-1 minute' /mnt/cache/sh/a.txt
after_first_rsync "touch $STOPFILE"
WRAP=1 run 1
log_has 'Soft Stopping requested'
log_lacks 'Processing sh share'
cache_is sh sh/d sh/d/b.txt
gone "$STOPFILE"
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: the run before Unraid's move was soft stopped" "${NOT_MOVED/\%s/1}" "${SCRIPTS_LOG[@]:2}"

# as Unraid's own mover can start one (Move on Main, Unraid's schedule): it takes the pid file before Mover Tuning moving
# first does
wrapped 'with_scripts, another move starts during the before script: no Mover Tuning run nor per-share Move, and the syslog says why' yes \
    synchronizeCache yes
mk cache sh/a.txt
printf '#!/bin/bash\necho before >>%q\n(exec -a mover sleep 30) >/dev/null 2>&1 &\necho $! >%q\necho $! >/var/run/mover.pid\n' \
    "$T/scripts/ran" "$T/other" >"$MT_BEFORE_SCRIPT"
WRAP=1 run 1
cache_is sh sh/a.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "Mover Tuning: another move is running, so the run before Unraid's move did not start" "${NOT_MOVED/\%s/1}" \
    "${SCRIPTS_LOG[@]:2}"
kill "$(cat "$T/other")"
rm -f "$T/other" /var/run/mover.pid
printf '#!/bin/bash\necho before >>%q\n' "$T/scripts/ran" >"$MT_BEFORE_SCRIPT"

# a pause of with_scripts' own Mover Tuning run follows its rules: a soft stop always wins
synced 'with_scripts: a pause asked after a soft stop of Mover Tuning moving first is refused' yes
after_first_rsync "touch $STOPFILE; $(printf %q "${WS%/*}/age_mover") pause >$T/pause.out 2>&1; true"
WRAP=1 run 1
check 'the pause is refused' 'mover: not moving files' "$(cat "$T/pause.out" 2>&1)"
log_lacks 'Processing sh share'

# share_mover's argument is the share's name: one that holds or is age_mover names no Mover Tuning run
for n in storage_mover age_mover; do
    wrapped "with_scripts, the per-share Move of a share named $n: a pause during its move is taken" yes
    mv /boot/config/shares/sh.cfg "/boot/config/shares/$n.cfg"
    mk cache "$n/a.txt"
    # each side waits 30 s at most, so a broken check fails instead of hanging
    move_hook "touch $T/inmove; for _ in \$(seq 300); do [ -e $T/go ] && break; sleep 0.1; done"
    (
        for _ in $(seq 300); do [ -e "$T/inmove" ] && break; sleep 0.1; done
        "${WS%/*}/age_mover" pause >"$T/pause.out" 2>&1
        "${WS%/*}/age_mover" resume >/dev/null 2>&1
        touch "$T/go"
    ) &
    w=$!
    NAME=$n WRAP=1 run 0
    wait "$w"
    move_unhook
    check 'the pause is taken' 'mover: paused' "$(cat "$T/pause.out" 2>&1)"
    rm -f "$T/inmove" "$T/go" "$T/pause.out"
done

# runs from the CLI: through plg's /usr/local/sbin/age_mover link, and as bash age_mover in its folder
for how in link 'bash in its folder'; do
    wrapped "a run started from the CLI, $how: a soft stop is taken" yes
    mkdir -p "$T/sbin"
    printf '#!/bin/bash\nsleep 30\n' >"$T/sbin/run"
    chmod 755 "$T/sbin/run"
    ln -s "$T/sbin/run" "$T/sbin/age_mover"
    if [ "$how" = link ]; then "$T/sbin/age_mover" & else (cd "$T/sbin" && exec bash age_mover) & fi
    w=$!
    echo "$w" >/var/run/mover.pid
    "${WS%/*}/age_mover" softstop >"$T/softstop.out" 2>&1
    check 'the soft stop is taken' 'Soft Stop Requested' "$(cat "$T/softstop.out" 2>&1)"
    check 'the soft stop file is there' yes "$([ -e "$STOPFILE" ] && echo yes || echo no)"
    kill "$w"
    wait "$w"
    rm -rf "${T:?}/sbin" "$T/softstop.out" "$STOPFILE" /var/run/mover.pid
done

synced 'with_scripts, a stop of Mover Tuning moving first: no per-share Move' yes movefilesTool move
# shellcheck disable=SC2016 # the hook expands it
move_hook 'kill -TERM "$(cat /var/run/mover.pid)"'
WRAP=1 run 143
move_unhook
log_lacks 'Processing sh share'
check 'the run removed the pid file it took' '' "$(ls /var/run/mover.pid 2>/dev/null)"
scripts_ran before after

# mover.php starts no move while the pid file is there: Mover Tuning moving first removes it when it cannot start
wrapped 'with_scripts, Synchronize on, one pool and /mnt/user0 not mounted: Mover Tuning cannot start, so no per-share Move' yes \
    synchronizeCache yes
rm /boot/config/pools/fast.cfg
unmounted /mnt/user0
mk cache sh/a.txt
WRAP=1 run 5
log_has 'Fatal error: cache not present, or only cache present, and less than 2 pools set up.'
check 'the run removed the pid file it took' '' "$(ls /var/run/mover.pid 2>/dev/null)"
cache_is sh sh/a.txt
scripts_ran before after
syslog_is "${SCRIPTS_LOG[@]:0:2}" "${NOT_MOVED/\%s/5}" "${SCRIPTS_LOG[@]:2}"

wrapped 'with_scripts, Synchronize on, no share.cfg: Mover Tuning cannot start, so no per-share Move' yes synchronizeCache yes
rm /boot/config/share.cfg
mk cache sh/a.txt
WRAP=1 run 2
check 'the run removed the pid file it took' '' "$(ls /var/run/mover.pid 2>/dev/null)"
cache_is sh sh/a.txt
unset MOVER_RUN_METHOD

rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /var/run/mover.pid /var/run/mover.pid.lock /var/run/mover.with_scripts.pid \
    /usr/local/sbin/mdcmd "$T/cfg.before" /etc/unraid-version "${RECORD%/*}" "${FLASH%/*}" "$UNTRUSTED" "$T/bin/logger" "$STOPFILE" \
    "$T/bin/rsync" "$T/logs" /usr/local/emhttp/state
finish
