#!/bin/bash
# shellcheck disable=SC2034 # LOGLEVEL is read by age_mover's functions
# getMoverSettings on a hand-edited config: a number it cannot use is logged and ignored. A threshold or log age then
# reads as if left empty (on a share, the global value); a size limit, filter or Move All is off.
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

# global <key> <value> <VAR> <VAR's value> <regex> <log lines> [key value]...: the global settings, key as given, plus
# the extra keys; the log lines are those matching the regex
global() {
    local key=$1 value=$2 var=$3 want=$4 re=$5 lines=$6
    shift 6
    STARTED=$((STARTED + 1))
    unset "$var"
    begin "$key \"$value\"" "$@" "$key" "$value"
    counter "$var" "$want"
    check "log lines matching $re" "$lines" "$(log | grep -E -- "$re")"
    quiet
    ENDED=$((ENDED + 1))
}
MOV='[Mm]oving threshold' FRE='[Ff]reeing threshold' FIL='[Ff]illup threshold' ALL='[Mm]ove [Aa]ll' AGE_RE='^Age[: ]'
global movingThreshold 08 MOVINGPCTTHRESHOLD 8 "$MOV" 'Using global (cache:yes) moving threshold: 8 %'
global movingThreshold 100 MOVINGPCTTHRESHOLD 100 "$MOV" 'Using global (cache:yes) moving threshold: 100 %'
global movingThreshold "" MOVINGPCTTHRESHOLD 85 "$MOV" 'Using global (cache:yes) moving threshold: 85 %'
global movingThreshold abc MOVINGPCTTHRESHOLD 85 "$MOV" \
    $'Moving threshold "abc" is not a whole number from 0 to 100: ignored\nUsing global (cache:yes) moving threshold: 85 %'
check "the config keeps it, as it keeps an empty one" 'movingThreshold="abc"' "$(grep '^movingThreshold=' "$T/cfg")"
global movingThreshold 101 MOVINGPCTTHRESHOLD 85 "$MOV" \
    $'Moving threshold "101" is not a whole number from 0 to 100: ignored\nUsing global (cache:yes) moving threshold: 85 %'
global freeingThreshold 1.5 FREEINGPCTLIMIT 25 "$FRE" \
    $'Freeing threshold "1.5" is not a whole number from 0 to 100: ignored\nUsing global (cache:yes) freeing threshold: 25 %'
check "the config holds the default, as for an empty one" 'freeingThreshold="25"' "$(grep '^freeingThreshold=' "$T/cfg")"
global freeingThreshold 05 FREEINGPCTLIMIT 5 "$FRE" 'Using global (cache:yes) freeing threshold: 5 %'
global fillupThreshold 09 PREFER_FILLUPPCTLIMIT 9 "$FIL" 'Using global (cache:prefer) fillup threshold: 9 %'
global fillupThreshold -5 PREFER_FILLUPPCTLIMIT 95 "$FIL" \
    $'Fillup threshold "-5" is not a whole number from 0 to 100: ignored\nUsing global (cache:prefer) fillup threshold: 95 %'
check "the config holds the default, as for an empty one" 'fillupThreshold="95"' "$(grep '^fillupThreshold=' "$T/cfg")"
NEVER='Warning: Move All from Primary->Secondary shares is on without a percentage, so it never moves all files'
global omoverthresh abc OMOVERTHRESH "" "$ALL" \
    $'Move All threshold "abc" is not a whole number from 0 to 100: ignored\n'"$NEVER" omovercfg yes
global omoverthresh "" OMOVERTHRESH "" "$ALL" "$NEVER" omovercfg yes
global omoverthresh 08 OMOVERTHRESH 8 "$ALL" 'Primary threshold to Move all Primary->Secondary shares to secondary: 8 %' omovercfg yes
global daysold "" AGE 0 "$AGE_RE" 'Age "" is not Auto or a whole number of days: no age filter' age yes
global daysold -5 AGE 0 "$AGE_RE" 'Age "-5" is not Auto or a whole number of days: no age filter' age yes
global daysold abc AGE 0 "$AGE_RE" 'Age "abc" is not Auto or a whole number of days: no age filter' age yes
global daysold 08 AGE 8 "$AGE_RE" 'Age: 8' age yes
global daysold -1 AGE -1 "$AGE_RE" 'Age: Automatic (smart caching)' age yes
global daysold -01 AGE -1 "$AGE_RE" 'Age: Automatic (smart caching)' age yes
global sparsnessv "1'x" SPARSENESS 0 '[Ss]parseness' \
    $'Sparseness "1\'x" is not a whole number of tenths: no sparseness filter' sparsnessf yes
