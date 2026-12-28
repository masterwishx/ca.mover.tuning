#!/bin/bash
# shellcheck disable=SC2034 # LOGLEVEL is read by age_mover's functions
# getMoverSettings on a hand-edited config: a number it cannot use is logged and ignored. A threshold or log age then
# reads as if left empty (on a share, the global value); a size limit, filter or Move All is off. Spaces around the quotes go.
. "$(dirname "$0")/lib.sh"
ident_cfg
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
global ignoreSymlinks "" IGNORESYMLINKS no 'Symbolic Links' 'No Ignore Symbolic Links argument provided, defaulting to no'
check "the config holds the default" 'ignoreSymlinks="no"' "$(grep '^ignoreSymlinks=' "$T/cfg")"
SC='[Ss]tale copies'
global removeStaleCopies "" REMOVESTALECOPIES yes "$SC" 'No Remove stale copies argument provided, defaulting to yes'
check "the config holds the default" 'removeStaleCopies="yes"' "$(grep '^removeStaleCopies=' "$T/cfg")"
global removeStaleCopies yes REMOVESTALECOPIES yes "$SC" ''
global removeStaleCopies no REMOVESTALECOPIES no "$SC" 'Remove stale copies on Secondary: no'
global removeStaleCopies run-once REMOVESTALECOPIES run-once "$SC" 'Remove stale copies on Secondary: run-once'
counter RUN_ONCE_READ ""
global removeStaleCopies "y es" REMOVESTALECOPIES no "$SC" \
    'Remove stale copies on Secondary "y es" is not yes, no or run-once: no copy is removed'
check "the config keeps it" 'removeStaleCopies="y es"' "$(grep '^removeStaleCopies=' "$T/cfg")"
STARTED=$((STARTED + 1))
begin "removeStaleCopies in a share override" removeStaleCopies yes
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' 'removeStaleCopies="no"' >"$T/shareOverrideConfig/sh.cfg"
getMoverSettings "$T/shareOverrideConfig/sh.cfg" yes >/dev/null 2>"$T/setting.err"
counter REMOVESTALECOPIES yes
quiet
rm -rf "$T/shareOverrideConfig"
ENDED=$((ENDED + 1))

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

# cfg drops spaces and a CRLF line's \r around the quotes; inside them a value stays as written, as the pages read it
global age "yes " AGE 0 "$AGE_RE" 'Age: yes  = 0 ; daysold: 30' daysold 30
global movingThreshold " 80" MOVINGPCTTHRESHOLD 85 "$MOV" \
    $'Moving threshold " 80" is not a whole number from 0 to 100: ignored\nUsing global (cache:yes) moving threshold: 85 %'
global filelistv " /mnt/user/skip.txt " SKIPFILESLIST /mnt/user/skip.txt '^Skip file list' \
    'Skip file list: /mnt/user/skip.txt' filelistf yes
check "the config keeps the path as written" 'filelistv=" /mnt/user/skip.txt "' "$(grep '^filelistv=' "$T/cfg")"
STARTED=$((STARTED + 1))
begin 'filelistv = " /mnt/user/a&b|[c].txt " (spaced key, sed characters): the path read trimmed, the config untouched' \
    filelistf yes
