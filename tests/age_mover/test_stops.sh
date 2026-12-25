#!/bin/bash
# What processTheMoves does today when a stop, a soft stop or a pause comes before or between its rows.
. "$(dirname "$0")/lib.sh"
# a case writes under /usr/local and /var/local: a mount at either refuses
if ! awk '$5 ~ "^/(usr|var)/local(/|$)" || $5 ~ "^/(usr|var)$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_stops.sh writes Unraid's paths and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi

HELPERS=()
# after_pause <s> <command>...: in the background, runs the command <s> s after the run logs its pause; begin removed
# the last case's log
after_pause() {
    local s=$1
    shift
    (until grep -qF 'Paused: no file moves until Resume' "$MOVER_LOG" 2>/dev/null; do sleep 0.1; done; sleep "$s"; "$@") >/dev/null 2>&1 &
    HELPERS+=($!)
}
held() { log | sed -n 's/.*Resumed after \([0-9]*\) s.*/\1/p'; }
# must run before the next case: a helper left running would lift or stop that case's pause
stop_helpers() {
    kill "${HELPERS[@]}" 2>/dev/null
    wait "${HELPERS[@]}" 2>/dev/null
    HELPERS=()
}
order() { log | grep -oE 'Moving "[^"]*"|Paused: no file moves until Resume|Resumed after|Soft Stopping requested'; }

begin "soft stop after the first file" synchronizeCache yes
mk cache sh/s/1.txt sh/s/2.txt sh/s/3.txt
{ row 'move from primary' f sh/s/1.txt; row 'move from primary' f sh/s/2.txt; row 'sync from primary' f sh/s/3.txt; } | list
after_first_rsync "touch '$SOFTSTOPFILE'"
run_moves
array_is sh sh/s sh/s/1.txt
cache_is sh sh/s sh/s/2.txt sh/s/3.txt
counter MOVEDFILES 1
check "the order of the moves and the soft stop" "$(printf '%s\n' 'Moving "/mnt/cache/./sh/s/1.txt"' 'Soft Stopping requested')" "$(order)"
log_lacks 'Set last sync date'

# processTheMoves returns at its start, before its banner; its row loop would also hold the file at the first row
begin "soft stop before the run"
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
touch "$SOFTSTOPFILE"
run_moves
array_is
cache_is sh sh/s sh/s/1.txt
check "the order of the moves and the soft stop" 'Soft Stopping requested' "$(order)"
log_lacks 'LET THE MOVING SHOW BEGIN'

begin "pause after the first file, lifted 2 s later"
mk cache sh/s/1.txt sh/s/2.txt
for n in 1 2; do row 'move from primary' f "sh/s/$n.txt"; done | list
after_first_rsync "echo $$ >'$PAUSEFILE'"
after_pause 2 rm -f "$PAUSEFILE"
run_moves
stop_helpers
array_is sh sh/s sh/s/1.txt sh/s/2.txt
counter MOVEDFILES 2
check "the order of the moves and the pause" "$(printf '%s\n' 'Moving "/mnt/cache/./sh/s/1.txt"' 'Paused: no file moves until Resume' \
    'Resumed after' 'Moving "/mnt/cache/./sh/s/2.txt"')" "$(order)"
check "the pause held from 2 s to under 10 s" yes "$([ "$(held)" -ge 2 ] 2>/dev/null && [ "$(held)" -lt 10 ] && echo yes || echo no)"

# the lift only ends a pause the run should not have taken, so a broken check fails instead of hanging
begin "a pause file naming another run"
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
echo 1 >"$PAUSEFILE"
after_pause 2 rm -f "$PAUSEFILE"
run_moves
stop_helpers
array_is sh sh/s sh/s/1.txt
log_lacks 'Paused'

begin "soft stop 2 s into a pause before the first file"
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
echo $$ >"$PAUSEFILE"
after_pause 2 touch "$SOFTSTOPFILE"
after_pause 20 rm -f "$PAUSEFILE"
run_moves
stop_helpers
array_is
cache_is sh sh/s sh/s/1.txt
check "the order of the moves, the pause and the soft stop" "$(printf '%s\n' 'Paused: no file moves until Resume' 'Resumed after' \
    'Soft Stopping requested')" "$(order)"
