#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions
# A run's notices: Unraid drops a second notice of an event in the same second. Before its moves a run sends the
# problems found so far in one notice; at its end or as it stops, one more: the counts, the problem lines (those met
# during the run in their order, then the end's counts), the other lines, and where the details are. Unraid's bell shows
# the description alone: it names a lone problem, and View opens the run's log when it has one. Notify keeps each line
# by its own level. The real age_mover start, on Unraid's paths.
. "$(dirname "$0")/lib.sh"
unraid_paths
cat >"$T/bin/logger" <<'EOF'
#!/bin/bash
:
EOF
chmod 755 "$T/bin/logger"
echo 'version="7.2.0"' >/etc/unraid-version
export MOVER_RUN_METHOD=cron
# each problem's line in the notice, and in the log
RAM='/mnt/none, a folder in RAM, is not empty: before a reboot, move its files back to their shares, keeping both copies of a file already there'
RAM_LOG='Mover Tuning found /mnt/none, a folder in RAM, not a disk or pool: anything in it is lost at the next reboot. Earlier versions of Mover Tuning moved files of cache:no shares there when rebalancing: move them back to their shares now.'
FAST='/mnt/fast is not mounted: its shares were skipped'
FAST_LOG='/mnt/fast is not mounted: Mover Tuning skips the shares that use it and moves none of their files.'
MOVED='1 files and 0 folders (2B) moved or synchronized in N sec.'
GOES_ON='Mover Tuning goes on with its run.'
# View's link to a log on Mover Tuning's tab, less the log's name
VIEW='/plugins/ca.mover.tuning/viewLog.php?file='

# case <case> [key value]...: share sh, cache:yes, with a.txt on its pool and moved whatever its pool's use
case_of() {
    share "$1" yes movingThreshold 0 freeingThreshold 0 loggingFolder "$T/logs" "${@:2}"
    rm -rf /mnt/none /mnt/fast "$T/logs" "$NOTIFY_LOG" "$NOTIFY_LOG.links" "$T/bin/rsync"
    hash -r
    mk cache sh/a.txt
}
# problems: a file in RAM at /mnt/none (a failure) and share sh2 on pool fast, set up but not mounted (a warning)
problems() {
    mkdir -p /mnt/none && : >/mnt/none/f
    printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="fast"' >/boot/config/shares/sh2.cfg
}
# started [exit status]: the real age_mover start; its output is the log
started() {
    (cd "$T/cwd" && exec bash "$AM" start) >"$T/out" 2>"$T/err"
    check "the run exited ${1:-0}" "${1:-0}" "$?"
    cp "$T/out" "$MOVER_LOG"
}
# sent <notice>: the notices sent, the run's time as N
sent() { check "notices" "$1" "$(sed -E 's/ in [0-9]+ sec\./ in N sec./' "$NOTIFY_LOG" 2>/dev/null)"; }
# links <link>...: the link of each notice sent, in order
links() { check "the notices' links" "$(printf '%s\n' "$@")" "$(cat "$NOTIFY_LOG.links" 2>/dev/null)"; }
# view <name>: the page View opens for the log <name>, by the real viewLog.php (the plugin linked at Unraid's path)
view() {
    local installed=/usr/local/emhttp/plugins/ca.mover.tuning
    rm -rf "$installed" && mkdir -p "${installed%/*}" && ln -s "$(cd "$PLUGIN" && pwd)" "$installed" || return 1
    # shellcheck disable=SC2016 # php expands its own $_GET and $argv
    "${MT_PHP:-php}" -r '$_GET = ["file" => $argv[1]]; include "/usr/local/emhttp/plugins/ca.mover.tuning/viewLog.php";' -- "$1"
    rm -f "$installed"
}

case_of "a run with problems at its start and a file moved: they go before the moves, and again in the notice at its end"
problems
after_first_rsync "cp '$NOTIFY_LOG' '$T/at_move'"
rm -f "$T/at_move"
started
holds user0 sh sh/a.txt
check "the notices as the file moved" "$(notice_text warning "$GOES_ON 2 problems." "• $RAM" "• $FAST" '' "$DETAILS")" \
    "$(cat "$T/at_move" 2>/dev/null)"
sent "$(notice_text warning "$GOES_ON 2 problems." "• $RAM" "• $FAST" '' "$DETAILS"
    notice_text warning "$MOVED 2 problems." "• $RAM" "• $FAST" '' "$DETAILS")"
