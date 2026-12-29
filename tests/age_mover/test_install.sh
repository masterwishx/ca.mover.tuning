#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The plg's post-install step on a saved config, taken from the real plg by xmllint, a real XML parser, on Unraid
# 7.2.1, with the plugin's files copied in place; php and update_cron are stand-ins. PLG=<file> runs another plg. The step's
# pgrep finds age_mover in this test's paths, so it takes its "run in progress" branch and keeps /var/run's files, but in the
# case with a pgrep (no run alive) stand-in first in PATH. The remove step runs last, with that pgrep and removepkg stand-ins.
. "$(dirname "$0")/lib.sh"
PLG=$(realpath "${PLG:-$HERE/../../plugins/ca.mover.tuning.plg}")
CFG=/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
STANDINS=(/usr/bin/php /usr/local/sbin/update_cron)
# the step writes under /boot, /usr/local and /var/run, and the test writes /usr/bin/php, /etc/unraid-version and
# /var/local/emhttp: a mount at one (Unraid's flash drive) refuses, and so does a php or update_cron this test did not write
if ! awk '$5 ~ "^/(boot|usr/local|var/local/emhttp)(/|$)" || $5 ~ "^/(usr(/bin(/php)?)?|var(/local)?|etc(/unraid-version)?|(var/)?run)$" { exit 1 }' /proc/self/mountinfo; then
    echo "test_install.sh writes Unraid's paths and one is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
for f in "${STANDINS[@]}"; do
    [ ! -e "$f" ] || grep -qx '# test_install.sh stand-in' "$f" || { echo "test_install.sh: $f is not this test's stand-in" >&2; exit 2; }
done
# the sync record's paths, as age_mover names them
RECORD=$(sed -n 's/^SYNC_RECORD="\(.*\)"$/\1/p' "$AM")
FLASH=$(sed -n 's/^SYNC_RECORD_FLASH="\(.*\)"$/\1/p' "$AM")
UNTRUSTED=$(sed -n 's/^SYNC_RECORD_UNTRUSTED="\(.*\)"$/\1/p' "$AM")
[ -n "$RECORD" ] && [ -n "$FLASH" ] && [ -n "$UNTRUSTED" ] ||
    { echo "test_install.sh: no SYNC_RECORD, SYNC_RECORD_FLASH or SYNC_RECORD_UNTRUSTED read from $AM" >&2; exit 2; }
trap 'rm -rf /boot/config /usr/local/emhttp/plugins/ca.mover.tuning /usr/local/sbin/age_mover /etc/unraid-version "${STANDINS[@]}" "${RECORD%/*}" "${FLASH%/*}" "$UNTRUSTED" /var/run/mover.pid /var/run/mover.pid.lock' EXIT

xmllint --noent --xpath 'string(//comment()[contains(., "The '\''post-install'\'' script")]/following-sibling::FILE[1]/INLINE)' "$PLG" \
    >"$T/post_install.sh"
if ! grep -q 'Updating config file' "$T/post_install.sh"; then
    echo "test_install.sh: no post-install step read from $PLG" >&2
    exit 2
fi
xmllint --noent --xpath 'string(//FILE[@Method="remove"]/INLINE)' "$PLG" >"$T/remove.sh"
if ! grep -q 'aborting plugin removal' "$T/remove.sh"; then
    echo "test_install.sh: no remove step read from $PLG" >&2
    exit 2
fi
VERSION=$(xmllint --noent --xpath 'string(/PLUGIN/@version)' "$PLG")
for f in "${STANDINS[@]}"; do
    # shellcheck disable=SC2016 # the stand-in expands its own name and arguments
    printf '#!/bin/bash\n# test_install.sh stand-in\necho "${0##*/}${*:+ $*}" >>%q\n' "$T/install.calls" >"$f"
    chmod 755 "$f"
done
echo 'version="7.2.1"' >/etc/unraid-version
rm -rf /usr/local/emhttp/plugins/ca.mover.tuning
mkdir -p /usr/local/emhttp/plugins
cp -r "$PLUGIN" /usr/local/emhttp/plugins/