check "the pause held under 10 s: the soft stop ended it, not the 20 s lift" yes "$([ "$(held)" -lt 10 ] 2>/dev/null && echo yes || echo no)"

# Unraid's write method, read/modify/write, and an mdcmd that notes its calls
turbo_standin() {
    mkdir -p /usr/local/sbin /var/local/emhttp
    echo 'md_write_method="0"' >/var/local/emhttp/var.ini
    printf '#!/bin/bash\necho "mdcmd $*" >>%q\n' "$T/mdcmd.calls" >/usr/local/sbin/mdcmd
    chmod 755 /usr/local/sbin/mdcmd
}
put_back_once() {
    check "turbo write forced, then put back once" "$(printf '%s\n' 'mdcmd set md_write_method 1' 'mdcmd set md_write_method 0')" \
        "$(cat "$T/mdcmd.calls")"
    log_count 1 'Restoring original turbo write mode Read/modify/write'
    rm -rf /usr/local/sbin/mdcmd /var/local/emhttp "$T/mdcmd.calls"
}

begin "turbo write on, no stop" enableTurbo yes
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
turbo_standin
run_moves
put_back_once
array_is sh sh/s sh/s/1.txt

# a stop that ends the run during the moves: the run puts back the write method it forced. The plugin's stop also
# signals the hook, which ignores it, so the rsync wrapper ends by the signal and not by reporting a failed hook
for who in plugin run; do
    begin "turbo write on, a stop ($who) after the first file" enableTurbo yes
    mk cache sh/s/1.txt sh/s/2.txt
    for n in 1 2; do row 'move from primary' f "sh/s/$n.txt"; done | list
    turbo_standin
    if [ "$who" = plugin ]; then after_first_rsync "trap '' TERM; $(stop_hook plugin)"; else after_first_rsync "$(stop_hook run)"; fi
    run_moves 'processTheMoves did not return'
    if [ "$who" = plugin ]; then
        for _ in $(seq 100); do grep -qs 'mover: stopped' "$T/stop.out" && break; sleep 0.1; done
        check "the plugin's stop ended" 1 "$(grep -cs 'mover: stopped' "$T/stop.out")"
        rm -f "$T/stop.out"
    fi
    put_back_once
    # the stop lands as rsync ends, before the run removes 1.txt's source: both stay for a later run
    array_is sh sh/s sh/s/1.txt
    cache_is sh sh/s sh/s/1.txt sh/s/2.txt
done

# a second stop, at the read of var.ini that puts the write method back, waits for it
begin "turbo write on, a second stop as the run puts it back" enableTurbo yes
mk cache sh/s/1.txt sh/s/2.txt
for n in 1 2; do row 'move from primary' f "sh/s/$n.txt"; done | list
turbo_standin
cat >"$T/bin/grep" <<EOF
#!/bin/bash
if [ "\$2" = '^md_write_method=' ] && [ -e $T/stop2 ]; then
    rm -f $T/stop2
    p=\$PPID
    while [ "\$(cut -d' ' -f4 /proc/\$p/stat)" != $$ ]; do p=\$(cut -d' ' -f4 /proc/\$p/stat); done
    kill -TERM "\$p"
fi
exec /usr/bin/grep "\$@"
EOF
chmod 755 "$T/bin/grep"
# the run is a subshell of this script: it would keep the grep this script found before
hash -r
after_first_rsync "touch $T/stop2
$(stop_hook run)"
run_moves 'processTheMoves did not return'
rm -f "$T/bin/grep"
hash -r
check "the second stop came" "" "$(ls "$T/stop2" 2>/dev/null)"
put_back_once
# the stop lands as rsync ends, before the run removes 1.txt's source: both stay for a later run
array_is sh sh/s sh/s/1.txt
cache_is sh sh/s sh/s/1.txt sh/s/2.txt