sed -i '/^filelistv=/d' "$T/cfg"
printf '\n%s\n' 'filelistv = " /mnt/user/a&b|[c].txt "' >>"$T/cfg"
cp "$T/cfg" "$T/cfg.want"
unset SKIPFILESLIST
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
counter SKIPFILESLIST '/mnt/user/a&b|[c].txt'
check "the config is as it was" "" "$(cmp "$T/cfg.want" "$T/cfg" 2>&1)"
rm -f "$T/cfg.want"
quiet
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin 'spaces around the quotes: age= "yes" ' daysold 30
sed -i '/^age=/d' "$T/cfg"
printf '\n%s\n' 'age= "yes" ' >>"$T/cfg"
unset AGE
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
counter AGE 30
quiet
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin 'testmode="yes" on a last line without its newline'
sed -i '/^testmode=/d' "$T/cfg"
printf '\n%s' 'testmode="yes"' >>"$T/cfg"
unset TESTMODE
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
counter TESTMODE yes
check "the config keeps it" 'testmode="yes"' "$(grep '^testmode=' "$T/cfg")"
quiet
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin "a config with CRLF line ends" movingThreshold 70 age yes daysold 30 testmode yes
sed -i 's/$/\r/' "$T/cfg"
unset MOVINGPCTTHRESHOLD AGE TESTMODE
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
counter MOVINGPCTTHRESHOLD 70
counter AGE 30
counter TESTMODE yes
quiet
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin "a CRLF config with a path that is not UTF-8, read in a UTF-8 locale" filelistf yes filelistv $'/mnt/user/\xe9.txt'
sed -i 's/$/\r/' "$T/cfg"
unset SKIPFILESLIST
LC_ALL=C.UTF-8
[[ $'\xc3\xa9' =~ ^.$ ]] && utf8=yes || utf8=no
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
unset LC_ALL
check "the shell was in a UTF-8 locale" yes "$utf8"
counter SKIPFILESLIST $'/mnt/user/\xe9.txt'
quiet
ENDED=$((ENDED + 1))

# a value of only spaces reads as unset and takes the default, as before the reads were quoted
global testmode " " TESTMODE no '^No Test Mode' 'No Test Mode argument provided, defaulting to no'
check "the config holds the default" 'testmode="no"' "$(grep '^testmode=' "$T/cfg")"
global moveEmptyFolders " " MOVE_EMPTY_FOLDERS yes '^No Move empty' 'No Move empty folders argument provided, defaulting to yes'

# a switch set to "y es", a hand edit no page writes, reads as not yes with no bash error on stderr
global age "y es" AGE 0 "$AGE_RE" 'Age: y es = 0 ; daysold: 30' daysold 30
global testmode "y es" TESTMODE "y es" 'Test Mode' ''
# switch <key> <VAR> <VAR's value> [key value]...: the key set to "y es", plus the extra keys (what Yes would use)
switch() {
    STARTED=$((STARTED + 1))
    unset "$2"
    begin "$1 \"y es\"" "${@:4}" "$1" "y es"
    counter "$2" "$3"
    quiet
    ENDED=$((ENDED + 1))
}
switch omovercfg OMOVERTHRESH "" omoverthresh 50
switch cleanFolders CLEANFOLDERS "y es"
switch cleanDatasets CLEANDATASETS "y es"
switch ctime CTIME "y es"
switch atime ATIME "y es"
switch enableTurbo ENABLETURBO "y es"
switch filelistf SKIPFILESLIST "" filelistv /x
switch filetypesf SKIPFILETYPES "" filetypesv .tmp
switch ignoreHidden IGNOREHIDDENFILES "y es"
switch ignoreSymlinks IGNORESYMLINKS "y es"
switch rebalanceShares REBALANCESHARES "y es"
switch sizef SIZE 0 sizeinM 5
switch sparsnessf SPARSENESS 0 sparsnessv 5
switch notify NOTIFY "y es"
switch movefilesTool MOVE_FILES_TOOL "y es"
switch moveEmptyFolders MOVE_EMPTY_FOLDERS "y es"
switch synchronizeCache SYNCHRONIZECACHE "y es" sizefSync yes
switch resynchronizeCache RESYNCHRONIZECACHE "y es" sizefSync yes
switch sizefSync SYNC_SIZE 0 sizeinMSync 5
switch debuglogging DEBUGLEVEL 0
switch logging LOGLEVEL 0