# run_step <case> <line end> <line>...: the step on a saved config of these lines, each ending in <line end> and \n; its output
# is the log
run_step() {
    CASE=$1
    local eol=$2 rc
    shift 2
    rm -rf /boot/config "$T/install.calls"
    cp "$PLUGIN/default.cfg" /usr/local/emhttp/plugins/ca.mover.tuning/default.cfg
    mkdir -p "${CFG%/*}"
    printf "%s$eol\n" "$@" >"$CFG"
    [ -z "${SETUP:-}" ] || "$SETUP"
    (cd "$T/cwd" && bash "${STEP:-$T/post_install.sh}") >"$MOVER_LOG" 2>"$T/err"
    rc=$?
    check "the step exited 0" 0 "$rc"
    check "stderr held only ERR's lines" "${ERR:-}" "$(cat "$T/err")"
    check "the step ran to its end: php and update_cron were called" \
        "$(printf '%s\n' 'php -q /usr/local/emhttp/plugins/ca.mover.tuning/updateCron.php sync' update_cron)" "$(cat "$T/install.calls" 2>/dev/null)"
}
# cfg_is <line end> <line>...: the config holds exactly these lines besides version=, which every install sets to the plg's
# version, and testmode=, which a major upgrade sets
cfg_is() {
    local eol=$1
    shift
    check "the config holds exactly $*" "$(printf "%s$eol\n" "$@" | cat -A)" "$(grep -vE '^(version|testmode)=' "$CFG" | cat -A)"
    check "version is the plg's" "version=\"$VERSION\"" "$(grep '^version=' "$CFG" | tr -d '\r')"
}
REMOVING="- Removing the old filename check's settings"
# default_stamped: default.cfg, which Defaults and an Apply on a config without settings save, has the plg's version
default_stamped() {
    local d=/usr/local/emhttp/plugins/ca.mover.tuning/default.cfg
    check "default.cfg's version is the plg's" "version=\"$VERSION\"" "$(grep '^version=' "$d")"
    check "default.cfg is otherwise as shipped" "$(grep -v '^version=' "$PLUGIN/default.cfg")" "$(grep -v '^version=' "$d")"
}

run_step "both keys among other keys" '' 'logging="yes"' 'validateFilenames="yes"' 'movenow="yes"' \
    'invalidFileChars="$ / < > : \" | ? *"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movenow="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
log_has "$REMOVING"
default_stamped

run_step "a CRLF file" '\r' 'logging="yes"' 'invalidFileChars="*"' 'movenow="yes"' 'validateFilenames="no"' 'version="2026.01.01"' \
    'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '\r' 'logging="yes"' 'movenow="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
log_has "$REMOVING"

run_step "validateFilenamesOld beside invalidFileChars" '' 'validateFilenamesOld="x"' 'invalidFileChars="*"' 'version="2026.01.01"' \
    'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '' 'validateFilenamesOld="x"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
log_has "$REMOVING"

run_step "a backtick in invalidFileChars" '' 'logging="yes"' 'invalidFileChars="`"' 'movenow="yes"' 'version="2026.01.01"' \
    'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movenow="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'

run_step "neither key, only validateFilenamesOld" '' 'logging="yes"' 'validateFilenamesOld="x"' 'version="2026.01.01"' \
    'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'validateFilenamesOld="x"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
log_lacks "$REMOVING"

# a freeing threshold age_mover reads as blank takes the moving one; age_mover's key rules: spaces around a key, last line
FREEING="- Updating freeingThreshold"
run_step "a blank freeingThreshold" '' 'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold=""' \
    'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'migratedOverrideNo="yes"' 'freeingThreshold="80"'
log_has "$FREEING"

run_step "no freeingThreshold" '' 'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'migratedOverrideNo="yes"' 'freeingThreshold="80"'
log_has "$FREEING"

run_step "spaced keys, freeingThreshold blank" '' 'logging="yes"' 'version="2026.01.01"' ' movingThreshold = "80"' \
    ' freeingThreshold = ""' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' ' movingThreshold = "80"' 'migratedOverrideNo="yes"' 'freeingThreshold="80"'
log_has "$FREEING"

run_step "a spaced freeingThreshold that is set" '' 'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' \
    ' freeingThreshold = "70"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movingThreshold="80"' ' freeingThreshold = "70"' 'migratedOverrideNo="yes"'