# the plugin's stop signals mdcmd before the run, so mdcmd can end before it sets the write method back (143 here): the
# run keeps its EXIT trap and tries again as it ends
begin "turbo write on, mdcmd fails as the run puts the write method back" enableTurbo yes
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
turbo_standin
touch "$T/fail_once"
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
[ "\$3" != 0 ] || [ ! -e $T/fail_once ] || { rm -f $T/fail_once; exit 143; }
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
run_moves
check "turbo write forced, then put back as the run ended" "$(printf '%s\n' 'mdcmd set md_write_method 1' \
    'mdcmd set md_write_method 0')" "$(cat "$T/mdcmd.calls")"
log_count 1 'Could not restore original turbo write mode Read/modify/write: mdcmd exited 143'
log_count 2 'Restoring original turbo write mode Read/modify/write'
rm -rf /usr/local/sbin/mdcmd /var/local/emhttp "$T/mdcmd.calls"
array_is sh sh/s sh/s/1.txt

# mdcmd notes a call as it ends: the one that forces turbo write on takes a second, and the stop comes in it
begin "turbo write on, a stop of the run alone as mdcmd forces it on: the write method set last is the one before the run" enableTurbo yes
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
turbo_standin
stop_hook run >"$T/stop.hook"
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
[ "\$3" != 1 ] || { bash $T/stop.hook; sleep 1; }
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
run_moves 'processTheMoves did not return'
put_back_once
array_is
cache_is sh sh/s sh/s/1.txt

begin "turbo write on, mdcmd fails to force it" enableTurbo yes
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
turbo_standin
cat >/usr/local/sbin/mdcmd <<EOF
#!/bin/bash
[ "\$3" != 1 ] || exit 1
echo "mdcmd \$*" >>$T/mdcmd.calls
EOF
run_moves
check "the write method was set back as it was" 'mdcmd set md_write_method 0' "$(cat "$T/mdcmd.calls")"
log_count 1 'Could not force turbo write on: mdcmd exited 1'
log_count 1 'Restoring original turbo write mode Read/modify/write'
rm -rf /usr/local/sbin/mdcmd /var/local/emhttp "$T/mdcmd.calls"
array_is sh sh/s sh/s/1.txt

begin "turbo write on, var.ini gives no write method" enableTurbo yes
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
turbo_standin
: >/var/local/emhttp/var.ini
run_moves
check "mdcmd was not called" "" "$(cat "$T/mdcmd.calls" 2>/dev/null)"
log_has 'Not forcing turbo write on: /var/local/emhttp/var.ini gives no write method (0, 1 or auto) to set back after'
log_lacks 'Restoring original turbo write mode'
rm -rf /usr/local/sbin/mdcmd /var/local/emhttp "$T/mdcmd.calls"
array_is sh sh/s sh/s/1.txt

begin "turbo write on, in test mode" enableTurbo yes testmode yes
mk cache sh/s/1.txt
row 'move from primary' f sh/s/1.txt | list
turbo_standin
run_moves
check "mdcmd was not called" "" "$(cat "$T/mdcmd.calls" 2>/dev/null)"
log_has 'TEST MODE: Would force turbo write on'
log_has 'TEST MODE: Would restore original turbo write mode Read/modify/write'
log_lacks 'Forcing turbo write on'
log_lacks 'Restoring original turbo write mode'
rm -rf /usr/local/sbin/mdcmd /var/local/emhttp "$T/mdcmd.calls"
cache_is sh sh/s sh/s/1.txt

# a save in Settings during the moves changes var.ini's write method: that one is set back, or the one read before
# when var.ini then gives none
for now in 'auto Auto (read/modify/write)' ' Read/modify/write'; do
    begin "turbo write on, var.ini gives \"${now%% *}\" during the moves" enableTurbo yes
    mk cache sh/s/1.txt
    row 'move from primary' f sh/s/1.txt | list
    turbo_standin
    after_first_rsync "echo 'md_write_method=\"${now%% *}\"' >/var/local/emhttp/var.ini"
    run_moves
    w=${now%% *}
    check "turbo write forced, then set back to ${w:-0}" "$(printf '%s\n' 'mdcmd set md_write_method 1' \
        "mdcmd set md_write_method ${w:-0}")" "$(cat "$T/mdcmd.calls")"
    log_count 1 "Restoring original turbo write mode ${now#* }"
    rm -rf /usr/local/sbin/mdcmd /var/local/emhttp "$T/mdcmd.calls"
    array_is sh sh/s sh/s/1.txt