# keyed <case> <sed script> <AGE>: the case's config, the sed script applied, read again; a key reads as the pages read it:
# spaces around it, or a BOM before the first one, do not count, and the last one counts
keyed() {
    STARTED=$((STARTED + 1))
    begin "$1" daysold 30
    sed -i "$2" "$T/cfg"
    unset AGE
    getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
    counter AGE "$3"
    quiet
    ENDED=$((ENDED + 1))
}
keyed 'age = "yes"' 's/^age=.*/age = "yes"/' 30
keyed 'age="yes" after a tab' 's/^age=.*/\tage="yes"/' 30
keyed 'age="yes" as the first line, after a BOM' '/^age=/d; 1s/^/\xef\xbb\xbfage="yes"\n/' 30
keyed 'age="no", then age="yes" further down' "s/^age=.*/age=\"no\"/; \$a age=\"yes\"" 30
keyed 'age="yes", then age="no" further down' "s/^age=.*/age=\"yes\"/; \$a age=\"no\"" 0
# blank <case> <sed script>: a blank age, read twice in a UTF-8 locale, is set to its default once
blank() {
    STARTED=$((STARTED + 1))
    begin "$1, read twice in a UTF-8 locale, is set to its default once"
    sed -i "$2" "$T/cfg"
    LC_ALL=C.UTF-8
    [[ $'\xc3\xa9' =~ ^.$ ]] && utf8=yes || utf8=no
    getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
    getMoverSettings "$T/cfg" >/dev/null 2>>"$T/setting.err"
    unset LC_ALL
    check "the shell was in a UTF-8 locale" yes "$utf8"
    check "the age lines" 'age="no"' "$(LC_ALL=C grep -a '^\('$'\xef\xbb\xbf''\)\?[[:space:]]*age[[:space:]]*=' "$T/cfg")"
    quiet
    ENDED=$((ENDED + 1))
}
blank 'age = ""' 's/^age=.*/age = ""/'
blank 'age="" as the first line, after a BOM' '/^age=/d; 1s/^/\xef\xbb\xbfage=""\n/'
CASE="a share without an override file"
check "not active, and nothing on stderr" "1|" "$(err=$(overrideActive "$T/overrides/none.cfg" 2>&1); echo "$?|$err")"

# the log settings age_mover reads when it starts, before getMoverSettings: logging and debug levels, the log folder
STARTED=$((STARTED + 1))
begin "an unquoted logging=fileOnly, a spaced debuglogging and loggingFolder, read at the start"
sed -i 's/^logging=.*/logging=fileOnly/; s/^debuglogging=.*/ debuglogging = "yes"/; s|^loggingFolder=.*|loggingFolder = "/mnt/user/logs"|' \
    "$T/cfg"
check "log level, debug level, log folder" "2 1 /mnt/user/logs" \
    "$(getLogSettings 2>&1; echo "$LOGLEVEL $DEBUGLEVEL $CONFIGLOGFOLDER")"
