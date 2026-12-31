#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The array stop: Unraid's event/stopping runs the real age_mover saverecord on the sync record at its own paths. Then
# start()'s check for a running mover, which saverecord shares.
. "$(dirname "$0")/lib.sh"
# the cases write under /boot, /var/run and /etc/unraid-version: a mount at one (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" || $5 ~ "^/(var|(var/)?run(/mover\\.pid)?|etc(/unraid-version)?)$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_record_stop.sh writes Unraid's paths and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
EVENT=$PLUGIN/event/stopping
RECORD=$(sed -n 's/^SYNC_RECORD="\(.*\)"$/\1/p' "$PLUGIN/age_mover")
FLASH=$(sed -n 's/^SYNC_RECORD_FLASH="\(.*\)"$/\1/p' "$PLUGIN/age_mover")
UNTRUSTED=$(sed -n 's/^SYNC_RECORD_UNTRUSTED="\(.*\)"$/\1/p' "$PLUGIN/age_mover")
PIDF=$(sed -n 's/^PIDFILE=//p' "$PLUGIN/cfg.sh")
[ -n "$RECORD" ] && [ -n "$FLASH" ] && [ -n "$UNTRUSTED" ] && [ -n "$PIDF" ] ||
    { echo "test_record_stop.sh: no SYNC_RECORD, SYNC_RECORD_FLASH or SYNC_RECORD_UNTRUSTED read from $PLUGIN/age_mover, or PIDFILE from cfg.sh" >&2; exit 2; }
CFG=/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
HOUR_AGO=$(($(date +%s) - 3600))
GZIP=$(command -v gzip)
echo 'version="7.2.0"' >/etc/unraid-version
cat >"$T/bin/logger" <<EOF
#!/bin/bash
printf '%s\n' "\${@: -1}" >>"$T/syslog"
EOF
chmod 755 "$T/bin/logger"

# at_stop <case> [logging]: no record, copy, pid file or syslog line; the plugin config's logging set when given
at_stop() {
    CASE=$1
    rm -rf "${RECORD%/*}" "${FLASH%/*}" "$UNTRUSTED" "$PIDF" "$T/syslog" "$T/held" "$T/bin/gzip" "$T/bin/touch" /boot/config
    mkdir -p /boot
    [ -z "${2:-}" ] || { mkdir -p "${CFG%/*}" && echo "logging=\"$2\"" >"$CFG"; }
}
# in_ram <key>...: the record in RAM, in the folder a run makes, holds a line for each key, an hour old
in_ram() { mkdir -m 700 "${RECORD%/*}" && printf '1|1.000000000|1.000000000|%s\n' "$@" >"$RECORD" && touch -d "@$HOUR_AGO" "$RECORD"; }
# on_flash <key>...: the record's copy on the flash drive holds a line for each, an hour old
on_flash() {
    mkdir -p "${FLASH%/*}" && printf '1|1.000000000|1.000000000|%s\n' "$@" | gzip >"$FLASH" && touch -d "@$HOUR_AGO" "$FLASH"
}
# stopping: Unraid's event/stopping, as emhttp_event runs it; it exits 0 and prints nothing
stopping() {
    "$EVENT" >"$T/out" 2>&1
    check "event/stopping exited 0" 0 "$?"
    check "event/stopping printed nothing" "" "$(cat "$T/out")"
}
as_was() { check "$1 is as it was" "$2" "$(stat -c '%n %i %Y' "${@:3}" 2>&1)"; }
stop_bg() { kill "$1" 2>/dev/null; wait "$1" 2>/dev/null; }

at_stop 'a record changed since its copy on the flash drive, an hour old, goes there at the array stop'
in_ram user0/sh/a.txt user0/sh/b.txt
touch "$RECORD"
on_flash user0/sh/a.txt
stopping
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt user0/sh/b.txt
keys 'the record' "$RECORD" user0/sh/a.txt user0/sh/b.txt
gone "$PIDF"
syslog_is

at_stop 'a record not changed since its copy stays in RAM only'
in_ram user0/sh/a.txt
on_flash user0/sh/a.txt
was=$(stat -c '%n %i %Y' "$RECORD" "$FLASH")
stopping
as_was 'the record and its copy' "$was" "$RECORD" "$FLASH"
syslog_is