done

# within_5s <command>...: the command succeeds within 5 s, tried every 0.1 s
within_5s() {
    local i
    for ((i = 0; i < 50; i++)); do
        "$@" && return 0
        sleep 0.1
    done
    return 1
}
# copy_is <T|on>: the stand-in copy is stopped (T), or there and not stopped (on: R before it waits again, then S)
copy_is() {
    local s
    s=$(ps -o stat= -p "$copy" | cut -c1)
    case $1 in T) [ "$s" = T ] ;; on) [ -n "$s" ] && [ "$s" != T ] ;; esac
}
log_shows() { log | grep -qF -- "$1"; }

# a watcher whose wait never ends before its stop holds nothing, so a Pause would not reach the copy
begin "a pause during an rsync copy holds the copy within the watcher's seconds, and its stop lets the copy go on"
# the watchers of runs a case above stopped end within a second of their run
for ((i = 0; i < 50; i++)); do pgrep -P 1 -f "$0" >/dev/null || break; sleep 0.1; done
check "no watcher left by an earlier case" "" "$(pgrep -P 1 -f "$0")"
mkdir -p "$T/copy"
printf '#!/bin/bash\nsleep 30\n' >"$T/copy/rsync" && chmod 755 "$T/copy/rsync"
"$T/copy/rsync" >/dev/null 2>&1 &
copy=$!
echo $$ >"$PAUSEFILE"
copyWatchStart rsync 2>"$T/err"
within_5s copy_is T
check "the copy is held within 5 s" yes "$(copy_is T && echo yes || echo no)"
# the watcher stops the copy, then logs it
within_5s log_shows "Paused: the copy waits for Resume"
log_has "Paused: the copy waits for Resume"
copyWatchStop 2>>"$T/err"
within_5s copy_is on
check "the stop let the copy go on" yes "$(copy_is on && echo yes || echo no)"
check "the watcher and its stop printed nothing" "" "$(cat "$T/err")"
# KILL, its sleep first: a copy still held would keep a TERM pending, and the wait would never end
pkill -KILL -P "$copy"
kill -KILL "$copy" 2>/dev/null
wait "$copy" 2>/dev/null
rm -rf "$T/copy"

# Unraid 7.4's mover stop signals the run alone, which leaves its watcher to see the run end. mover.php reads a scheduled run's
# output to its end before it reaps the run, and the watcher holds that output too: until it ends, the run stays a zombie
# gone, or a zombie: a container's PID 1 may never reap the orphan
ended() { local s; s=$(ps -o stat= -p "$1"); [ "${s:0:1}" = Z ] || [ -z "$s" ]; }
watched_run() { copyWatchStart rsync && echo "$COPY_WATCH" >"$T/watcher" && exec sleep 30; }
for reaped in yes no; do
    begin "a run that ends during an rsync copy ends its copy watcher, which lets the copy it held go on (reaped by its parent: $reaped)"
    mkdir -p "$T/copy"
    printf '#!/bin/bash\nsleep 30\n' >"$T/copy/rsync" && chmod 755 "$T/copy/rsync"
    "$T/copy/rsync" >/dev/null 2>&1 &
    copy=$!
    echo $$ >"$PAUSEFILE"
    parent=""
    if [ "$reaped" = yes ]; then
        watched_run 2>/dev/null &
        run=$!
        # disowned, so its end by TERM prints nothing
        disown "$run"
    else
        # its parent becomes a sleep, which reaps nothing
        (watched_run 2>/dev/null & echo $! >"$T/run.pid"; exec sleep 60) &
        parent=$!
        within_5s test -s "$T/run.pid"
        run=$(cat "$T/run.pid")
    fi
    within_5s copy_is T
    check "the copy is held within 5 s" yes "$(copy_is T && echo yes || echo no)"
    kill -TERM "$run"
    [ -z "$parent" ] || within_5s ended "$run"
    [ -z "$parent" ] || check "the run is a zombie" Z "$(ps -o stat= -p "$run" | cut -c1)"
    w=$(cat "$T/watcher")
    within_5s ended "$w"
    check "the watcher ended within 5 s of the run" yes "$(ended "$w" && echo yes || echo no)"
    within_5s copy_is on
    check "the copy went on" yes "$(copy_is on && echo yes || echo no)"
    pkill -KILL -P "$copy"
    kill -KILL "$copy" 2>/dev/null
    wait "$copy" 2>/dev/null
    if [ -n "$parent" ]; then
        kill -KILL "$w" "$parent" 2>/dev/null
        wait "$parent" 2>/dev/null
    fi
    rm -rf "$T/copy" "$T/watcher" "$T/run.pid"