log_has "$RAM_LOG"
log_has "$FAST_LOG"
run_log=$(cd "$T/logs/ca.mover.tuning" 2>/dev/null && echo Mover_tuning_*.log)
links "$VIEW$run_log" "$VIEW$run_log"
check "View's page: the run's log" yes "$(view "$(sed -n '1s/.*?file=//p' "$NOTIFY_LOG.links")" | grep -qF "$RAM_LOG" && echo yes)"
rm "$T/logs/ca.mover.tuning/$run_log"
check "View's page once the log is deleted: why it is not there" \
    "This log is not among Mover Tuning's logs: it deletes them after the days set in Delete Mover Log files over than this days old, and those in /tmp go at a reboot. The Log files row on its tab (Settings > Scheduler) lists the logs it has." \
    "$(view "$run_log")"

case_of "a run with problems and nothing to move: one notice, at its end"
rm /mnt/cache/sh/a.txt
problems
started
sent "$(notice_text warning 'No files moved or synchronized in N sec. 2 problems.' "• $RAM" "• $FAST" '' "$DETAILS")"

case_of "a run with nothing wrong: the counts alone, at normal level"
started
sent "normal|$MOVED"

case_of "Notify errors only: the failure line alone, before the moves and with the counts" notify errorsOnly
problems
started
sent "$(notice_text warning "$GOES_ON 1 problem: $RAM." "• $RAM" '' "$DETAILS"
    notice_text warning "$MOVED 1 problem: $RAM." "• $RAM" '' "$DETAILS")"

case_of "Notify errors only with nothing wrong: no notice" notify errorsOnly
started
sent ''

case_of "Notify moved only, nothing moved: the failure line alone" notify movedOnly
rm /mnt/cache/sh/a.txt
problems
started
sent "$(notice_text warning "No files moved or synchronized in N sec. 1 problem: $RAM." "• $RAM" '' "$DETAILS")"

case_of "Notify moved only, nothing moved and a warning alone: no notice" notify movedOnly
rm /mnt/cache/sh/a.txt
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="fast"' >/boot/config/shares/sh2.cfg
started
sent ''

case_of "Notify moved only, a file moved: the failure line before the moves, as none has moved yet; every line at the end" \
    notify movedOnly
problems
started
sent "$(notice_text warning "$GOES_ON 1 problem: $RAM." "• $RAM" '' "$DETAILS"
    notice_text warning "$MOVED 2 problems." "• $RAM" "• $FAST" '' "$DETAILS")"

case_of "Notify no: no notice, a failure included" notify no
problems
started
sent ''

case_of "logging off: the notice says the mover log has no details, and View opens Mover Tuning's tab" logging no
problems
started
NO_LOG='Log Mover Tuning plugin actions is set to No, so the mover log has no details.'
sent "$(notice_text warning "$GOES_ON 2 problems." "• $RAM" "• $FAST" '' "$NO_LOG"
    notice_text warning "$MOVED 2 problems." "• $RAM" "• $FAST" '' "$NO_LOG")"
links /Settings/Scheduler /Settings/Scheduler

STOPPED_TOO="$(notice_text warning "$GOES_ON 2 problems." "• $RAM" "• $FAST" '' "$DETAILS"
    notice_text warning 'Mover Tuning stopped before the end of its run. 2 problems.' "• $RAM" "• $FAST" '' "$DETAILS")"
case_of "a stop of the run during its moves: its lines so far, as it ends"
problems
mk cache sh/b.txt
after_first_rsync "$(stop_hook run)"
started 143
sent "$STOPPED_TOO"

case_of "a stop of the run during its moves, with an after script: the notice is sent before the after script runs" \
    afterScript "$T/after"
printf '#!/bin/bash\ncp "%s" "%s"\n' "$NOTIFY_LOG" "$T/at_after" >"$T/after" && chmod 755 "$T/after"
rm -f "$T/at_after"
problems
mk cache sh/b.txt
after_first_rsync "$(stop_hook run)"
started 143
check "the notices as the after script ran" "$STOPPED_TOO" "$(cat "$T/at_after" 2>/dev/null)"

case_of "Unraid's own stop of the run during its moves, the notice slow to send: the run ends by force, but the notice is sent, and the after script runs after it" \
    afterScript "$T/after"
