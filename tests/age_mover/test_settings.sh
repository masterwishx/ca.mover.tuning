#!/bin/bash
# shellcheck disable=SC2034 # LOGLEVEL is read by age_mover's functions
# getMoverSettings on a hand-edited config: a Move Size or Sync Size it cannot use is logged and read as no limit.
. "$(dirname "$0")/lib.sh"
# getMoverSettings reads Unraid's /boot/config/ident.cfg: a mount at /boot (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
    echo "test_settings.sh writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
mkdir -p /boot/config
printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg
# as age_mover's start sets it from the logging setting, before getMoverSettings reads that setting
LOGLEVEL=1
# an arithmetic error makes bash drop the rest of the top-level command, here a whole case: each case counts its start and end
STARTED=0 ENDED=0
# quiet: nothing on getMoverSettings' stderr; with no $T/setting.err (nothing kept it) it fails too
quiet() { check "nothing on stderr" "" "$(cat "$T/setting.err" 2>&1)"; rm -f "$T/setting.err"; }
rm -f "$T/setting.err"

# move_size <sizeinM> <SIZE> <Move Size log lines>: Move Size on, with sizeinM as given
move_size() {
    STARTED=$((STARTED + 1))
    begin "Move Size \"$1\"" sizef yes sizeinM "$1"
    counter SIZE "$2"
    check "Move Size log lines" "$3" "$(log | grep -F 'Move Size')"
    quiet
    ENDED=$((ENDED + 1))
}
move_size "" 0 'Move Size "" is not a whole number of MiB: no move size limit'
move_size 1.5 0 'Move Size "1.5" is not a whole number of MiB: no move size limit'
move_size 08 8 'Move Size supplied: 8 MiB'
move_size 000000005 5 'Move Size supplied: 5 MiB'
move_size 12345678 0 'Move Size "12345678" MiB is too large: no move size limit'
move_size 1024 1024 'Move Size supplied: 1024 MiB'

# share_size <sizeinM> <SIZE> <Move Size log lines>: a global Move Size of 5, then a share's own Move Size on, with
# sizeinM as given ("" is Use global)
share_size() {
    STARTED=$((STARTED + 1))
    begin "a share's Move Size \"$1\", global 5" sizef yes sizeinM 5
    mkdir -p "$T/shareOverrideConfig"
    printf '%s\n' 'sizef="yes"' "sizeinM=\"$1\"" >"$T/shareOverrideConfig/sh.cfg"
    unset SIZE
    : >"$MOVER_LOG"
    getMoverSettings "$T/shareOverrideConfig/sh.cfg" yes >/dev/null 2>"$T/setting.err"
    counter SIZE "$2"
    check "Move Size log lines" "$3" "$(log | grep -F 'Move Size')"
    quiet
    ENDED=$((ENDED + 1))
}
share_size "" 5 'Move Size supplied: 5 MiB'
share_size abc 0 'Move Size "abc" is not a whole number of MiB: no move size limit'

# sync_size <sizeinMSync> <SYNC_SIZE> <Sync Size log lines>: Synchronize and Sync Size on, with sizeinMSync as given
sync_size() {
    STARTED=$((STARTED + 1))
    begin "Sync Size \"$1\"" synchronizeCache yes sizefSync yes sizeinMSync "$1"
    counter SYNC_SIZE "$2"
    check "Sync Size log lines" "$3" "$(log | grep -F 'Sync Size')"
    quiet
    ENDED=$((ENDED + 1))
}
sync_size "" 0 'Sync Size "" is not a whole number of MiB: no sync size limit'
sync_size 08 8 'Sync Size supplied: 8 MiB'
sync_size 12345678 0 'Sync Size "12345678" MiB is too large: no sync size limit'

CASE=test_settings.sh
check "every case ran to its end" "$STARTED" "$ENDED"
rm -rf /boot/config
finish