global sparsnessv 08 SPARSENESS 8 '[Ss]parseness' 'Sparseness supplied: 8' sparsnessf yes
global sparsnessv 0 SPARSENESS 0 '[Ss]parseness' '' sparsnessf yes
global logfilesDaysold abc LOGFILESAGE 5 '^Log files' $'Log files delete age "abc" is not a whole number from 0 to 9999999: '\
$'ignored\nLog files delete age: defaulting to 5 days'
check "the config holds the default, as for an empty one" 'logfilesDaysold="5"' "$(grep '^logfilesDaysold=' "$T/cfg")"
global logfilesDaysold 08 LOGFILESAGE 8 '^Log files' 'Log files delete age: 8 days'
global listfilesDaysold -5 LISTFILESAGE 10 '^List files' $'List files delete age "-5" is not a whole number from 0 to 9999999: '\
$'ignored\nList files delete age: defaulting to 10 days'
global listfilesDaysold "" LISTFILESAGE 10 '^List files' 'List files delete age: defaulting to 10 days'

# share <cache mode> <VAR> <VAR's value> <regex> <log lines> <key value>...: the global settings below, then a share in
# that cache mode with its own keys as given; the log lines are the share's, those matching the regex
SHARE_GLOBAL=(movingThreshold 70 freeingThreshold 30 fillupThreshold 90 omovercfg yes omoverthresh 80 age yes daysold 30
    sparsnessf yes sparsnessv 5 sizef yes sizeinM 5)
share() {
    local mode=$1 var=$2 want=$3 re=$4 lines=$5
    shift 5
    STARTED=$((STARTED + 1))
    begin "a cache:$mode share's $*" "${SHARE_GLOBAL[@]}"
    mkdir -p "$T/shareOverrideConfig"
    printf '%s="%s"\n' "$@" >"$T/shareOverrideConfig/sh.cfg"
    : >"$MOVER_LOG"
    getMoverSettings "$T/shareOverrideConfig/sh.cfg" "$mode" >/dev/null 2>"$T/setting.err"
    counter "$var" "$want"
    check "log lines matching $re" "$lines" "$(log | grep -E -- "$re")"
    quiet
    ENDED=$((ENDED + 1))
}
share yes SIZE 5 'Move Size' 'Move Size supplied: 5 MiB' sizef yes sizeinM ""
share yes SIZE 0 'Move Size' 'Move Size "abc" is not a whole number of MiB: no move size limit' sizef yes sizeinM abc
share yes MOVINGPCTTHRESHOLD 70 "$MOV" 'Moving threshold "abc" is not a whole number from 0 to 100: ignored' movingThreshold abc
share yes MOVINGPCTTHRESHOLD 8 "$MOV" 'Using share (cache:yes) moving threshold: 8 %' movingThreshold 08
share yes FREEINGPCTLIMIT 30 "$FRE" 'Freeing threshold "101" is not a whole number from 0 to 100: ignored' freeingThreshold 101
check "the share's config keeps it: only the global one gets the default" 'freeingThreshold="101"' \
    "$(grep '^freeingThreshold=' "$T/shareOverrideConfig/sh.cfg")"
share prefer PREFER_FILLUPPCTLIMIT 90 "$FIL" 'Fillup threshold "1.5" is not a whole number from 0 to 100: ignored' \
    fillupThreshold 1.5
share yes OMOVERTHRESH "" "$ALL" $'Move All threshold "abc" is not a whole number from 0 to 100: ignored\n'"$NEVER" \
    omovercfg yes omoverthresh abc
share yes AGE 0 "$AGE_RE" 'Age "abc" is not Auto or a whole number of days: no age filter' age yes daysold abc
share yes AGE 30 "$AGE_RE" 'Age: 30' age yes daysold ""
share yes SPARSENESS 0 '[Ss]parseness' 'Sparseness "abc" is not a whole number of tenths: no sparseness filter' \
    sparsnessf yes sparsnessv abc

CASE=test_settings.sh
check "every case ran to its end" "$STARTED" "$ENDED"
rm -rf /boot/config
finish