rm -f "$T/at_after" "$T/copying" "$T/let_go"
problems
standin rsync "echo '$UNTIL_LET_GO' >'$NOTIFY_LOG.hook'; echo 1 >'$T/copying'; sleep 60"
(for _ in {1..100}; do [ ! -s "$T/copying" ] || break; sleep 0.1; done; unraid_stop; let_go) &
started 137
wait $!
for _ in {1..100}; do [ ! -s "$T/at_after" ] || break; sleep 0.1; done
rm -f "$NOTIFY_LOG.hook"
check "the notices as the after script ran" "$STOPPED_TOO" "$(cat "$T/at_after" 2>/dev/null)"

case_of "a stop of the run during its moves with nothing wrong: no notice"
mk cache sh/b.txt
after_first_rsync "$(stop_hook run)"
started 143
sent ''

# a Mac copies a file with extended attributes to the flash drive as two; the run lists hidden files, so it meets the second
case_of "a Mac's ._ file beside a share's config and beside its override: the share moves, and the notice of the run has no problem"
O=/boot/config/plugins/ca.mover.tuning/shareOverrideConfig
mkdir -p "$O" && printf '%s\n' 'moverOverride="yes"' 'movingThreshold="0"' >"$O/sh.cfg"
for f in /boot/config/shares "$O"; do printf '\0\005\026\007\0\002\0\0Mac OS X        \0\002' >"$f/._sh.cfg"; done
started
sent "normal|$MOVED"
cache_is sh
array_is sh sh/a.txt
check "the log names it" 1 "$(grep -cF 'Error: "/boot/config/shares/._sh.cfg" gives no valid shareUseCache setting' "$MOVER_LOG")"

# the run before Unraid's move (with_scripts): with nothing planned it sends a notice only for a line
case_of "movesynced with nothing planned and a problem: the notice" synchronizeCache yes
rm /mnt/cache/sh/a.txt
problems
(cd "$T/cwd" && exec bash "$AM" movesynced) >"$T/out" 2>"$T/err"
check "movesynced exited 0" 0 "$?"
sent "$(notice_text warning 'No files moved or synchronized in N sec. 2 problems.' "• $RAM" "• $FAST" '' "$DETAILS")"

case_of "movesynced with nothing planned and nothing wrong: no notice" synchronizeCache yes
rm /mnt/cache/sh/a.txt
(cd "$T/cwd" && exec bash "$AM" movesynced) >"$T/out" 2>"$T/err"
check "movesynced exited 0" 0 "$?"
sent ''

# the queue itself, through age_mover's functions
begin "a text queued twice at one level is one line; before Unraid 7.2 the message is escaped as the description is"
TOTALS_DUE=yes UNRAID_VERSION=7.1.0
unraid_notify 'a <b> file' warning
unraid_notify 'a <b> file' warning
unraid_notify 'a <b> file' failure
runNotice 'x <y>' success
notices "$(notice_text warning 'x &lt;y&gt; 2 problems.' '• a &lt;b&gt; file' '• a &lt;b&gt; file' '' "$DETAILS")"

begin "a lone problem: the description names it, escaped before Unraid 7.2 as the message is"
TOTALS_DUE=yes UNRAID_VERSION=7.1.0
unraid_notify 'a <b> file' failure
runNotice 'x' success
notices "$(notice_text warning 'x 1 problem: a &lt;b&gt; file.' '• a &lt;b&gt; file' '' "$DETAILS")"

begin "a lone problem and a line after it: the description names the problem, not the other line"
TOTALS_DUE=yes
unraid_notify 'a problem' failure
infoNotice 'look at %s' success 'the list' >/dev/null
runNotice 'counts' success
notices "$(notice_text warning 'counts 1 problem: a problem.' '• a problem' '' '• look at the list' '' "$DETAILS")"

begin "a name with a newline in a line of the notice: the newline is a space, in the line and the description, as it would end them"
TOTALS_DUE=yes
unraid_notify $'Ignore list /boot/a\nb.txt: its Windows line endings could not be converted' failure
runNotice 'counts' success
notices "$(notice_text warning 'counts 1 problem: Ignore list /boot/a b.txt: its Windows line endings could not be converted.' '• Ignore list /boot/a b.txt: its Windows line endings could not be converted' '' \
    "$DETAILS")"