ENDED=$((ENDED + 1))
# log_level <logging> <debuglogging> <log level> <debug level> <log lines> [stdout lines]: the two set as given (both
# empty: removed), read at the start and by getMoverSettings as a run reads them: the same levels from both, and the lines
# about them in the mover log and on stdout (syslog under cron; the log lines unless given)
log_level() {
    local name="logging \"$1\", debuglogging \"$2\""
    [ -n "$1$2" ] || name="logging and debuglogging removed"
    STARTED=$((STARTED + 1))
    begin "$name: the same levels at the start and later"
    sed -i '/^logging=/d; /^debuglogging=/d' "$T/cfg"
    [ -z "$1" ] || printf '\nlogging="%s"' "$1" >>"$T/cfg"
    [ -z "$2" ] || printf '\ndebuglogging="%s"' "$2" >>"$T/cfg"
    check "log and debug levels at the start" "$3 $4" "$(getLogSettings 2>&1; echo "$LOGLEVEL $DEBUGLEVEL")"
    getLogSettings
    : >"$MOVER_LOG"
    getMoverSettings "$T/cfg" >"$T/stdout" 2>"$T/setting.err"
    check "log and debug levels from getMoverSettings" "$3 $4" "$LOGLEVEL $DEBUGLEVEL"
    check "the mover log's lines about logging" "$5" "$(log | grep -F 'Logging')"
    check "stdout's lines about logging" "${6-$5}" "$(grep -F 'Logging' "$T/stdout")"
    rm -f "$T/stdout"
    quiet
    ENDED=$((ENDED + 1))
}
W='is not no, yes or fileOnly: read as No'
log_level yes yes 1 1 $'Logging: yes\nDebug Logging: yes'
log_level fileOnly fileOnly 2 2 $'Logging: fileOnly\nDebug Logging: fileOnly' ''
log_level no no 0 0 ''
# a value the settings page does not write reads as No, as the page shows it; a line says so (for logging, even though
# logging is then off)
log_level Yes Yes 0 0 "Logging \"Yes\" $W"
log_level "y es" "y es" 0 0 "Logging \"y es\" $W"
log_level yes Yes 1 0 $'Logging: yes\nDebug Logging "Yes" '"$W"$'\nDebug Logging: Yes'
log_level "" "" 1 0 $'No Logging argument provided, defaulting to yes\nNo Debug Logging argument provided, defaulting to no'

# the CLI's age_mover, a link in /usr/local/sbin, finds cfg.sh beside the script it links to
STARTED=$((STARTED + 1))
CASE="age_mover --help through a link, its version line spaced"
mkdir -p /boot/config/plugins/ca.mover.tuning
printf '%s\n' ' version = "2026.12.03"' >/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
ln -sf "$PLUGIN/age_mover" "$T/bin/age_mover"
check "the first line" "Mover Tuning Plugin version 2026.12.03" "$(age_mover --help 2>/dev/null | head -n 1)"
rm -f "$T/bin/age_mover"
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
CASE="age_mover without cfg.sh beside it"
mkdir -p "$T/lone"
cp "$PLUGIN/age_mover" "$T/lone/"
check "it stops before its command, and says why" "|1|cfg.sh" \
    "$("$T/lone/age_mover" --help 2>"$T/lone/err"; echo "|$?|$(grep -o 'cfg\.sh' "$T/lone/err" | head -n 1)")"
rm -rf "$T/lone"
ENDED=$((ENDED + 1))

# cfg_set writes the new config beside the old and renames it into place, so a run reading it meanwhile still finds the key
STARTED=$((STARTED + 1))
CASE="cfg_set keeps the config's mode"
printf 'testmode="no"\n' >"$T/set.cfg"
chmod 640 "$T/set.cfg"
cfg_set "$T/set.cfg" testmode yes
check "the config" 'testmode="yes"' "$(cat "$T/set.cfg")"
check "its mode" 640 "$(stat -c %a "$T/set.cfg")"
rm -f "$T"/set.cfg*
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
CASE="cfg_set whose write fails after dropping the old line"
# 2050 bytes: without its 14-byte testmode line the rest fits a 2048-byte limit, and with the 15-byte new one it does not
{ printf 'testmode="no"\n'; printf 'pad="%s"\n' "$(head -c 2029 /dev/zero | tr '\0' a)"; } >"$T/set.cfg"
check "the config's size" 2050 "$(stat -c %s "$T/set.cfg")"
cp "$T/set.cfg" "$T/set.want"
check "cfg_set's status" "1|" "$( (trap '' XFSZ; ulimit -f 2; cfg_set "$T/set.cfg" testmode yes 2>/dev/null); echo "$?|")"
check "the config is as it was" "" "$(cmp "$T/set.want" "$T/set.cfg" 2>&1)"
check "no temporary file is left" "set.cfg set.want" "$(cd "$T" && echo set.*)"
rm -f "$T"/set.*
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
CASE="cfg_set on a missing config"
check "cfg_set's status" 1 "$(cfg_set "$T/set.cfg" testmode yes 2>/dev/null; echo "$?")"
check "it creates nothing" "set.*" "$(cd "$T" && echo set.*)"
ENDED=$((ENDED + 1))

