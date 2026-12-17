#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder; the settings set here are read by age_mover's functions
# age_mover start's checks before a run: each refusal is logged and notified and leaves no pid file. A link to
# /proc/self/mem is a plugin config on a failing flash drive: it opens, its read fails (EIO), even for root
. "$(dirname "$0")/lib.sh"
# start counts Unraid's pool configs in /boot/config/pools and getMoverSettings reads /boot/config/ident.cfg: a mount
# at /boot (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
    echo "test_start.sh writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
rm -rf /boot/config
mkdir -p /boot/config
printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg
# as mover.php's cron run names it: the log lines go to stdout and the mover log, not to syslog
export MOVER_RUN_METHOD=cron
UNRAIDCFGFILE=$T/share.cfg LOGLEVEL=1

# refused <case> <exit status> <log line> <notice line>: start ends with the status, the log has the log line, the one
# notification the notice line, and the pid file is gone
refused() {
    local rc
    CASE=$1
    rm -f "$PIDFILE" "$MOVER_LOG" "$NOTIFY_LOG"
    (start) >/dev/null 2>"$T/start.err"
    rc=$?
    check "exit status" "$2" "$rc"
    log_has "$3"
    check "the notification" "$(notice_text warning "Mover Tuning did not start. 1 problem: $4." "• $4" '' "$DETAILS")" "$(cat "$NOTIFY_LOG" 2>/dev/null)"
    check "no pid file left" "" "$([ ! -e "$PIDFILE" ] || echo "it names $(cat "$PIDFILE")")"
}

printf '%s\n' 'shareCacheEnabled="yes"' >"$UNRAIDCFGFILE"
ln -sfn /proc/self/mem "$T/cfg"
refused 'a plugin config that cannot be read' 3 "Fatal error: $T/cfg cannot be read, so nothing is moved." "$T/cfg cannot be read"
log_lacks 'Using global'
check "nothing on stderr" "" "$(cat "$T/start.err")"

# what a crash during a write can leave: start writes nothing into it either
rm -f "$T/cfg" && : >"$T/cfg"
refused 'an empty plugin config' 3 "Fatal error: $T/cfg holds no settings, so nothing is moved." "$T/cfg holds no settings"
check "the config left empty" 0 "$(wc -c <"$T/cfg")"
head -c 4096 /dev/zero >"$T/cfg"
refused 'a plugin config of NUL bytes' 3 "Fatal error: $T/cfg holds no settings, so nothing is moved." "$T/cfg holds no settings"
check "the config left as it was" '4096 0' "$(wc -c <"$T/cfg") $(tr -d '\000' <"$T/cfg" | wc -c)"
log_lacks 'Using global'

rm -f "$T/cfg"
refused 'no plugin config' 3 "Fatal error: $T/cfg does not exist, check this." "$T/cfg does not exist"

cp "$PLUGIN/default.cfg" "$T/cfg"
rm -f "$UNRAIDCFGFILE"
refused 'no share.cfg' 2 "Fatal error: $T/share.cfg does not exist, check this." "$T/share.cfg does not exist"

: >"$UNRAIDCFGFILE"
refused 'cache not enabled, no pool config' 4 'Fatal error: cache not enabled and less than 2 pools set up.' \
    'Cache not enabled and fewer than 2 pools set up'

# a single-pool server whose scheduled run comes while the array is stopped
printf '%s\n' 'shareCacheEnabled="yes"' >"$UNRAIDCFGFILE"
mkdir -p /boot/config/pools
: >/boot/config/pools/cache.cfg
unmounted /mnt/user0
refused 'one pool config, and no /mnt/user0 mount' 5 \
    'Fatal error: cache not present, or only cache present, and less than 2 pools set up.' \
    'Cache not present, or only cache present, and fewer than 2 pools set up'

# the notification's stand-in runs this hook first, before the refusal ends: a soft stop sent to the start
printf ': >%q\n' "$SOFTSTOPFILE" >"$NOTIFY_LOG.hook"
CASE='a soft stop sent while the checks ran'
rm -f "$PIDFILE" "$NOTIFY_LOG" "$SOFTSTOPFILE"
(start) >/dev/null 2>&1
check "it is removed with the pid file" "" "$([ ! -e "$SOFTSTOPFILE" ] || echo "it is left")"

# and another run's pid file and soft stop
printf 'echo 4321 >%q\n: >%q\n' "$PIDFILE" "$SOFTSTOPFILE" >"$NOTIFY_LOG.hook"
CASE='a pid file and a soft stop of another run that started meanwhile'
rm -f "$PIDFILE" "$NOTIFY_LOG" "$SOFTSTOPFILE"
(start) >/dev/null 2>&1
check "the pid file is kept" 4321 "$(cat "$PIDFILE" 2>&1)"
check "the soft stop is kept" yes "$([ -e "$SOFTSTOPFILE" ] && echo yes)"

rm -rf /boot/config "$T/cfg" "$UNRAIDCFGFILE" "$PIDFILE" "$NOTIFY_LOG" "$NOTIFY_LOG.hook" "$T/start.err" "$SOFTSTOPFILE"
finish