at_stop 'the changes a run left go into the record, then onto the flash drive'
in_ram user0/sh/a.txt
printf '+1|1.000000000|1.000000000|user0/sh/b.txt\n' >"$RECORD.changes"
on_flash user0/sh/a.txt
stopping
keys 'the record' "$RECORD" user0/sh/a.txt user0/sh/b.txt
gone "$RECORD.changes"
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt user0/sh/b.txt

at_stop 'while a run is in progress its record lines stay in RAM only, its pid file stays, and the syslog says so'
in_ram user0/sh/a.txt user0/sh/b.txt
touch "$RECORD"
on_flash user0/sh/a.txt
bg mover sleep 30
echo $! >"$PIDF"
stopping
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt
check 'the pid file still names the run' "$!" "$(cat "$PIDF" 2>&1)"
syslog_is 'Mover Tuning: the sync record was not copied to the flash drive at the array stop, as a run is in progress: after a restart, the record goes back to its last copy there, if there is one'
stop_bg $!

at_stop "a run in progress that dropped a line, as of a file it moved: the record's copy on the flash drive goes, and the syslog says so"
in_ram user0/sh/a.txt user0/sh/b.txt
printf '%s\n' -user0/sh/a.txt >"$RECORD.changes"
on_flash user0/sh/a.txt
bg mover sleep 30
echo $! >"$PIDF"
stopping
gone "$FLASH"
keys 'the record' "$RECORD" user0/sh/a.txt user0/sh/b.txt
there "$RECORD.changes"
syslog_is "Mover Tuning: the run in progress at the array stop dropped lines from the sync record, as of files it moved, so the record's copy on the flash drive was removed: after a restart, a run starts the record anew"
stop_bg $!

at_stop 'a pid file naming a process that is no mover holds nothing back'
in_ram user0/sh/a.txt user0/sh/b.txt
touch "$RECORD"
on_flash user0/sh/a.txt
bg sleep sleep 30
echo $! >"$PIDF"
stopping
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt user0/sh/b.txt
gone "$PIDF"
syslog_is
stop_bg $!

at_stop 'the save holds the pid file while it writes the copy, so no run starts meanwhile'
in_ram user0/sh/a.txt user0/sh/b.txt
touch "$RECORD"
on_flash user0/sh/a.txt
cat >"$T/bin/gzip" <<EOF
#!/bin/bash
p=\$(head -n 1 "$PIDF" 2>/dev/null | tr -cd '0-9')
if [ -n "\$p" ] && ps h "\$p" | grep -q mover; then echo held; else echo free; fi >>"$T/held"
exec "$GZIP" "\$@"
EOF
chmod 755 "$T/bin/gzip"
stopping
check 'a mover held the pid file while gzip ran' held "$(cat "$T/held" 2>&1)"
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt user0/sh/b.txt

at_stop 'with nothing in RAM, as after a restart before any run, the stop makes nothing'
on_flash user0/sh/a.txt
was=$(stat -c '%n %i %Y' "$FLASH")
stopping
gone "${RECORD%/*}"
as_was "the record's copy on the flash drive" "$was" "$FLASH"
gone "$PIDF"
syslog_is

at_stop 'with no record anywhere, the stop makes no folder on the flash drive'
stopping
gone "${RECORD%/*}"
gone "${FLASH%/*}"

at_stop 'an empty record removes its copy on the flash drive'
mkdir -m 700 "${RECORD%/*}" && : >"$RECORD"
on_flash user0/sh/a.txt
stopping
gone "$FLASH"

at_stop 'a record in a folder others can write to is not read, and the syslog says why, with logging No' no
in_ram user0/sh/a.txt
touch "$RECORD"
chmod 777 "${RECORD%/*}"
on_flash user0/sh/b.txt
stopping
keys "the record's copy on the flash drive" "$FLASH" user0/sh/b.txt
there "$UNTRUSTED"
syslog_is "Mover Tuning: the sync record \"$RECORD\" could not be read at the array stop, so it was not copied to the flash drive"

at_stop 'a copy the flash drive cannot take: the syslog has the warning, with logging No' no
in_ram user0/sh/a.txt
: >"${FLASH%/*}"
stopping
syslog_is "Warning: cannot copy the sync record to \"$FLASH\": a later run tries again; after a restart before then, the record goes back to its last copy there, if there is one"