# run_once <case> <config, printf %b> <config after, printf %b> <log lines>: the end of a run that read both settings
# of that config as Run once
run_once() {
    STARTED=$((STARTED + 1))
    begin "run-once reset: $1"
    printf '%b' "$2" >"$T/ro.cfg"
    RUN_ONCE_READ="$T/ro.cfg|rebalanceShares"$'\n'"$T/ro.cfg|resynchronizeCache"$'\n'
    resetRunOnceMoverSettings >/dev/null 2>"$T/setting.err"
    check "the config after" "$(printf '%b' "$3" | od -c)" "$(od -c "$T/ro.cfg")"
    check "log lines naming run-once" "$4" "$(log | grep -F 'run-once')"
    quiet
    ENDED=$((ENDED + 1))
}
R="in $T/ro.cfg"
run_once 'both, as the page writes them' 'rebalanceShares="run-once"\nage="yes"\nresynchronizeCache="run-once"\n' \
    'age="yes"\nrebalanceShares="no"\nresynchronizeCache="no"\n' \
    "Reset rebalanceShares from 'run-once' to 'no' $R"$'\n'"Reset resynchronizeCache from 'run-once' to 'no' $R"
run_once 'unquoted' 'rebalanceShares=run-once\nage="yes"\n' 'age="yes"\nrebalanceShares="no"\n' \
    "Reset rebalanceShares from 'run-once' to 'no' $R"
run_once 'a spaced key after a BOM' '\xef\xbb\xbf resynchronizeCache = "run-once" \nage="yes"\n' 'age="yes"\nresynchronizeCache="no"\n' \
    "Reset resynchronizeCache from 'run-once' to 'no' $R"
run_once 'the last of two lines is Run once' 'rebalanceShares="yes"\nrebalanceShares="run-once"\n' 'rebalanceShares="no"\n' \
    "Reset rebalanceShares from 'run-once' to 'no' $R"
run_once 'the last of two lines is Yes' 'rebalanceShares="run-once"\nrebalanceShares="yes"\n' \
    'rebalanceShares="run-once"\nrebalanceShares="yes"\n' ''
run_once 'run-once as another setting'"'"'s value' 'filelistv="run-once"\nfilelistf="/mnt/user/run-once"\nrebalanceShares="no"\n' \
    'filelistv="run-once"\nfilelistf="/mnt/user/run-once"\nrebalanceShares="no"\n' ''
run_once 'nothing on Run once' 'rebalanceShares="no"\nresynchronizeCache="yes"' 'rebalanceShares="no"\nresynchronizeCache="yes"' ''
STARTED=$((STARTED + 1))
begin "run-once reset: a config the run cannot write"
{
    echo 'rebalanceShares="run-once"'
    for i in $(seq 100); do echo "# line $i, so the config outgrows the file size limit below"; done
} >"$T/ro.cfg"
cp "$T/ro.cfg" "$T/ro.want"
: >"$T/ro.log"
# a limit above the fresh log's size but below the config's: writing the config fails, as on a full or read-only flash
(
    trap '' XFSZ
    ulimit -f 2
    # read twice, as the run reads the global config again after each share override: one try, one log line
    RUN_ONCE_READ="$T/ro.cfg|rebalanceShares"$'\n'"$T/ro.cfg|rebalanceShares"$'\n'
    MOVER_LOG=$T/ro.log resetRunOnceMoverSettings
) >/dev/null 2>"$T/setting.err"
check "the config is unchanged" "" "$(cmp "$T/ro.want" "$T/ro.cfg" 2>&1)"
check "log lines naming run-once" "Could not reset rebalanceShares from 'run-once' to 'no' $R (File too large), so it runs again next time" \
    "$(MOVER_LOG=$T/ro.log log | grep -F 'run-once')"