log_lacks "$FREEING"

run_step "no movingThreshold, freeingThreshold blank" '' 'logging="yes"' 'version="2026.01.01"' 'freeingThreshold=""' \
    'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'freeingThreshold=""' 'migratedOverrideNo="yes"'
log_lacks "$FREEING"

run_step "two freeingThreshold lines, the last blank" '' 'freeingThreshold="70"' 'version="2026.01.01"' 'movingThreshold="80"' \
    'freeingThreshold=""' 'migratedOverrideNo="yes"'
cfg_is '' 'movingThreshold="80"' 'migratedOverrideNo="yes"' 'freeingThreshold="80"'
log_has "$FREEING"

STEP=$T/major.sh
sed 's/^\( *if \[ \)minor\( = "major" \]; then\)$/\1major\2/' "$T/post_install.sh" >"$STEP"
run_step "a major upgrade, testmode on two lines, the last spaced" '' 'testmode="no"' 'logging="yes"' ' testmode = "no"' \
    'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
check "the step was the major upgrade's" 1 "$(grep -c '^ *if \[ major = "major" \]; then$' "$STEP")"
check "one testmode line, set to yes" 'testmode="yes"' "$(grep -a 'testmode' "$CFG")"
log_has "- Major upgrade, forcing test mode"
unset STEP

# Unraid's own schedule, which the step takes into moverTuneCron while the config has no moverTuneCron line
old_schedule() {
    mkdir -p /boot/config/plugins/dynamix /var/local/emhttp
    echo '0 3 * * * /usr/local/sbin/mover &> /dev/null' >/boot/config/plugins/dynamix/mover.cron
    echo 'shareMoverSchedule="0 3 * * *"' >/var/local/emhttp/var.ini
}
SETUP=old_schedule
MIGRATED="Detected old Unraid mover schedule"
run_step "Unraid's schedule, no moverTuneCron" '' 'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' \
    'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"' 'moverTuneCron="0 3 * * *"'
log_has "$MIGRATED"

run_step "Unraid's schedule, a spaced blank moverTuneCron" '' 'logging="yes"' ' moverTuneCron = ""' 'version="2026.01.01"' \
    'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' ' moverTuneCron = ""' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
log_lacks "$MIGRATED"

# mv_refuses KEY: mv, as on a flash that refuses, fails for a config that would hold KEY
mv_refuses() {
    # shellcheck disable=SC2016 # the stand-in expands its own arguments
    printf '#!/bin/bash\nif [ "${*: -1}" = %q ] && grep -q "^%s=" "${@: -2:1}"; then\n    echo "mv: cannot move: Read-only file system" >&2\n    exit 1\nfi\nexec %q "$@"\n' \
        "$CFG" "$1" "$(command -v mv)" >"$T/bin/mv" && chmod 755 "$T/bin/mv"
}
mv_refuses moverTuneCron
ERR="mv: cannot move: Read-only file system" run_step "Unraid's schedule, moverTuneCron cannot be saved" '' 'logging="yes"' 'version="2026.01.01"' \
    'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