at_stop 'a copy written whose date the record cannot then take: the copy holds the record, and the syslog says nothing of a read'
in_ram user0/sh/a.txt user0/sh/b.txt
touch "$RECORD"
on_flash user0/sh/a.txt
# shellcheck disable=SC2016 # the stand-in expands its own $1 and $@
printf '#!/bin/bash\n[ "$1" != -r ] || exit 1\nexec %q "$@"\n' "$(command -v touch)" >"$T/bin/touch"
chmod 755 "$T/bin/touch"
stopping
rm -f "$T/bin/touch"
keys "the record's copy on the flash drive" "$FLASH" user0/sh/a.txt user0/sh/b.txt
syslog_is

# started: start() of the real funcs on lib.sh's PIDFILE, cut short with 7 by an rm stand-in at the step after its check
# shellcheck disable=SC2329 # start, from funcs.sh, calls the rm
started() { (rm() { exit 7; } && : >"$SOFTSTOPFILE" && start) >"$T/out" 2>&1; }

CASE='start() with the pid file naming a running mover'
bg mover sleep 30
echo $! >"$PIDFILE"
started
check 'start() exited 1' 1 "$?"
check 'start() said so' 'mover: already running' "$(cat "$T/out")"
stop_bg $!

CASE='start() with the pid file naming a process that is no mover'
bg sleep sleep 30
echo $! >"$PIDFILE"
started
check 'start() went on' 7 "$?"
stop_bg $!

CASE='start() with the pid file naming a process whose command line holds a Mover Tuning path'
bg bash bash -c 'sleep 30; :' /tmp/ca.mover.tuning/Mover_tuning.log
echo $! >"$PIDFILE"
started
check 'start() went on' 7 "$?"
stop_bg $!

CASE="start() while with_scripts holds the moves between its steps, with no pid file"
bg with_scripts sleep 30
echo $! >"$SCRIPTS_PIDFILE"
started
check 'start() exited 1' 1 "$?"
check 'start() said so' 'mover: already running' "$(cat "$T/out")"
check 'the hold still names that with_scripts' "$!" "$(cat "$SCRIPTS_PIDFILE" 2>&1)"
stop_bg $!

CASE="start() with with_scripts' hold naming a process that is no with_scripts"
bg sleep sleep 30
echo $! >"$SCRIPTS_PIDFILE"
started
check 'start() went on' 7 "$?"
stop_bg $!

CASE="start() with with_scripts' hold naming a with_scripts that has ended"
bg with_scripts sleep 30
stop_bg $!
echo $! >"$SCRIPTS_PIDFILE"
started
check 'start() went on' 7 "$?"
rm -f "$SCRIPTS_PIDFILE"

CASE='start() with an empty pid file'
: >"$PIDFILE"
started
check 'start() went on' 7 "$?"

CASE='start() whose lock file cannot be opened still checks the pid file and takes it'
: >"$PIDFILE"
rm -f "$PIDFILE.lock" && mkdir "$PIDFILE.lock"
started
check 'start() went on' 7 "$?"
check 'start() said once why the lock failed' '1|1' "$(grep -c 'Is a directory' "$T/out")|$(wc -l <"$T/out")"
check 'the pid file names start()' "$$" "$(cat "$PIDFILE")"
rmdir "$PIDFILE.lock"

CASE='start() whose pid file cannot be written goes on, and says why'
rm -f "$PIDFILE" && mkdir "$PIDFILE"
started
check 'start() went on' 7 "$?"
check 'start() said why the pid file was not written' 1 "$(grep -c 'Is a directory' "$T/out")"
rmdir "$PIDFILE"

CASE='start() while another start holds the pid file lock waits, then sees that run'
bg mover sleep 30
run=$!
: >"$PIDFILE"
rm -f "$T/locked"
# the other start: its lock taken, it writes its run's pid half a second later
( flock 9 && : >"$T/locked" && sleep 0.5 && echo "$run" >"$PIDFILE" ) 9>>"$PIDFILE.lock" &
holder=$!
for _ in {1..100}; do [ -e "$T/locked" ] && break; sleep 0.05; done
started
check 'start() exited 1' 1 "$?"
check 'start() said so' 'mover: already running' "$(cat "$T/out")"
wait "$holder"
stop_bg "$run"

rm -rf "${RECORD%/*}" "${FLASH%/*}" "$UNTRUSTED" "$PIDF" "$PIDF.lock" "$PIDFILE" "$PIDFILE.lock" "$SOFTSTOPFILE" "$T/syslog" \
    "$T/held" "$T/out" "$T/locked" "$T/bin/gzip" "$T/bin/logger" /boot/config /etc/unraid-version
finish