quiet
rm -f "$T"/ro.*
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "run-once reset: both read as Run once by the run" rebalanceShares run-once resynchronizeCache run-once
RUN_ONCE_READ=""
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
: >"$MOVER_LOG"
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
check "the config reads No for both" "no no" "$(cfg_read "$T/cfg" rebalanceShares) $(cfg_read "$T/cfg" resynchronizeCache)"
check "log lines naming run-once" "Reset rebalanceShares from 'run-once' to 'no' in $T/cfg"$'\n'"Reset resynchronizeCache from 'run-once' to 'no' in $T/cfg" \
    "$(log | grep -F 'run-once')"
quiet
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin "run-once reset: Run once chosen while the run went on" rebalanceShares no
RUN_ONCE_READ=""
getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err"
sed -i 's/^rebalanceShares=.*/rebalanceShares="run-once"/' "$T/cfg"
: >"$MOVER_LOG"
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
check "the config keeps it for the next run" run-once "$(cfg_read "$T/cfg" rebalanceShares)"
check "log lines naming run-once" "" "$(log | grep -F 'run-once')"
quiet
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin "run-once reset: a share override's Run once, read by the run"
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' 'rebalanceShares="run-once"' >"$T/shareOverrideConfig/sh.cfg"
RUN_ONCE_READ=""
getMoverSettings "$T/shareOverrideConfig/sh.cfg" yes >/dev/null 2>"$T/setting.err"
: >"$MOVER_LOG"
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
check "the override reads No" no "$(cfg_read "$T/shareOverrideConfig/sh.cfg" rebalanceShares)"
check "log lines naming run-once" "Reset rebalanceShares from 'run-once' to 'no' in $T/shareOverrideConfig/sh.cfg" \
    "$(log | grep -F 'run-once')"
quiet
rm -rf "$T/shareOverrideConfig"
ENDED=$((ENDED + 1))
STARTED=$((STARTED + 1))
begin "run-once reset: each goes back to its default, in a config whose path holds a |"
printf '%s\n' 'removeStaleCopies="run-once"' 'rebalanceShares="run-once"' >"$T/r|o.cfg"
RUN_ONCE_READ="$T/r|o.cfg|removeStaleCopies"$'\n'"$T/r|o.cfg|rebalanceShares"$'\n'
resetRunOnceMoverSettings >/dev/null 2>"$T/setting.err"
check "the config after" "yes no" "$(cfg_read "$T/r|o.cfg" removeStaleCopies) $(cfg_read "$T/r|o.cfg" rebalanceShares)"
check "log lines naming run-once" "Reset rebalanceShares from 'run-once' to 'no' in $T/r|o.cfg"$'\n'"Reset removeStaleCopies from 'run-once' to 'yes' in $T/r|o.cfg" \
    "$(log | grep -F 'run-once')"
quiet
rm -f "$T/r|o.cfg"
ENDED=$((ENDED + 1))

# hold NAME: another process, HOLD_PID, takes the config lock and keeps it until $T/NAME.release is there
hold() {
    local i
    (
        exec 9>>"$MT_CFG_LOCK" && flock 9 && touch "$T/$1.held" || exit
        for ((i = 0; i < 300; i++)); do
            [ -e "$T/$1.release" ] && exit
            sleep 0.1
        done
    ) &
    HOLD_PID=$!
    for ((i = 0; i < 100; i++)); do
        [ -e "$T/$1.held" ] && return
        sleep 0.1
    done
}
STARTED=$((STARTED + 1))
begin "run-once reset: the config lock taken for 10 seconds"
printf '%s\n' 'rebalanceShares="run-once"' 'resynchronizeCache="yes"' >"$T/ro.cfg"
cp "$T/ro.cfg" "$T/ro.want"
hold ro
# resynchronizeCache: Yes chosen during the run, so it was no longer Run once
RUN_ONCE_READ="$T/ro.cfg|rebalanceShares"$'\n'"$T/ro.cfg|resynchronizeCache"$'\n'
: >"$MOVER_LOG"
resetRunOnceMoverSettings >/dev/null 2>>"$T/setting.err"
touch "$T/ro.release"
wait "$HOLD_PID"
check "the config is unchanged" "" "$(cmp "$T/ro.want" "$T/ro.cfg" 2>&1)"
check "log lines naming run-once" \
    "Could not reset rebalanceShares from 'run-once' to 'no' $R (the config lock $MT_CFG_LOCK could not be taken within 10 seconds), so it runs again next time" \
    "$(log | grep -F 'run-once')"