begin "a folder not moved: the counts name the files and folders not moved"
MOVEDFILES=0 NOTMOVEDFILES=1 NOTMOVEDFOLDERS=1 NOTMOVEDSIZE=2
ELAPSED_TIME=' 1 sec' reportTotals >/dev/null
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 files and 1 folders not moved. 1 problem: 1 files and 1 folders (2B) could not be moved or synchronized.' \
    '• 1 files and 1 folders (2B) could not be moved or synchronized' '' "$DETAILS")"

begin "a warning among the lines after the problems: the notice is a warning, with no word of details"
TOTALS_DUE=yes
infoNotice 'look at %s' warning 'the list' >/dev/null
runNotice 'counts' success
notices "$(notice_text warning 'counts' '• look at the list')"

begin "outside a run a notice goes at once; Unraid's notify (and its stand-in here) drops another process's in the same second"
printf '#!/bin/bash\necho 1700000000\n' >"$T/bin/date" && chmod 755 "$T/bin/date" && hash -r
(unraid_notify 'first' warning)
(unraid_notify 'second' success)
rm -f "$T/bin/date" && hash -r
notices 'warning|first'

begin "a clock set back since the last notice: the next one waits about a second at most"
printf '#!/bin/bash\necho 1700000000\n' >"$T/bin/date"
printf '#!/bin/bash\n:\n' >"$T/bin/sleep"
chmod 755 "$T/bin/date" "$T/bin/sleep" && hash -r
NOTICE_SECOND=1700000005
unraid_notify 'later' warning
rm -f "$T/bin/date" "$T/bin/sleep" && hash -r
notices 'warning|later'

begin "a run's notices in one second: the later one waits for the next second, as Unraid would drop it"
# the clock moves on once the wait sleeps
printf '#!/bin/bash\n[ -e %q ] && echo 1700000001 || echo 1700000000\n' "$T/tick" >"$T/bin/date"
printf '#!/bin/bash\n: >%q\n' "$T/tick" >"$T/bin/sleep"
chmod 755 "$T/bin/date" "$T/bin/sleep" && rm -f "$T/tick" && hash -r
TOTALS_DUE=yes
unraid_notify 'a problem' warning
startNotice
runNotice 'counts' success
rm -f "$T/bin/date" "$T/bin/sleep" "$T/tick" && hash -r
notices "$(notice_text warning "$GOES_ON 1 problem: a problem." '• a problem' '' "$DETAILS"
    notice_text warning 'counts 1 problem: a problem.' '• a problem' '' "$DETAILS")"

begin "the watchdog's notice and a run's in one second: both kept, as the run's carry their own event"
printf '#!/bin/bash\necho 1700000000\n' >"$T/bin/date" && chmod 755 "$T/bin/date" && hash -r
# the watchdog is another process
(unraid_notify 'Cache watchdog: cache is at 91%, at or above the trigger level of 90%. Starting Mover Tuning.' warning)
TOTALS_DUE=yes
unraid_notify 'Settings file /boot/x.cfg not found' failure
runNotice 'Mover Tuning did not start.'
rm -f "$T/bin/date" && hash -r
notices "$(echo 'warning|Cache watchdog: cache is at 91%, at or above the trigger level of 90%. Starting Mover Tuning.'
    notice_text warning 'Mover Tuning did not start. 1 problem: Settings file /boot/x.cfg not found.' \
        '• Settings file /boot/x.cfg not found' '' "$DETAILS")"

begin "View: the run's log, by its name; with the log empty or not written, before Unraid 7.2 (its bell cuts a link at a second =), and outside a run, Mover Tuning's tab"
mkdir -p "$T/logs"
MOVER_LOG=$T/logs/Mover_tuning_2026-01-02T030405.log UNRAID_VERSION=7.2.0
echo 'a line' >"$MOVER_LOG"
unraid_notify 'outside a run' warning
TOTALS_DUE=yes
runNotice 'logged' success
: >"$MOVER_LOG"
TOTALS_DUE=yes
runNotice 'log empty' success
rm "$MOVER_LOG"
TOTALS_DUE=yes
runNotice 'no log' success
echo 'a line' >"$MOVER_LOG"
TOTALS_DUE=yes UNRAID_VERSION=7.1.0
runNotice 'before 7.2' success
MOVER_LOG=$T/log
links /Settings/Scheduler "${VIEW}Mover_tuning_2026-01-02T030405.log" /Settings/Scheduler /Settings/Scheduler /Settings/Scheduler

finish