done

begin "the plugin's stop of a run its parent has yet to reap"
# its parent becomes a sleep, which reaps nothing
(bg age_mover bash -c 'sleep 30 && exit 3'; echo $! >"$T/pid"; exec sleep 60) &
parent=$!
within_5s test -s "$T/pid"
run=$(cat "$T/pid")
# shellcheck disable=SC2034 # stop, from funcs.sh, reads them
(PIDFILE=$T/pid MOVER_STATUS=$T/mover.ini PAUSEFILE=$T/pause MOVINGFILE=$T/moving && stop) >"$T/stop.out" 2>&1 &
stopper=$!
within_5s ended "$stopper"
check "the run is a zombie" Z "$(ps -o stat= -p "$run" | cut -c1)"
check "the stop ended within 5 s" yes "$(ended "$stopper" && echo yes || echo no)"
check "it said only that it stopped" 'mover: stopped' "$(cat "$T/stop.out")"
check "the stop removed the pid file" "" "$(ls "$T/pid" 2>/dev/null)"
kill -KILL "$stopper" "$parent" 2>/dev/null
wait "$stopper" "$parent" 2>/dev/null
rm -f "$T/stop.out" "$T/pid"

# a process pgrep lists can end before its signals: a pid no process can have stands for it, so no real one is signalled
begin "the plugin's stop, a listed process that has ended: the others get their signals, and the stop says nothing of it"
real_pgrep=$(command -v pgrep)
bg age_mover bash -c 'sleep 30 && exit 3'
run=$!
gone=$(($(cat /proc/sys/kernel/pid_max) + 1))
# shellcheck disable=SC2016 # the stand-in expands its own $@ and $*
printf '#!/bin/bash\n%q "$@"\n[ "${*: -1}" != %q ] || echo %q\n' "$real_pgrep" "$run" "$gone" >"$T/bin/pgrep"
chmod 755 "$T/bin/pgrep"
hash -r
echo "$run" >"$T/pid"
# shellcheck disable=SC2034 # stop, from funcs.sh, reads them
(PIDFILE=$T/pid MOVER_STATUS=$T/mover.ini PAUSEFILE=$T/pause MOVINGFILE=$T/moving && stop) >"$T/stop.out" 2>&1 &
stopper=$!
wait "$run"
check "the stop ended the run" 143 "$?"
wait "$stopper"
rm -f "$T/bin/pgrep"
hash -r
check "the stop said only that it stopped" 'mover: stopped' "$(cat "$T/stop.out")"
check "the stop removed the pid file" "" "$(ls "$T/pid" 2>/dev/null)"
rm -f "$T/stop.out"

# the kernel's limit on a user's processes, which root has not: the stop's list would be the fourth. bash tries that again
# for 15 s, which a SIGCHLD cuts short. A random uid, as the kernel counts those of every container together
begin "a stop that cannot start a process leaves nothing held"
rm -f "$T/copy.pid"
uid=$((20000 + RANDOM))
setpriv --reuid="$uid" bash -c "$(declare -f killtree)"'
sleep 30 &
echo $!
ulimit -u 3
killtree $!' >"$T/copy.pid" 2>/dev/null &
stopper=$!
within_5s test -s "$T/copy.pid"
copy=$(cat "$T/copy.pid")
within_5s copy_is T
check "the stop holds the process" yes "$(copy_is T && echo yes || echo no)"
for _ in $(seq 100); do kill -0 "$stopper" 2>/dev/null || break; pkill -CHLD -u "$uid"; sleep 0.1; done
check "the process goes on" yes "$(copy_is on && echo yes || echo no)"
kill -KILL "$copy"
rm -f "$T/copy.pid"