quiet
rm -f "$T"/ro.*
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "Defaults: waits for the config lock, then resets the config and the overrides"
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' >"$T/shareOverrideConfig/sh.cfg"
printf '%s\n' 'age="yes"' >"$T/cfg"
# updateCron.php, which reset runs through php, writes the schedules: this php records its arguments
printf '#!/bin/bash\necho "$*" >>%q\n' "$T/php.calls" >/usr/bin/php && chmod 755 /usr/bin/php
hold reset
(reset) >"$T/reset.out" 2>&1 &
RESET=$!
sleep 1
check "while the lock is taken: the config and the override" "age=\"yes\" sh.cfg" "$(cat "$T/cfg") $(ls "$T/shareOverrideConfig")"
touch "$T/reset.release"
wait "$RESET"
check "reset's status and output" "0 mover: Cleaning the configuration file to default values and removing any override configurations." \
    "$? $(cat "$T/reset.out")"
check "then: default.cfg's settings" "" "$(cmp "$PLUGIN/default.cfg" "$T/cfg" 2>&1)"
check "then: no override folder, and the schedules written" "absent -q /usr/local/emhttp/plugins/ca.mover.tuning/updateCron.php apply" \
    "$([ -e "$T/shareOverrideConfig" ] && echo present || echo absent) $(cat "$T/php.calls")"
wait
rm -f /usr/bin/php "$T"/reset.* "$T/php.calls"
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "Defaults: the config lock taken for 10 seconds"
printf '%s\n' 'age="yes"' >"$T/cfg"
# the copy another Defaults wrote while it holds the lock
printf '%s\n' 'age="no"' >"$T/cfg.new"
hold busy
(reset) >"$T/reset.out" 2>&1
RC=$?
touch "$T/busy.release"
wait
check "reset's status and output" "1 mover: Cleaning the configuration file to default values and removing any override configurations.
cfg_locked: the config lock $MT_CFG_LOCK could not be taken within 10 seconds
mover: Error: The configuration could not be locked, so nothing was reset." "$RC $(cat "$T/reset.out")"
check "the config, and the other Defaults' copy" "age=\"yes\" age=\"no\"" "$(cat "$T/cfg") $(cat "$T/cfg.new")"
rm -f "$T/cfg.new" "$T"/reset.* "$T"/busy.*
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "Defaults: default.cfg cannot be copied"
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' >"$T/shareOverrideConfig/sh.cfg"
printf '%s\n' 'age="yes"' >"$T/cfg"
(MOVERTUNING_DEFAULT_CFGFILE=$T/none.cfg reset) >"$T/reset.out" 2>&1
check "reset's status and output" "1 mover: Cleaning the configuration file to default values and removing any override configurations.
cp: cannot stat '$T/none.cfg': No such file or directory
mover: Error: The default configuration could not be written, so nothing was reset." "$? $(cat "$T/reset.out")"
check "the config, the override, and no copy left" "age=\"yes\" sh.cfg no copy" \
    "$(cat "$T/cfg") $(ls "$T/shareOverrideConfig") $([ -e "$T/cfg.new" ] && echo copy || echo no copy)"