rm -f "$T/bin/mv"
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
check "no retirement marker" absent "$([ -e "${CFG%/*}/retire.unraid.schedule" ] && echo present || echo absent)"
log_has "moverTuneCron could not be saved, so mover.cron stays as it is: the next install or update migrates it again."
log_lacks "mover.cron becomes mover.cron.old"
unset SETUP
rm -rf /var/local/emhttp

run_step "a threshold line from before movingThreshold" '' 'logging="yes"' 'version="2026.01.01"' 'threshold="80"' 'migratedOverrideNo="yes"'
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'migratedOverrideNo="yes"' 'freeingThreshold="80"'
log_has "- Updating movingThreshold"

# a share override saved before Use global existed, and a config without the marker that says it was migrated
old_override() {
    mkdir -p "${CFG%/*}/shareOverrideConfig" &&
        printf '%s\n' 'moverOverride="yes"' 'sizef="no"' 'filelistf=no' 'age="no"' >"${CFG%/*}/shareOverrideConfig/sh.cfg"
}
SETUP=old_override
run_step "an override saved before Use global" '' 'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"'
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
check "the override: its No keys now Use global, age kept" "$(printf '%s\n' 'moverOverride="yes"' 'sizef=""' 'filelistf=' 'age="no"')" \
    "$(cat "${CFG%/*}/shareOverrideConfig/sh.cfg")"
log_has "- Share override sh: sizef filelistf now Use global (was No, which followed the global setting)"

# sed, as on a flash that refuses: fails for the override alone
OVERRIDE=${CFG%/*}/shareOverrideConfig/sh.cfg
# shellcheck disable=SC2016 # the stand-in expands its own arguments
printf '#!/bin/bash\n[ "${*: -1}" != %q ] || { echo "sed: cannot rename %s: Read-only file system" >&2; exit 4; }\nexec %q "$@"\n' \
    "$OVERRIDE" "$OVERRIDE" "$(command -v sed)" >"$T/bin/sed" && chmod 755 "$T/bin/sed"
ERR="sed: cannot rename $OVERRIDE: Read-only file system" run_step "an override saved before Use global that cannot be changed" '' \
    'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"'
rm -f "$T/bin/sed"
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'freeingThreshold="70"' 'migratedOverrideNo="yes"'
check "the override as it was" "$(printf '%s\n' 'moverOverride="yes"' 'sizef="no"' 'filelistf=no' 'age="no"')" "$(cat "$OVERRIDE")"
log_has "- Share override sh: sizef filelistf could not be changed to Use global, so they now mean No instead of following the global setting: set Use global on the share's settings to restore that"

NOLOCK="cfg_locked: the config lock $T/none/cfg.lock cannot be opened"
ERR=$(printf '%s\n' "$NOLOCK" "$NOLOCK" "$NOLOCK") MT_CFG_LOCK=$T/none/cfg.lock run_step "an override saved before Use global, the config lock not opened" '' \
    'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"'
check "the config as it was, no marker" "$(printf '%s\n' 'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"')" "$(cat "$CFG")"
check "the override as it was" "$(printf '%s\n' 'moverOverride="yes"' 'sizef="no"' 'filelistf=no' 'age="no"')" "$(cat "$OVERRIDE")"
log_has "- The share overrides were not checked for a No that followed the global setting: the next install checks them."
log_has "Error: /usr/local/emhttp/plugins/ca.mover.tuning/default.cfg could not be given version $VERSION, so Defaults, and an Apply on a config without settings, save an older one."

mv_refuses migratedOverrideNo
ERR="mv: cannot move: Read-only file system" run_step "an override saved before Use global, the marker cannot be saved" '' \
    'logging="yes"' 'version="2026.01.01"' 'movingThreshold="80"' 'freeingThreshold="70"'
rm -f "$T/bin/mv"
cfg_is '' 'logging="yes"' 'movingThreshold="80"' 'freeingThreshold="70"'
check "the override: its No keys now Use global" "$(printf '%s\n' 'moverOverride="yes"' 'sizef=""' 'filelistf=' 'age="no"')" "$(cat "$OVERRIDE")"
log_has "- migratedOverrideNo could not be saved, so the next install changes the share overrides' No settings to Use global again."
unset SETUP

run_step "a config of one version line, as a bug in 2024 left it, is written anew" '' 'version="2024.07.29.b"'
cfg_is '' 'logging="yes"' 'movenow="yes"' 'migratedOverrideNo="yes"'
log_has "Creating file $CFG with default configuration."

# a first install has no config: cfg_state's missing, not set by the step as above, has it write one
first_install() { rm "$CFG"; }
SETUP=first_install run_step "no config, as on a first install, is written" ''
cfg_is '' 'logging="yes"' 'movenow="yes"' 'migratedOverrideNo="yes"'
check "testmode is off" 'testmode="no"' "$(grep '^testmode=' "$CFG")"
log_has "Creating file $CFG with default configuration."
log_lacks "Error: $CFG"

# what a crash during a write can leave, or a failing flash, beside an override saved before Use global and Unraid's
# schedule: the step changes none of them, and the run and the settings page refuse the config
NO_OVERRIDE_CHANGE=$(printf '%s\n' 'moverOverride="yes"' 'sizef="no"' 'filelistf=no' 'age="no"')
# left_alone <bytes, as od -c shows them> <why>: the config, the override and Unraid's schedule as they were, and the line that says so
left_alone() {
    check "the config as it was" "$1" "$(od -An -c "$CFG" 2>&1 | tr -s ' \n' ' ')"
    check "the override as it was" "$NO_OVERRIDE_CHANGE" "$(cat "$OVERRIDE")"
    check "no retirement marker" absent "$([ -e "${CFG%/*}/retire.unraid.schedule" ] && echo present || echo absent)"
    log_has "Error: $CFG $2, so it is left as it is and Mover Tuning moves nothing: see its settings page."
    log_lacks "Updating config file"
    log_lacks "Creating file"
    log_lacks "$MIGRATED"
}
# crashed: the config as CRASHED leaves it (printf %b text, or nul, or eio), beside the override and Unraid's schedule
crashed() {
    old_override && old_schedule || return
    case $CRASHED in
    nul) head -c 4096 /dev/zero >"$CFG" ;;
    eio) rm "$CFG" && ln -s /proc/self/mem "$CFG" ;;
    *) printf '%b' "$CRASHED" >"$CFG" ;;
    esac
}
SETUP=crashed
CRASHED='' run_step "an empty config" ''
left_alone '' 'holds no settings'
default_stamped
CRASHED=nul run_step "a config of NUL bytes" ''
left_alone "$(head -c 4096 /dev/zero | od -An -c | tr -s ' \n' ' ')" 'holds no settings'
CRASHED='\n' run_step "a config of one blank line, which is not one from 2024" ''
left_alone ' \n ' 'holds no settings'
CRASHED=eio run_step "a config that cannot be read" ''
check "the config is still the link" /proc/self/mem "$(readlink "$CFG")"
check "the override as it was" "$NO_OVERRIDE_CHANGE" "$(cat "$OVERRIDE")"
check "no retirement marker" absent "$([ -e "${CFG%/*}/retire.unraid.schedule" ] && echo present || echo absent)"
log_has "Error: $CFG cannot be read, so it is left as it is and Mover Tuning moves nothing: see its settings page."
log_lacks "Updating config file"
log_lacks "$MIGRATED"
unset SETUP
rm -rf /var/local/emhttp

# Unraid runs an event script only when it is executable: a package from a checkout that kept no modes has it 644
lost_exec_bit() { chmod 644 /usr/local/emhttp/plugins/ca.mover.tuning/event/stopping; }
SETUP=lost_exec_bit
run_step "the array stop's event script, its exec bit lost" '' 'logging="yes"' 'version="2026.01.01"'
check "event/stopping is executable" yes "$([ -x /usr/local/emhttp/plugins/ca.mover.tuning/event/stopping ] && echo yes || echo no)"
unset SETUP

mkdir -p "$T/remove.bin"
printf '#!/bin/sh\nexit 1\n' >"$T/remove.bin/pgrep"
chmod 755 "$T/remove.bin/pgrep"
# with no run of the plugin, the step removes a soft stop an ended run left
left_soft_stop() { touch /var/run/moversoft.stop; }
SETUP=left_soft_stop
PATH=$T/remove.bin:$PATH run_step "a soft stop file an ended run left, no run alive" '' 'logging="yes"' 'version="2026.01.01"'
check "/var/run/moversoft.stop is gone" "" "$(ls /var/run/moversoft.stop 2>/dev/null)"
log_has 'Cleaning leftover lock/stop files...'
unset SETUP

# mover.pid, which Unraid's own mover writes too: with no run of the plugin alive, a step removes it only while it names
# no mover. ENDED is a pid no process has now
PID=/var/run/mover.pid
ENDED=$(bash -c 'echo $$')
ended_pid() { echo "$ENDED" >"$PID"; }
live_mover() {
    bg mover sleep 30
    MOVER=$!
    echo "$MOVER" >"$PID"
}
# an ended run's pid while a starting run's takeFor holds the pid lock: the holder lets go half a second after the step
# logs its cleanup, and notes in $T/seen whether mover.pid was still there then
CLEANING='Cleaning leftover lock/stop files...'
held_lock() {
    ended_pid
    rm -f "$T/held" "$T/seen"
    : >"$MOVER_LOG"
    # shellcheck disable=SC2016 # the holder expands its own arguments
    flock "$PID.lock" bash -c 'touch "$1/held"
        for _ in {1..600}; do grep -qF -- "$4" "$3" && break; sleep 0.05; done
        sleep 0.5
        [ -e "$2" ] && echo there >"$1/seen"' _ "$T" "$PID" "$MOVER_LOG" "$CLEANING" &
    HOLDER=$!
    for _ in {1..100}; do [ -e "$T/held" ] && return; sleep 0.05; done
    echo "test_install.sh: flock never took $PID.lock" >&2
    exit 2
}
# pid_cases <run> <step> [arg]...: <run> <case> [arg]... on each mover.pid above
pid_cases() {
    local run=$1 step=$2
    shift 2
    SETUP=ended_pid
    "$run" "$step, a mover.pid an ended run left, no run alive" "$@"
    gone "$PID"
    SETUP=live_mover
    "$run" "$step, a mover.pid naming a running mover, no run of the plugin alive" "$@"
    check "mover.pid still names the mover" "$MOVER" "$(cat "$PID" 2>&1)"
    kill "$MOVER"
    wait "$MOVER" 2>/dev/null
    SETUP=held_lock
    "$run" "$step, a mover.pid an ended run left while a starting run holds the pid lock" "$@"
    wait "$HOLDER"
    check "the step waited for the lock: mover.pid was there when the run let go" there "$(cat "$T/seen" 2>&1)"
    gone "$PID"
    unset SETUP
    rm -f "$PID"
}
PATH=$T/remove.bin:$PATH pid_cases run_step "the install step" '' 'logging="yes"' 'version="2026.01.01"'

CASE="the step without cfg.sh"
rm -rf /boot/config
mkdir -p "${CFG%/*}"
printf '%s\n' 'logging="yes"' 'version="2026.01.01"' >"$CFG"
mv /usr/local/emhttp/plugins/ca.mover.tuning/cfg.sh "$T/cfg.sh.away"
(cd "$T/cwd" && bash "$T/post_install.sh") >"$MOVER_LOG" 2>"$T/err"
rc=$?
mv "$T/cfg.sh.away" /usr/local/emhttp/plugins/ca.mover.tuning/cfg.sh
check "it stops, and says why" "1|1" "$rc|$(grep -c 'cfg\.sh' "$T/err")"
check "the config is as it was" "$(printf '%s\n' 'logging="yes"' 'version="2026.01.01"')" "$(cat "$CFG")"

printf '#!/bin/sh\necho "removepkg $*" >>%q\n' "$T/install.calls" >"$T/remove.bin/removepkg"
chmod 755 "$T/remove.bin/removepkg"
# run_remove <case>: the plg's remove step, the plugin's files in place; its output is the log
run_remove() {
    CASE=$1
    local rc
    rm -rf /usr/local/emhttp/plugins/ca.mover.tuning
    cp -r "$PLUGIN" /usr/local/emhttp/plugins/
    [ -z "${SETUP:-}" ] || "$SETUP"
    (cd "$T/cwd" && PATH=$T/remove.bin:$PATH bash "$T/remove.sh") >"$MOVER_LOG" 2>"$T/err"
    rc=$?
    check "the step exited 0" 0 "$rc"
    check "stderr held nothing" "" "$(cat "$T/err")"
}

rm -rf /boot/config "${RECORD%/*}" "${FLASH%/*}"
mkdir -p "${CFG%/*}" "${RECORD%/*}" "${FLASH%/*}"
printf 'logging="yes"\n' >"$CFG"
for f in "$RECORD" "$RECORD.changes" "$FLASH" "$FLASH.tmp" "$FLASH.bad" "${FLASH%/*}/old-copies.txt" "${FLASH%/*}/old-copies.txt.tmp" \
    "$UNTRUSTED"; do : >"$f"; done
run_remove "the remove step deletes the sync record, its copies and the list of old copies on the flash drive and both folders, and keeps the settings"
check "the settings are all that stays in the config folder" "${CFG##*/}" "$(ls -A "${CFG%/*}")"
check "the record's folder is gone" no "$([ -e "${RECORD%/*}" ] && echo yes || echo no)"
check "the folder's mark is gone" no "$([ -e "$UNTRUSTED" ] && echo yes || echo no)"
check "the copies' folder is gone" no "$([ -e "${FLASH%/*}" ] && echo yes || echo no)"

COPIES=$(sed -n 's/^COPIES_DIR=//p' "$AM")
[ -n "$COPIES" ] || { echo "test_install.sh: no COPIES_DIR read from $AM" >&2; exit 2; }
log_lacks 'Copies of synchronized files stay'
mkdir -p "/mnt/disk1/$COPIES/sh/d e" "/mnt/fast/$COPIES/sh" "/mnt/disk2/$COPIES/sh"
: >"/mnt/disk1/$COPIES/sh/d e/a.txt"
: >"/mnt/fast/$COPIES/sh/b.txt"
ln -s disk1 /mnt/user
run_remove "the remove step keeps the synchronized copies and names each folder that holds some"
check "the folders named" "$(printf '  %s\n' "/mnt/disk1/$COPIES" "/mnt/fast/$COPIES")" "$(grep '^  /mnt/' "$MOVER_LOG")"
log_count 1 'Copies of synchronized files stay in these folders'
check "the copies stay" "/mnt/disk1/$COPIES/sh/d e/a.txt /mnt/fast/$COPIES/sh/b.txt" "$(find /mnt/disk1 /mnt/disk2 /mnt/fast -type f | LC_ALL=C sort | paste -sd' ')"
rm -rf /mnt/user /mnt/disk1 /mnt/disk2 /mnt/fast

mkdir -p "${FLASH%/*}"
: >"${FLASH%/*}/other"
: >"$FLASH"
run_remove "the remove step deletes the copy on the flash drive and keeps its folder when it holds another file"
check "the other file stays" other "$(ls -A "${FLASH%/*}")"
rm -rf "${FLASH%/*}"

rm -rf "$T/elsewhere"
mkdir -p "$T/elsewhere"
: >"$T/elsewhere/x"
ln -s "$T/elsewhere" "${RECORD%/*}"
run_remove "the remove step keeps a record folder that is a link"
check "the link and what it points to stay" "x" "$(ls -A "${RECORD%/*}/")"
rm -rf "${RECORD%/*}"
mkdir -m 700 "${RECORD%/*}"
: >"$RECORD"
chown 4242 "${RECORD%/*}"
: >"$UNTRUSTED"
run_remove "the remove step keeps a record folder someone else made, and removes its mark"
check "the folder and its file stay" "${RECORD##*/}" "$(ls -A "${RECORD%/*}")"
check "the folder's mark is gone" no "$([ -e "$UNTRUSTED" ] && echo yes || echo no)"

