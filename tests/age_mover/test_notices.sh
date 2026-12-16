#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions
# A run's notices: Unraid drops a second notice in the same second, so a run sends one, at its end or as it stops: the
# counts, the problem lines (those met during the run in their order, then the end's counts), the other lines, and where
# the details are. Notify keeps each line by its own level. The real age_mover start, on Unraid's paths.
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

# case <case> [key value]...: share sh, cache:yes, with a.txt on its pool and moved whatever its pool's use
case_of() {
    share "$1" yes movingThreshold 0 freeingThreshold 0 loggingFolder "$T/logs" "${@:2}"
    rm -rf /mnt/none /mnt/fast "$T/logs" "$NOTIFY_LOG" "$T/bin/rsync"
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

case_of "a run with a problem at its start and a file moved: one notice, problems first in the run's order, then where the details are"
problems
started
holds user0 sh sh/a.txt
sent "$(notice_text warning "$MOVED 2 problems." "• $RAM" "• $FAST" '' "$DETAILS")"
log_has "$RAM_LOG"
log_has "$FAST_LOG"

case_of "a run with nothing wrong: the counts alone, at normal level"
started
sent "normal|$MOVED"

case_of "Notify errors only: the failure line alone, with the counts" notify errorsOnly
problems
started
sent "$(notice_text warning "$MOVED 1 problem." "• $RAM" '' "$DETAILS")"

case_of "Notify errors only with nothing wrong: no notice" notify errorsOnly
started
sent ''

case_of "Notify moved only, nothing moved: the failure line alone" notify movedOnly
rm /mnt/cache/sh/a.txt
problems
started
sent "$(notice_text warning 'No files moved or synchronized in N sec. 1 problem.' "• $RAM" '' "$DETAILS")"

case_of "Notify moved only, nothing moved and a warning alone: no notice" notify movedOnly
rm /mnt/cache/sh/a.txt
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="fast"' >/boot/config/shares/sh2.cfg
started
sent ''

case_of "Notify moved only, a file moved: every line" notify movedOnly
problems
started
sent "$(notice_text warning "$MOVED 2 problems." "• $RAM" "• $FAST" '' "$DETAILS")"

case_of "Notify no: no notice, a failure included" notify no
problems
started
sent ''

case_of "logging off: the notice says the mover log has no details" logging no
problems
started
sent "$(notice_text warning "$MOVED 2 problems." "• $RAM" "• $FAST" '' \
    'Log Mover Tuning plugin actions is set to No, so the mover log has no details.')"

case_of "a stop of the run during its moves: its lines so far, as it ends"
problems
mk cache sh/b.txt
after_first_rsync "$(stop_hook run)"
started 143
sent "$(notice_text warning 'Mover Tuning stopped before the end of its run. 2 problems.' "• $RAM" "• $FAST" '' "$DETAILS")"

case_of "a stop of the run during its moves, with an after script: the notice is sent before the after script runs" \
    afterScript "$T/after"
printf '#!/bin/bash\ncp "%s" "%s"\n' "$NOTIFY_LOG" "$T/at_after" >"$T/after" && chmod 755 "$T/after"
rm -f "$T/at_after"
problems
mk cache sh/b.txt
after_first_rsync "$(stop_hook run)"
started 143
check "the notice as the after script ran" \
    "$(notice_text warning 'Mover Tuning stopped before the end of its run. 2 problems.' "• $RAM" "• $FAST" '' "$DETAILS")" \
    "$(cat "$T/at_after" 2>/dev/null)"

case_of "a stop of the run during its moves with nothing wrong: no notice"
mk cache sh/b.txt
after_first_rsync "$(stop_hook run)"
started 143
sent ''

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

begin "a name with a newline in a line of the notice: the newline is a space, as it would end the line"
TOTALS_DUE=yes
unraid_notify $'Error: No files found to move for "/mnt/cache/sh/a\nb.txt"' failure
runNotice 'counts' success
notices "$(notice_text warning 'counts 1 problem.' '• Error: No files found to move for "/mnt/cache/sh/a b.txt"' '' "$DETAILS")"

begin "a folder not moved: the counts name the files and folders not moved"
MOVEDFILES=0 NOTMOVEDFILES=1 NOTMOVEDFOLDERS=1 NOTMOVEDSIZE=2
ELAPSED_TIME=' 1 sec' reportTotals >/dev/null
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 files and 1 folders not moved. 1 problem.' \
    '• 1 files and 1 folders (2B) could not be moved or synchronized' '' "$DETAILS")"

begin "a warning among the lines after the problems: the notice is a warning, with no word of details"
TOTALS_DUE=yes
infoNotice 'look at %s' warning 'the list' >/dev/null
runNotice 'counts' success
notices "$(notice_text warning 'counts' '• look at the list')"

begin "outside a run a notice goes at once; Unraid's notify (and its stand-in here) drops a second one in the same second"
printf '#!/bin/bash\necho 1700000000\n' >"$T/bin/date" && chmod 755 "$T/bin/date"
unraid_notify 'first' warning
unraid_notify 'second' success
rm -f "$T/bin/date"
notices 'warning|first'

finish