rm -rf "$T/shareOverrideConfig" "$T"/reset.*
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "Defaults: the copy cannot be renamed over the config"
printf '%s\n' 'age="yes"' >"$T/cfg"
# mv, as on a flash that refuses: fails for the config alone
# shellcheck disable=SC2016 # the stand-in expands its own arguments
printf '#!/bin/bash\n[ "${*: -1}" != %q ] || { echo "mv: cannot move: Read-only file system" >&2; exit 1; }\nexec /bin/mv "$@"\n' \
    "$T/cfg" >"$T/bin/mv" && chmod 755 "$T/bin/mv"
hash -r
(reset) >"$T/reset.out" 2>&1
check "reset's status and output" "1 mover: Cleaning the configuration file to default values and removing any override configurations.
mv: cannot move: Read-only file system
mover: Error: The default configuration could not be written, so nothing was reset." "$? $(cat "$T/reset.out")"
check "the config, and no copy left" "age=\"yes\" no copy" "$(cat "$T/cfg") $([ -e "$T/cfg.new" ] && echo copy || echo no copy)"
rm -f "$T/bin/mv" "$T"/reset.*
hash -r
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "Defaults: an override folder that cannot be removed"
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' >"$T/shareOverrideConfig/sh.cfg"
printf '%s\n' 'age="yes"' >"$T/cfg"
printf '#!/bin/bash\necho "$*" >>%q\n' "$T/php.calls" >/usr/bin/php && chmod 755 /usr/bin/php
# rm, as on a flash that refuses: fails for the override folder alone
# shellcheck disable=SC2016 # the stand-in expands its own arguments
printf '#!/bin/bash\n[ "${*: -1}" != %q ] || { echo "rm: cannot remove \047%s\047: Read-only file system" >&2; exit 1; }\nexec /bin/rm "$@"\n' \
    "$T/shareOverrideConfig" "$T/shareOverrideConfig" >"$T/bin/rm" && chmod 755 "$T/bin/rm"
hash -r
(reset) >"$T/reset.out" 2>&1
check "reset's status and output" "1 mover: Cleaning the configuration file to default values and removing any override configurations.
rm: cannot remove '$T/shareOverrideConfig': Read-only file system
mover: Error: The reset did not complete, see the lines above." "$? $(cat "$T/reset.out")"
check "default.cfg's settings" "" "$(cmp "$PLUGIN/default.cfg" "$T/cfg" 2>&1)"
check "the override is still there, and the schedules written" "sh.cfg -q /usr/local/emhttp/plugins/ca.mover.tuning/updateCron.php apply" \
    "$(ls "$T/shareOverrideConfig") $(cat "$T/php.calls")"
rm -rf "$T/bin/rm" /usr/bin/php "$T/shareOverrideConfig" "$T"/reset.* "$T/php.calls"
hash -r
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "poolNames: the name of each pool config, and none without one"
rm -rf "$POOLCFG_DIR"
check "the pools with no pool folder" "" "$(poolNames)"
mkdir -p "$POOLCFG_DIR"
check "the pools with none configured" "" "$(poolNames)"
touch "$POOLCFG_DIR/cache.cfg" "$POOLCFG_DIR/fast_2.cfg" "$POOLCFG_DIR/cache.cfg.bak" "$POOLCFG_DIR/notes.txt"
check "the pools" "cache"$'\n'"fast_2" "$(poolNames | LC_ALL=C sort)"
rm -rf "$POOLCFG_DIR"
ENDED=$((ENDED + 1))

STARTED=$((STARTED + 1))
begin "a config file gone before getMoverSettings reads it: the log names it, and a short line in the notice"
getMoverSettings "$T/gone.cfg" >/dev/null 2>"$T/setting.err"
check "it returns 1" 1 "$?"
quiet
log_has "Error: Config file '$T/gone.cfg' not found."
notices "warning|Settings file $T/gone.cfg not found"
ENDED=$((ENDED + 1))

CASE=test_settings.sh
check "every case ran to its end" "$STARTED" "$ENDED"
rm -rf /boot/config
finish