pid_cases run_remove "the remove step"

# remove_without_cfg <case>: the remove step with every file of the plugin in place but cfg.sh
remove_without_cfg() {
    CASE=$1
    local rc
    rm -rf /usr/local/emhttp/plugins/ca.mover.tuning "$T/install.calls"
    cp -r "$PLUGIN" /usr/local/emhttp/plugins/
    rm /usr/local/emhttp/plugins/ca.mover.tuning/cfg.sh
    (cd "$T/cwd" && PATH=$T/remove.bin:$PATH bash "$T/remove.sh") >"$MOVER_LOG" 2>"$T/err"
    rc=$?
    check "the step exited 0, and stderr names cfg.sh" "0|1" "$rc|$(grep -c 'cfg\.sh' "$T/err")"
    check "the step ran to its end: removepkg and update_cron were called" \
        "$(printf '%s\n' "removepkg ca.mover.tuning-$VERSION-x86_64-1" update_cron)" "$(cat "$T/install.calls" 2>/dev/null)"
}
NOT_CHECKED="cfg.sh could not be loaded, so /var/run/mover.pid was not checked and stays as it is."
ended_pid
remove_without_cfg "the remove step without cfg.sh, a mover.pid an ended run left"
check "mover.pid still names that pid" "$ENDED" "$(cat "$PID" 2>&1)"
log_has "$NOT_CHECKED"
rm -f "$PID"
remove_without_cfg "the remove step without cfg.sh, no mover.pid"
log_lacks "$NOT_CHECKED"

finish