# as a run killed before it wrote its pid leaves it: mover.php starts no move while the file is there
begin "the plugin's stop, an empty pid file"
: >"$T/pid"
# shellcheck disable=SC2034 # stop, from funcs.sh, reads them
(PIDFILE=$T/pid MOVER_STATUS=$T/mover.ini PAUSEFILE=$T/pause MOVINGFILE=$T/moving && stop) >"$T/stop.out" 2>&1
check "the stop said nothing runs" 1 "$(grep -c '^mover: not running$' "$T/stop.out")"
check "the stop removed the pid file" "" "$(ls "$T/pid" 2>/dev/null)"
rm -f "$T/stop.out"

# the watcher a row's rsync starts: a child of it that a stop reaches before the child runs its command runs the
# watcher's traps, and bash prints "wait_for: No record of process" on the run's stderr, which a scheduled run logs
begin "the copy watcher waits with no process of its own, and its stop prints nothing"
copyWatchStart rsync 2>"$T/err"
w=$COPY_WATCH
sleep 1.5
check "the watcher still runs after its first second" yes "$(kill -0 "$w" 2>/dev/null && echo yes || echo no)"
check "the watcher has no child process while it waits" "" "$(pgrep -P "$w")"
copyWatchStop 2>>"$T/err"
check "the stop ended the watcher" no "$(kill -0 "$w" 2>/dev/null && echo yes || echo no)"
check "the watcher and its stop printed nothing" "" "$(cat "$T/err")"

# bash's read -t can take a whole line and still report its timeout, as the wrapper below makes the watcher's read do
# each time: a watcher that waited on for the next line would hold the run in copyWatchStop's wait for good
begin "a stop line the watcher's read takes as it times out still ends the watcher"
(
    # shellcheck disable=SC2329,SC2162 # copyWatch calls it, -r among its arguments
    read() {
        builtin read "$@"
        local rc=$?
        [ "$rc" -eq 0 ] && [ "${*: -1}" = "$COPY_WATCH_FD" ] && return 142
        return "$rc"
    }
    copyWatchStart rsync && echo "$COPY_WATCH" >"$T/watcher" && copyWatchStop
) &
stopper=$!
within_5s ended "$stopper"
check "the stop ended the watcher within 5 s" yes "$(ended "$stopper" && echo yes || echo no)"
# only a stop still waiting has its watcher left to end
ended "$stopper" || kill -TERM "$(cat "$T/watcher")" 2>/dev/null
wait "$stopper"
rm -f "$T/watcher"

# fd 10 and up are past the limit, so the run cannot open the watcher's pipe
begin "a copy whose watcher's pipe cannot be opened goes on without a watcher, and the log says why"
# with logging on, as here, mvlogger echoes its line too, so only the echo below reaches the check
check "the row goes on with no watcher" "rc=0 watcher=" \
    "$( (ulimit -n 10; copyWatchStart rsync >/dev/null; echo "rc=$? watcher=$COPY_WATCH"; copyWatchStop) 2>/dev/null)"
log_has "Cannot watch this copy: its progress is not shown, and a Pause waits for it to end"

# the copy watcher writes the status from a background subshell while the run writes it too: a folder at the run's own
# temporary name shows which name the subshell takes
begin "a status written from a background subshell goes through a temporary file of its own"
rm -f "$T/mover.ini"
mkdir "$T/mover.ini.$$"
(moverStatusWrite) 2>"$T/err"
check "the subshell wrote the status" "MoverPid=$$" "$(grep '^MoverPid=' "$T/mover.ini" 2>&1)"
check "it printed nothing" "" "$(cat "$T/err")"
rmdir "$T/mover.ini.$$"

finish
