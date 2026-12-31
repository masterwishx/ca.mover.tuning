#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# The sync record: the real decideMoveActions syncs a kept file whose copy the record lacks, whatever its date, and the real
# processTheMoves notes each copy and move it verified.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/record_lib.sh"

# marked yes|no: whether the record's folder is marked as found untrusted
marked() { check "the folder's mark is there: $1" "$1" "$([ -e "$SYNC_RECORD_UNTRUSTED" ] && echo yes || echo no)"; }

begin "a file renamed after its sync is synced under its new name" synchronizeCache yes
mk cache sh/r/new.txt
old sh/r/new.txt
mkdir -p /mnt/user0/sh/r "$T/record"
cp -a /mnt/cache/sh/r/new.txt /mnt/user0/sh/r/old.txt
line_of sh/r/old.txt >"$SYNC_RECORD"
plan sh/r/new.txt
actions "sync unrecorded from primary: sh/r/new.txt"
counter TOTALFILES 1
counter TOTALPRIMARYSIZE 2
run_moves
cache_is sh sh/r sh/r/new.txt
array_is sh sh/r sh/r/new.txt sh/r/old.txt
recorded user0/sh/r/new.txt user0/sh/r/old.txt
check "the new name's line is its copy" "$(line_of sh/r/new.txt)" "$(grep -F '|user0/sh/r/new.txt' "$SYNC_RECORD")"
counter MOVEDFILES 1
counter SYNCFAILED 0

begin "a copy already on the secondary storage is recorded and left as it is" synchronizeCache yes
mk cache 'sh/a|b c.txt'
old 'sh/a|b c.txt'
copy_of 'sh/a|b c.txt'
before=$(stat -c '%i %.9Z' '/mnt/user0/sh/a|b c.txt')
plan 'sh/a|b c.txt'
actions "sync unrecorded from primary: sh/a|b c.txt"
run_moves
check "the copy is the same file, unchanged" "$before" "$(stat -c '%i %.9Z' '/mnt/user0/sh/a|b c.txt')"
check "the record is its line" "$(line_of 'sh/a|b c.txt')" "$(cat "$SYNC_RECORD")"

begin "a different file already in its place is left as it is" synchronizeCache yes
mk cache sh/c.txt
old sh/c.txt
mkdir -p /mnt/user0/sh
printf 'other\n' >/mnt/user0/sh/c.txt
plan sh/c.txt
actions "sync unrecorded from primary: sh/c.txt"
run_moves
check "the file in its place keeps its content" other "$(cat /mnt/user0/sh/c.txt)"
recorded
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/c.txt"; move it aside to synchronize "/mnt/cache/sh/c.txt"'
log_lacks 'Synchronizing'
counter SYNCCONFLICTFILES 1
counter NOTMOVEDFILES 0
counter SYNCFAILED 0
counter REMAINING_CACHE_FILES 0
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 problem: 1 files not synchronized: something else is in their place on Secondary.' \
    '• 1 files not synchronized: something else is in their place on Secondary' \
    '' "$DETAILS")"
log_has '1 files were not synchronized: something else is already in their place or on their way on the secondary storage. If Mover Tuning logs its actions, its log shows what is in the way, for up to 100 names a run.'

begin "a file that arrives in its place on the secondary storage while it is copied keeps that place" synchronizeCache yes
mk cache sh/c.txt
old sh/c.txt
plan sh/c.txt
actions "sync unrecorded from primary: sh/c.txt"
# a stand-in rsync that writes another file at the name before the real one copies
printf '#!/bin/bash\nmkdir -p /mnt/user0/sh && printf "arrived\\n" >/mnt/user0/sh/c.txt\nexec %q "$@"\n' \
    "$(PATH=${PATH#"$T/bin:"} command -v rsync)" >"$T/bin/rsync"
chmod 755 "$T/bin/rsync"
hash -r
run_moves
cache_is sh sh/c.txt
array_is sh sh/c.txt
check "the file that arrived keeps its content" arrived "$(cat /mnt/user0/sh/c.txt)"
log_has 'Not synchronized: something else arrived at "/mnt/user0/sh/c.txt" as it was copied; move it aside to synchronize "/mnt/cache/sh/c.txt"'
recorded
counter SYNCCONFLICTFILES 1
counter NOTMOVEDFILES 0
counter MOVEDFILES 0
counter SYNCFAILED 0

begin "a file that arrives in its place while it is copied and cannot be put back is named with its kept name, and nothing is recorded" \
    synchronizeCache yes
mk cache sh/c.txt
old sh/c.txt
plan sh/c.txt
printf '#!/bin/bash\nmkdir -p /mnt/user0/sh && printf "arrived\\n" >/mnt/user0/sh/c.txt\nexec %q "$@"\n' \
    "$(PATH=${PATH#"$T/bin:"} command -v rsync)" >"$T/bin/rsync"
# as on a disk gone read-only after the copy
printf '#!/bin/bash\ncase "$*" in *.ca.mover.tuning.kept*) echo "mv: cannot move: Read-only file system" >&2; exit 1 ;; esac\nexec %q "$@"\n' \
    "$(PATH=${PATH#"$T/bin:"} command -v mv)" >"$T/bin/mv"
chmod 755 "$T/bin/rsync" "$T/bin/mv"
hash -r
run_moves
rm -f "$T/bin/mv"
hash -r
check "the file that arrived keeps its content under its kept name" arrived "$(cat /mnt/user0/sh/c.txt.ca.mover.tuning.kept*)"
log_has 'Not synchronized: something else arrived at "/mnt/user0/sh/c.txt" as it was copied, and could not be put back from "/mnt/user0/sh/c.txt.ca.mover.tuning.kept'
log_has 'mv: cannot move: Read-only file system'
recorded
counter SYNCCONFLICTFILES 1
counter MOVEDFILES 0
counter SYNCFAILED 0

begin "an unrecorded sync gives the folders it copies into their source's dates, as a sync by date does" synchronizeCache yes
mk cache sh/n/f.txt
old sh/n/f.txt
touch -d 2019-06-01 /mnt/cache/sh/n /mnt/cache/sh
mkdir -p /mnt/user0/sh
touch -d 2018-01-01 /mnt/user0/sh
plan sh/n/f.txt
actions "sync unrecorded from primary: sh/n/f.txt"
run_moves
check "the folder the sync made has its source's date" "$(stat -c %y /mnt/cache/sh/n)" "$(stat -c %y /mnt/user0/sh/n 2>&1)"
check "the folder already there takes its source's date" "$(stat -c %y /mnt/cache/sh)" "$(stat -c %y /mnt/user0/sh 2>&1)"
recorded user0/sh/n/f.txt
counter SYNCFAILED 0

begin "a hardlink group's separate copies on the secondary storage become one file, with no copy kept aside" synchronizeCache yes
mk cache sh/h/a.txt
old sh/h/a.txt
ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
copy_of sh/h/a.txt sh/h/b.txt
plan sh/h/a.txt sh/h/b.txt
actions "sync unrecorded from primary: sh/h/a.txt
sync unrecorded from primary: sh/h/b.txt"
run_moves
array_is sh sh/h sh/h/a.txt sh/h/b.txt
check "the copies are one file" "$(stat -c %i /mnt/user0/sh/h/a.txt)" "$(stat -c %i /mnt/user0/sh/h/b.txt)"
recorded user0/sh/h/a.txt user0/sh/h/b.txt
log_lacks 'arrived'
counter SYNCCONFLICTFILES 0
counter SYNCFAILED 0

begin "a hardlink group's separate copies on the secondary storage, with a name too long to take the kept suffix, become one file" \
    synchronizeCache yes
# 80 characters, 240 bytes
n=$(printf '\xe6\x96\x87%.0s' {1..80})
mk cache "sh/h/$n"
old "sh/h/$n"
ln "/mnt/cache/sh/h/$n" /mnt/cache/sh/h/b.txt
copy_of "sh/h/$n" sh/h/b.txt
plan "sh/h/$n" sh/h/b.txt
actions "sync unrecorded from primary: sh/h/$n
sync unrecorded from primary: sh/h/b.txt"
# a locale whose lengths count characters
LC_ALL=C.UTF-8
run_moves
unset LC_ALL
check "the copies are one file" "$(stat -c %i "/mnt/user0/sh/h/$n")" "$(stat -c %i /mnt/user0/sh/h/b.txt)"
recorded "user0/sh/h/$n" user0/sh/h/b.txt
counter SYNCFAILED 0
counter TOOLERRORFILES 0

begin "a folder in its place on the secondary storage, which a direct write can leave, is left as it is" synchronizeCache yes
mk cache sh/c.txt
old sh/c.txt
mkdir -p /mnt/user0/sh/c.txt
plan sh/c.txt
actions "sync unrecorded from primary: sh/c.txt"
run_moves
array_is sh sh/c.txt
recorded
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/c.txt"; move it aside to synchronize "/mnt/cache/sh/c.txt"'
counter SYNCCONFLICTFILES 1

begin "a file or a link at the place of a folder on the way on the secondary storage is left as it is" synchronizeCache yes
mk cache sh/p/a.txt sh/q/b.txt
old sh/p/a.txt sh/q/b.txt
rm -rf "$T/elsewhere"
mkdir -p /mnt/user0/sh "$T/elsewhere"
printf 'other\n' >/mnt/user0/sh/p
ln -s "$T/elsewhere" /mnt/user0/sh/q
plan sh/p/a.txt sh/q/b.txt
actions "sync unrecorded from primary: sh/p/a.txt
sync unrecorded from primary: sh/q/b.txt"
run_moves
check "the file at the folder's place keeps its content" other "$(cat /mnt/user0/sh/p)"
check "the link at the folder's place stays" "$T/elsewhere" "$(readlink /mnt/user0/sh/q)"
check "nothing lands through the link" "" "$(ls -A "$T/elsewhere")"
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/p"; move it aside to synchronize "/mnt/cache/sh/p/a.txt"'
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/q"; move it aside to synchronize "/mnt/cache/sh/q/b.txt"'
log_lacks 'Synchronizing'
recorded
counter SYNCCONFLICTFILES 2
counter NOTMOVEDFILES 0
counter SYNCFAILED 0

begin "a link in its place on the secondary storage, even one to nothing, is left as it is" synchronizeCache yes
mk cache sh/d.txt
old sh/d.txt
mkdir -p /mnt/user0/sh
ln -s "$T/nothing" /mnt/user0/sh/d.txt
plan sh/d.txt
actions "sync unrecorded from primary: sh/d.txt"
run_moves
check "the link stays" "$T/nothing" "$(readlink /mnt/user0/sh/d.txt)"
check "nothing lands through the link" no "$([ -e "$T/nothing" ] && echo yes || echo no)"
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/d.txt"; move it aside to synchronize "/mnt/cache/sh/d.txt"'
log_lacks 'Synchronizing'
recorded
counter SYNCCONFLICTFILES 1
counter SYNCFAILED 0

begin "test mode counts as would-be synchronized only the files it would synchronize" synchronizeCache yes testmode yes
mk cache sh/c.txt sh/e.txt
old sh/c.txt sh/e.txt
mkdir -p /mnt/user0/sh
printf 'other\n' >/mnt/user0/sh/c.txt
plan sh/c.txt sh/e.txt
actions "sync unrecorded from primary: sh/c.txt
sync unrecorded from primary: sh/e.txt"
run_moves
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/c.txt"; move it aside to synchronize "/mnt/cache/sh/c.txt"'
counter SYNCCONFLICTFILES 1
counter MOVEDFILES 1
counter MOVEDSIZE 2

begin "a copy that no longer matches its source when the sync notes it is left out of the record" synchronizeCache yes
mk cache sh/n.txt sh/m.txt
mkdir -p /mnt/user0/sh "${SYNC_RECORD%/*}"
cp -p /mnt/cache/sh/n.txt /mnt/cache/sh/m.txt /mnt/user0/sh/
printf 'another writer\n' >>/mnt/user0/sh/m.txt
(
    SOURCE=/mnt/cache DESTINATION=/mnt/user0 ACTION="sync from primary" FILETYPE=f SYNC_RECORD_OK=yes
    syncRecordNote sh/n.txt 0
    syncRecordNote sh/m.txt 0
)
check "the changes hold the matching copy alone" "+$(stat -c '%s|%.9Y|%.9Z' /mnt/user0/sh/n.txt)|user0/sh/n.txt" \
    "$(cat "$SYNC_RECORD.changes")"

begin "the log lists the first names left for a different file in their place, then how many more" synchronizeCache yes
mk cache sh/l/1.txt sh/l/2.txt sh/l/3.txt
old sh/l/1.txt sh/l/2.txt sh/l/3.txt
mkdir -p /mnt/user0/sh/l
for n in 1 2 3; do printf 'other\n' >/mnt/user0/sh/l/$n.txt; done
plan sh/l/1.txt sh/l/2.txt sh/l/3.txt
DIFFER_LIST_MAX=2 run_moves
log_count 2 'Not synchronized: something else is already at'
log_has 'Also left for something else in their place or on their way: 1 more names, not listed'
counter SYNCCONFLICTFILES 3
# the next run, with two of them
fresh synchronizeCache yes
plan sh/l/1.txt sh/l/2.txt
DIFFER_LIST_MAX=2 run_moves
log_count 2 'Not synchronized: something else is already at'
log_lacks 'Also left for'

begin "a recorded file not changed since the last sync stays as it is" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
plan sh/k.txt
actions "keep on primary: sh/k.txt"

begin "a file replaced under a recorded name by one with an older date replaces its copy" synchronizeCache yes
mk cache sh/v/s.txt sh/v/t.txt
copy_of sh/v/s.txt sh/v/t.txt
# s.txt differs from its copy in size only, t.txt in mtime only
touch -d "$OLD" /mnt/user0/sh/v/s.txt
touch -d 2019-01-01 /mnt/user0/sh/v/t.txt
mkdir -p "$T/record"
{ line_of sh/v/s.txt; line_of sh/v/t.txt; } >"$SYNC_RECORD"
printf 'a longer file\n' >/mnt/cache/sh/v/s.txt
printf 'y\n' >/mnt/cache/sh/v/t.txt
old sh/v/s.txt sh/v/t.txt
plan sh/v/s.txt sh/v/t.txt
actions "sync from primary: sh/v/s.txt
sync from primary: sh/v/t.txt"
run_moves
content_is /mnt/user0/sh/v/s.txt "a longer file"
content_is /mnt/user0/sh/v/t.txt y
check "the record holds the new copies" "$( (line_of sh/v/s.txt; line_of sh/v/t.txt) | LC_ALL=C sort)" "$(LC_ALL=C sort "$SYNC_RECORD")"

begin "with CTIME or ATIME on, a recorded copy of the same size and modification time stays as it is" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
TIME=$(date -d 2021-01-01 +%s) plan sh/k.txt
actions "keep on primary: sh/k.txt"

begin "with CTIME or ATIME on, a file edited before the last sync without a change of size replaces its recorded copy" \
    synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
printf 'y\n' >/mnt/cache/sh/k.txt
touch -d 2021-06-01 /mnt/cache/sh/k.txt
TIME=$(date -d 2021-01-01 +%s) plan sh/k.txt
actions "sync from primary: sh/k.txt"
run_moves
content_is /mnt/user0/sh/k.txt y

begin "with ATIME on, a file written since the last sync syncs by its modification time" synchronizeCache yes
mk cache sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
TIME=$(date -d 2021-01-01 +%s) plan sh/k.txt
actions "sync from primary: sh/k.txt"

begin "a folder syncs by date only" synchronizeCache yes
mkdir -p /mnt/cache/sh/e
touch -d "$OLD" /mnt/cache/sh/e
plan sh/e
actions "keep on primary: sh/e"

begin "a folder in place of a recorded file syncs by date only" synchronizeCache yes
mkdir -p /mnt/cache/sh/e /mnt/user0/sh "$T/record"
touch -d "$OLD" /mnt/cache/sh/e
printf 'its old copy\n' >/mnt/user0/sh/e
line_of sh/e >"$SYNC_RECORD"
plan sh/e
actions "keep on primary: sh/e"

begin "a recorded file dated a day before the last sync is not synced again, with an age filter of 5 days" synchronizeCache yes
mk cache sh/k.txt
touch -d "@$((MARK - 86400))" /mnt/cache/sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
RULES="sh|1|0|5|0|0|%T@" plan sh/k.txt
actions "keep on primary: sh/k.txt"

begin "a file at the sync size limit syncs neither by date nor for want of a copy" synchronizeCache yes
mk cache sh/big.txt sh/new.txt
old sh/big.txt
RULES="sh|1|2|0|0|0|%T@" plan sh/big.txt sh/new.txt
actions "keep on primary: sh/big.txt
keep on primary: sh/new.txt"

begin "a file changed since the last sync replaces its copy, as before, and is recorded" synchronizeCache yes
mk cache sh/d.txt
mkdir -p /mnt/user0/sh
printf 'older\n' >/mnt/user0/sh/d.txt
plan sh/d.txt
actions "sync from primary: sh/d.txt"
run_moves
check "the copy has the new content" x "$(cat /mnt/user0/sh/d.txt)"
recorded user0/sh/d.txt

begin "a new hardlink to a recorded file syncs with it, and its copy joins the recorded one" synchronizeCache yes
mk cache sh/h/a.txt
old sh/h/a.txt
copy_of sh/h/a.txt
mkdir -p "$T/record"
line_of sh/h/a.txt >"$SYNC_RECORD"
ln /mnt/cache/sh/h/a.txt /mnt/cache/sh/h/b.txt
plan sh/h/a.txt sh/h/b.txt
actions "sync unrecorded from primary: sh/h/a.txt
sync unrecorded from primary: sh/h/b.txt"
run_moves
array_is sh sh/h sh/h/a.txt sh/h/b.txt
check "the copies are one file" "$(stat -c %i /mnt/user0/sh/h/a.txt)" "$(stat -c %i /mnt/user0/sh/h/b.txt)"
recorded user0/sh/h/a.txt user0/sh/h/b.txt
counter SYNCFAILED 0

begin "a hardlink group whose recorded name changed syncs whole, with one action" synchronizeCache yes
mk cache sh/j/a.txt
old sh/j/a.txt
copy_of sh/j/a.txt
mkdir -p "$T/record"
line_of sh/j/a.txt >"$SYNC_RECORD"
printf 'a longer file\n' >/mnt/cache/sh/j/a.txt
old sh/j/a.txt
ln /mnt/cache/sh/j/a.txt /mnt/cache/sh/j/b.txt
plan sh/j/a.txt sh/j/b.txt
actions "sync from primary: sh/j/a.txt
sync from primary: sh/j/b.txt"
run_moves
check "the copies are one file with the new content" "$(stat -c %i /mnt/user0/sh/j/a.txt) a longer file" "$(stat -c %i /mnt/user0/sh/j/b.txt) $(cat /mnt/user0/sh/j/b.txt)"
recorded user0/sh/j/a.txt user0/sh/j/b.txt
counter SYNCFAILED 0

begin "a hardlink group with a different file at one name is left whole, a name gone before its turn counted as gone" synchronizeCache yes
mk cache sh/g/a.txt
old sh/g/a.txt
copy_of sh/g/a.txt
mkdir -p "$T/record"
line_of sh/g/a.txt >"$SYNC_RECORD"
ln /mnt/cache/sh/g/a.txt /mnt/cache/sh/g/b.txt
ln /mnt/cache/sh/g/a.txt /mnt/cache/sh/g/c.txt
printf 'other\n' >/mnt/user0/sh/g/b.txt
plan sh/g/a.txt sh/g/b.txt sh/g/c.txt
rm /mnt/cache/sh/g/c.txt
run_moves
array_is sh sh/g sh/g/a.txt sh/g/b.txt
check "the file at the second name keeps its content" other "$(cat /mnt/user0/sh/g/b.txt)"
log_count 1 'Not synchronized: something else is already at'
recorded user0/sh/g/a.txt
counter SYNCCONFLICTFILES 2
counter VANISHEDFILES 1
counter SYNCFAILED 0

begin "a verified move takes its name out of the record" synchronizeCache yes
mk cache sh/m.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' '2|1.0|1.0|user0/sh/kept.txt' >"$SYNC_RECORD"
SYNC_RECORD_OK=yes
row 'move from primary' f sh/m.txt | list
run_moves
array_is sh sh/m.txt
recorded user0/sh/kept.txt

begin "test mode records none of its own syncs" synchronizeCache yes testmode yes
mk cache sh/t.txt
plan sh/t.txt
actions "sync from primary: sh/t.txt"
run_moves
array_is
check "nothing written for the record" "" "$(ls -A "$T/record" 2>/dev/null)"

begin "a share that does not synchronize syncs no file the record lacks" synchronizeCache no
mk cache sh/n.txt
old sh/n.txt
plan sh/n.txt
actions "keep on primary: sh/n.txt"

begin "a share whose own Synchronize is on under a global off syncs a file the record lacks" synchronizeCache no
mk cache sh/n.txt
old sh/n.txt
SHARESYNC=yes plan sh/n.txt
actions "sync unrecorded from primary: sh/n.txt"

begin "a share's own Synchronize on under a global off reaches the planner from the share loop" synchronizeCache no
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/sh.cfg"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' "lastCacheSync=\"$MARK\"" >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
mk cache sh/n.txt
old sh/n.txt
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "the share loop wrote nothing on stderr" "" "$(cat "$T/loop.err")"
# the global settings (Synchronize No) again, so only the share's row can say Yes
getMoverSettings "$MOVERTUNINGCFGFILE" >/dev/null 2>&1
SYNCROWS=$SHARE_SYNC_SETTINGS plan sh/n.txt
actions "sync unrecorded from primary: sh/n.txt"
rm -rf "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"

begin "a share's own Synchronize off under a global on reaches the planner from the share loop" synchronizeCache yes
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/sh.cfg"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="no"' >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
mk cache sh/n.txt
old sh/n.txt
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "the share loop wrote nothing on stderr" "" "$(cat "$T/loop.err")"
# the global settings (Synchronize Yes) again, so only the share's row can say No
getMoverSettings "$MOVERTUNINGCFGFILE" >/dev/null 2>&1
SYNCROWS=$SHARE_SYNC_SETTINGS plan sh/n.txt
actions "keep on primary: sh/n.txt"
rm -rf "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"

begin "a share's own access time setting reaches the planner from the share loop: a recorded copy of the same size stays" \
    synchronizeCache yes
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered overrideFlag=0
mkdir -p "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/sh.cfg"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' 'atime="yes"' "lastCacheSync=\"$MARK\"" >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "the share loop wrote nothing on stderr" "" "$(cat "$T/loop.err")"
# the global settings (access time off) again, so only the share's row can say the list holds access times
getMoverSettings "$MOVERTUNINGCFGFILE" >/dev/null 2>&1
SYNCROWS=$SHARE_SYNC_SETTINGS TIME=$(date -d 2021-01-01 +%s) plan sh/k.txt
actions "keep on primary: sh/k.txt"
rm -rf "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"

begin "a share whose secondary storage is a pool records its copy by the pool's name, and the next run keeps it" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
SECONDARY=other plan sh/k.txt
actions "sync unrecorded from primary: sh/k.txt"
run_moves
content_is "/mnt/other/$COPIES_DIR/sh/k.txt" x
gone /mnt/other/sh/k.txt
recorded other/sh/k.txt
SECONDARY=other plan sh/k.txt
actions "keep on primary: sh/k.txt"

for mode in no yes; do
    begin "an unrecorded sync finds no conflict where an earlier row put a matching copy in its place, Test Mode $mode" \
        synchronizeCache yes testmode $mode
    mk cache sh/f.txt
    mkdir -p /mnt/other/sh /mnt/user0/sh
    cp -p /mnt/cache/sh/f.txt /mnt/other/sh/f.txt
    # smaller: the unattended move replaces it
    printf 'o' >/mnt/user0/sh/f.txt
    { row 'move unattended to secondary' f sh/f.txt; row 'sync unrecorded from primary' f sh/f.txt; } | list
    run_moves
    log_lacks 'Not synchronized'
    counter SYNCCONFLICTFILES 0
done

begin "with a share's own access time setting on, the sync still goes by modification time: a file written since the sync mark syncs" \
    synchronizeCache yes
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered HELD_FILELIST=$T/held overrideFlag=0
mkdir -p "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"
: >"$HELD_FILELIST"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/sh.cfg"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' 'atime="yes"' "lastCacheSync=\"$MARK\"" >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
mk cache sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
# written after the mark, its size unchanged; last read before it
touch -m /mnt/cache/sh/k.txt
touch -a -d "$OLD" /mnt/cache/sh/k.txt
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "the share loop wrote nothing on stderr" "" "$(cat "$T/loop.err")"
getMoverSettings "$MOVERTUNINGCFGFILE" >/dev/null 2>&1
decideMoveActions >/dev/null 2>"$T/plan.err"
check "decideMoveActions wrote nothing on stderr" "" "$(cat "$T/plan.err")"
actions "sync from primary: sh/k.txt"
rm -rf "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"

begin "a share's age filter decides moves only: a file the record lacks syncs while younger than the filter's days" \
    synchronizeCache yes
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered HELD_FILELIST=$T/held overrideFlag=0
mkdir -p "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"
: >"$HELD_FILELIST"
printf '%s\n' 'shareUseCache="yes"' 'shareCachePool="cache"' >"$CFGPATH/sh.cfg"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' 'age="yes"' 'daysold="5"' "lastCacheSync=\"$MARK\"" \
    >"$MOVERTUNING_OVERRIDE_CFGFOLDER/sh.cfg"
mk cache sh/y.txt
createFilteredFilelist >/dev/null 2>"$T/loop.err"
check "the share loop wrote nothing on stderr" "" "$(cat "$T/loop.err")"
getMoverSettings "$MOVERTUNINGCFGFILE" >/dev/null 2>&1
decideMoveActions >/dev/null 2>"$T/plan.err"
check "decideMoveActions wrote nothing on stderr" "" "$(cat "$T/plan.err")"
actions "sync from primary: sh/y.txt"
rm -rf "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"

begin "a record that cannot be read or updated: the run syncs by date only and records nothing" synchronizeCache yes
mk cache sh/u.txt sh/v.txt
old sh/u.txt
# a file where the record's folder must be
: >"$T/record"
plan sh/u.txt sh/v.txt
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\": this run does not use it to pick files, and records nothing"
actions "keep on primary: sh/u.txt
sync from primary: sh/v.txt"
run_moves
array_is sh sh/v.txt
log_lacks 'sync record'

begin "a record that cannot be read gives its warning as a notice too, with logging off" synchronizeCache yes
mk cache sh/u.txt
: >"$T/record"
LOGLEVEL=0 plan sh/u.txt
log_lacks 'cannot read or update the sync record'
notices "warning|Sync record cannot be read or updated: set Resynchronize all Primary files to Secondary to Run once"

# TOTALS_DUE as start() sets it for a run
begin "with Notify set to Moved Only, a record that cannot be read gives its notice with the totals of a run that moves something" \
    synchronizeCache yes notify movedOnly
mk cache sh/u.txt
: >"$T/record"
TOTALS_DUE=yes
LOGLEVEL=0 plan sh/u.txt
notices ""
LOGLEVEL=0 run_moves
counter MOVEDFILES 1
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning "1 files and 0 folders ($(bytes_to_human "$(stat -c %s /mnt/cache/sh/u.txt)")) moved or synchronized in 1 sec. 1 problem: Sync record cannot be read or updated: set Resynchronize all Primary files to Secondary to Run once." \
    "• Sync record cannot be read or updated: set Resynchronize all Primary files to Secondary to Run once" '' "$DETAILS")"

begin "with Notify set to Moved Only, a record that cannot be read gives no notice in a run that moves nothing" \
    synchronizeCache yes notify movedOnly
: >"$T/record"
TOTALS_DUE=yes
plan
log_has 'Warning: cannot read or update the sync record'
run_moves
ELAPSED_TIME=' 1 sec' reportTotals
notices ""

begin "a record folder that is a link, or not the run's own, is never written through" synchronizeCache yes
mk cache sh/u.txt
rm -rf "$T/elsewhere"
mkdir "$T/elsewhere"
ln -s "$T/elsewhere" "$T/record"
plan sh/u.txt
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\""
actions "sync from primary: sh/u.txt"
run_moves
array_is sh sh/u.txt
check "nothing written through the link" "" "$(ls -A "$T/elsewhere")"
rm "$T/record"
mkdir -m 700 "$T/record"
chown 4242 "$T/record"
plan sh/u.txt
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\""
run_moves
check "nothing written in a folder that is not the run's own" "" "$(ls -A "$T/record")"

begin "a changes file that is empty or not a file leaves the record as it is" synchronizeCache yes
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/a.txt' '2|1.0|1.0|user0/sh/b.txt' >"$SYNC_RECORD"
: >"$SYNC_RECORD.changes"
plan
recorded user0/sh/a.txt user0/sh/b.txt
check "the empty changes file is gone" no "$([ -e "$SYNC_RECORD.changes" ] && echo yes || echo no)"
mkdir "$SYNC_RECORD.changes"
plan
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\""
recorded user0/sh/a.txt user0/sh/b.txt

begin "the changes a stopped run left reach the record at the next run, the last line for a key winning" synchronizeCache yes
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/kept.txt' '2|1.0|1.0|user0/sh/moved.txt' '2|1.0|1.0|user0/sh/again.txt' >"$SYNC_RECORD"
printf '%s\n' '+2|2.0|2.0|user0/sh/new.txt' '-user0/sh/moved.txt' '+2|3.0|3.0|user0/sh/back.txt' '-user0/sh/back.txt' \
    '-user0/sh/again.txt' '+2|4.0|4.0|user0/sh/again.txt' >"$SYNC_RECORD.changes"
plan
check "the record" "$(printf '%s\n' '2|1.0|1.0|user0/sh/kept.txt' '2|2.0|2.0|user0/sh/new.txt' '2|4.0|4.0|user0/sh/again.txt' | LC_ALL=C sort)" \
    "$(LC_ALL=C sort "$SYNC_RECORD")"
check "the changes file is gone" no "$([ -e "$SYNC_RECORD.changes" ] && echo yes || echo no)"

begin "a file gone from the primary before its turn is counted as gone, not as a different file in its place" synchronizeCache yes
mk cache sh/w.txt
old sh/w.txt
mkdir -p /mnt/user0/sh
printf 'other\n' >/mnt/user0/sh/w.txt
plan sh/w.txt
rm /mnt/cache/sh/w.txt
run_moves
check "the file in its place keeps its content" other "$(cat /mnt/user0/sh/w.txt)"
log_lacks 'Not synchronized'
counter SYNCCONFLICTFILES 0
counter VANISHEDFILES 1

begin "a change that cannot be noted stops the notes for the rest of the run, and the syncs go on" synchronizeCache yes
mk cache sh/p/1.txt sh/p/2.txt
plan sh/p/1.txt sh/p/2.txt
# a folder where the changes file goes, taken away by the first rsync after the warning: a later note could then be written
mkdir -p "$SYNC_RECORD.changes"
# shellcheck disable=SC2016 # the stand-in expands its own $$, $@ and $?
printf '#!/bin/bash\nprintf hook >/proc/$$/comm\n%q "$@"\nrc=$?\n! grep -qF %q %q || rmdir %q 2>/dev/null\nexit $rc\n' \
    "$(PATH=${PATH#"$T/bin:"} command -v rsync)" "records nothing more" "$MOVER_LOG" "$SYNC_RECORD.changes" >"$T/bin/rsync"
chmod 755 "$T/bin/rsync"
run_moves
array_is sh sh/p sh/p/1.txt sh/p/2.txt
log_count 1 "Warning: cannot write to \"$SYNC_RECORD.changes\": this run records nothing more in the sync record"
check "the folder in the changes file's place was taken away" no "$([ -d "$SYNC_RECORD.changes" ] && echo yes || echo no)"
check "no note was written after the failed one" no "$([ -e "$SYNC_RECORD.changes" ] && echo yes || echo no)"
check "no record" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"
counter SYNCFAILED 0

begin "a move the run cannot note drops the changes a failed merge left too, so the next run cannot bring back its copy" \
    synchronizeCache yes
mk disk1 sh/p.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$SYNC_RECORD"
printf '%s\n' '+2|1.0|1.0|user0/sh/p.txt' >"$SYNC_RECORD.changes"
row 'move from secondary' f sh/p.txt | list
# as after a load whose merge failed
SYNC_RECORD_OK=no
run_moves
cache_is sh sh/p.txt
check "no changes left" no "$([ -e "$SYNC_RECORD.changes" ] && echo yes || echo no)"
log_lacks 'cannot remove the sync record'
plan
recorded

begin "a record the run cannot update keeps its changes, and the next run applies them" synchronizeCache yes
mk cache sh/q.txt
plan sh/q.txt
mkdir -p "$T/fake"
printf '#!/bin/sh\ncase "$1" in *sync.record.*) exit 1 ;; esac\nexec %q "$@"\n' "$(command -v mktemp)" >"$T/fake/mktemp"
chmod 755 "$T/fake/mktemp"
PATH=$T/fake:$PATH run_moves
log_has "Warning: cannot update the sync record \"$SYNC_RECORD\": the next run tries again"
check "no record yet" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"
plan
recorded user0/sh/q.txt

begin "a note a failed write cut short is left out, and the notes before it are applied" synchronizeCache yes
mk cache sh/A sh/b.txt
old sh/A sh/b.txt
copy_of sh/A sh/b.txt
mkdir -p "$T/record"
# as a note for sh/ABCDEF cut after "sh/A" leaves it, when sh/A has that file's size and date; its copy is gone
printf '+%s\n+%s' "$(line_of sh/b.txt)" "$(line_of sh/A)" >"$SYNC_RECORD.changes"
rm /mnt/user0/sh/A
plan sh/A sh/b.txt
actions "sync unrecorded from primary: sh/A
keep on primary: sh/b.txt"
recorded user0/sh/b.txt

# an array stop during the next run reads the changes alone, which that run took into the record at its start
for mode in no yes; do for change in -user0/sh/moved.txt '+2|1.0|1.0|user0/sh/new.txt'; do
    begin "a run that finds $change of a stopped one keeps no copy on the flash drive that names a dropped file (testmode $mode)" \
        synchronizeCache yes testmode $mode
    mkdir -p "$T/record" "${SYNC_RECORD_FLASH%/*}"
    printf '%s\n' '2|1.0|1.0|user0/sh/moved.txt' '2|1.0|1.0|user0/sh/kept.txt' | tee "$SYNC_RECORD" | gzip >"$SYNC_RECORD_FLASH"
    printf '%s\n' "$change" >"$SYNC_RECORD.changes"
    plan
    case $mode.$change in
    no.-*) recorded user0/sh/kept.txt; check "the copy that names the moved file is gone" no "$([ -e "$SYNC_RECORD_FLASH" ] && echo yes || echo no)" ;;
    yes.-*) recorded user0/sh/kept.txt; check "test mode leaves the copy" "user0/sh/moved.txt user0/sh/kept.txt" "$(zcat "$SYNC_RECORD_FLASH" | sed 's/.*|//' | paste -sd' ')" ;;
    *) recorded user0/sh/kept.txt user0/sh/moved.txt user0/sh/new.txt; check "the copy stays" yes "$([ -e "$SYNC_RECORD_FLASH" ] && echo yes || echo no)" ;;
    esac
done; done

begin "the next load removes a temporary record a stopped merge left, and keeps the changes" synchronizeCache yes
mkdir -p "$T/record"
printf 'x\n' >"$SYNC_RECORD.Ab12Cd"
printf '%s\n' '+2|1.0|1.0|user0/sh/c.txt' >"$SYNC_RECORD.changes"
plan
check "the stopped merge's temporary record is gone" no "$([ -e "$SYNC_RECORD.Ab12Cd" ] && echo yes || echo no)"
recorded user0/sh/c.txt

begin "a record path that is not a file is reported, never read as an empty record" synchronizeCache yes
mkdir -p -m 700 "$T/record" "$SYNC_RECORD"
plan
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\""
counter SYNC_RECORD_OK no
check "nothing written into it" "" "$(ls -A "$SYNC_RECORD")"

begin "a record folder others can write to is never written through" synchronizeCache yes
mkdir -p "$T/record"
chmod 777 "$T/record"
plan
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\""
counter SYNC_RECORD_OK no
check "nothing written into it" "" "$(ls -A "$T/record")"
marked yes

begin "a record found in a folder others could write to goes once the folder is put right, and the record comes back from the flash drive" synchronizeCache yes
mkdir -p "$T/record"
printf '%s\n' '2|1.000000000|1.000000000|user0/sh/planted.txt' >"$SYNC_RECORD"
printf '%s\n' '+2|1.000000000|1.000000000|user0/sh/planted2.txt' >"$SYNC_RECORD.changes"
on_flash
printf '%s\n' '2|1.000000000|1.000000000|user0/sh/f.txt' | gzip >"$SYNC_RECORD_FLASH"
chmod 777 "$T/record"
plan
log_lacks 'removed the sync record'
chmod 700 "$T/record"
plan
counter SYNC_RECORD_OK yes
recorded user0/sh/f.txt
check "its changes are gone" no "$([ -e "$SYNC_RECORD.changes" ] && echo yes || echo no)"
marked no
log_has "Warning: removed the sync record \"$SYNC_RECORD\", found in a folder the mover did not trust before: the record starts again as after a restart"

begin "a mark with no record in the folder goes, and the run says nothing of it" synchronizeCache yes
mkdir -m 700 "$T/record"
: >"$SYNC_RECORD_UNTRUSTED"
plan
counter SYNC_RECORD_OK yes
marked no
log_lacks 'sync record'

begin "a record whose folder's mark cannot be removed is not read" synchronizeCache yes
mkdir -m 700 "$T/record" "$SYNC_RECORD_UNTRUSTED"
printf '%s\n' '2|1.000000000|1.000000000|user0/sh/planted.txt' >"$SYNC_RECORD"
plan
counter SYNC_RECORD_OK no
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\""

begin "a record in a marked folder that cannot be removed is not read, and the mark stays" synchronizeCache yes
mkdir -m 700 "$T/record"
mkdir "$SYNC_RECORD"
: >"$SYNC_RECORD_UNTRUSTED"
plan
counter SYNC_RECORD_OK no
marked yes
log_lacks 'removed the sync record'

begin "a synced folder is not recorded" synchronizeCache yes
mkdir -p /mnt/cache/sh/e "$T/record"
row 'sync from primary' d sh/e | list
SYNC_RECORD_OK=yes
run_moves
array_is sh sh/e
recorded

begin "a verified move drops the key of the copy it took and of the one it replaced" synchronizeCache yes
mk disk1 sh/p.txt
mk other sh/u.txt sh/v.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/p.txt' '2|1.0|1.0|other/sh/u.txt' '2|1.0|1.0|other/sh/v.txt' '2|1.0|1.0|user0/sh/v.txt' \
    '2|1.0|1.0|user0/sh/keep.txt' >"$SYNC_RECORD"
{ row 'move from secondary' f sh/p.txt; row 'move unattended to primary' f sh/u.txt; row 'move unattended to secondary' f sh/v.txt; } | list
SYNC_RECORD_OK=yes
run_moves
cache_is sh sh/p.txt sh/u.txt
array_is sh sh/v.txt
recorded user0/sh/keep.txt

begin "after a restart, the record comes back from its copy on the flash drive, and is not copied again unchanged" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
on_flash
line_of sh/k.txt | gzip >"$SYNC_RECORD_FLASH"
touch -d '2 days ago' "$SYNC_RECORD_FLASH"
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
plan sh/k.txt
actions "keep on primary: sh/k.txt"
recorded user0/sh/k.txt
run_moves
check "the copy is not written again" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH")"

begin "a record in RAM is never replaced by its copy on the flash drive" synchronizeCache yes
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/ram.txt' >"$SYNC_RECORD"
on_flash
printf '%s\n' '2|1.0|1.0|user0/sh/flash.txt' | gzip >"$SYNC_RECORD_FLASH"
plan
recorded user0/sh/ram.txt

begin "a copy that does not decompress is set aside, the run checks every file, and its record gets a new copy" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
on_flash
printf 'not a gzip file\n' >"$SYNC_RECORD_FLASH"
plan sh/k.txt
log_has "Warning: the sync record's copy \"$SYNC_RECORD_FLASH\" does not decompress (set aside as \"$SYNC_RECORD_FLASH.bad\"): this run starts with no record, so every file to synchronize is checked once"
actions "sync unrecorded from primary: sh/k.txt"
content_is "$SYNC_RECORD_FLASH.bad" "not a gzip file"
run_moves
flash_holds user0/sh/k.txt

begin "test mode leaves a copy that does not decompress where it is" synchronizeCache yes testmode yes
on_flash
printf 'not a gzip file\n' >"$SYNC_RECORD_FLASH"
plan
log_has "Warning: the sync record's copy \"$SYNC_RECORD_FLASH\" does not decompress (test mode leaves it there): this run starts with no record, so every file to synchronize is checked once"
content_is "$SYNC_RECORD_FLASH" "not a gzip file"
check "nothing set aside" no "$([ -e "$SYNC_RECORD_FLASH.bad" ] && echo yes || echo no)"

begin "a copy that decompresses but cannot be restored is kept, and the run syncs by date only" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
on_flash
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' | gzip >"$SYNC_RECORD_FLASH"
cp "$SYNC_RECORD_FLASH" "$T/flash.kept"
# as when RAM is full: the test of the copy passes, writing it out fails
mkdir -p "$T/fullram"
printf '#!/bin/sh\n[ "$1" = -dc ] && exit 1\nexec %q "$@"\n' "$(command -v gzip)" >"$T/fullram/gzip"
chmod 755 "$T/fullram/gzip"
PATH=$T/fullram:$PATH plan sh/k.txt
log_has "Warning: cannot read or update the sync record \"$SYNC_RECORD\": this run does not use it to pick files, and records nothing"
actions "keep on primary: sh/k.txt"
check "the copy stays as it is" "" "$(cmp "$T/flash.kept" "$SYNC_RECORD_FLASH" 2>&1)"
check "no temporary record left" "" "$(ls -A "$T/record")"

begin "a copy that does not decompress and cannot be set aside is removed" synchronizeCache yes
on_flash
printf 'not a gzip file\n' >"$SYNC_RECORD_FLASH"
mkdir "$SYNC_RECORD_FLASH.bad"
plan
log_has "Warning: the sync record's copy \"$SYNC_RECORD_FLASH\" does not decompress (removed: it cannot be set aside): this run starts"
check "the copy is gone" no "$([ -e "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"
check "nothing moved into the folder" "" "$(ls -A "$SYNC_RECORD_FLASH.bad")"

begin "a copy that does not decompress and can be neither set aside nor removed is reported as such" synchronizeCache yes
on_flash
printf 'not a gzip file\n' >"$SYNC_RECORD_FLASH"
mkdir "$SYNC_RECORD_FLASH.bad"
PATH=$T/keepflash:$PATH plan
log_has "Warning: the sync record's copy \"$SYNC_RECORD_FLASH\" does not decompress (it cannot be set aside or removed): this run starts"
content_is "$SYNC_RECORD_FLASH" "not a gzip file"

begin "a record in a folder others can write to is never copied to the flash drive" synchronizeCache yes
mk cache sh/n.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/planted.txt' >"$SYNC_RECORD"
chmod 777 "$T/record"
plan sh/n.txt
run_moves
check "nothing on the flash drive" "" "$(ls -A "$T/boot")"

begin "a run that leaves no record copies none to the flash drive, and warns of none" synchronizeCache yes
mkdir -p /mnt/cache/sh/e
row 'sync from primary' d sh/e | list
SYNC_RECORD_OK=yes
run_moves
log_lacks 'sync record'
check "nothing on the flash drive" "" "$(ls -A "$T/boot")"

begin "a record with no copy on the flash drive gets one at the end of the run, in a folder it makes, dated by the run's start" synchronizeCache yes
mk cache sh/n.txt
plan sh/n.txt
START_AT=$((EPOCHSECONDS - 3600)) run_moves
flash_holds user0/sh/n.txt
check "the copy is dated by the run's start" "$START_TIME" "$(stat -c %Y "$SYNC_RECORD_FLASH")"
check "the record is dated as its copy" "$(stat -c %.9Y "$SYNC_RECORD_FLASH")" "$(stat -c %.9Y "$SYNC_RECORD")"

begin "a copy 22 hours old is kept, and one 23 hours old is renewed with the record's changes" synchronizeCache yes
mk cache sh/a.txt sh/b.txt
mkdir -p "$T/record"
: >"$SYNC_RECORD"
on_flash
: | gzip >"$SYNC_RECORD_FLASH"
touch -d '22 hours ago' "$SYNC_RECORD_FLASH"
KEPT=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
plan sh/a.txt
run_moves
recorded user0/sh/a.txt
check "the copy keeps its date" "$KEPT" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"
flash_holds
touch -d '23 hours ago' "$SYNC_RECORD_FLASH"
fresh synchronizeCache yes
plan sh/b.txt
run_moves
flash_holds user0/sh/a.txt user0/sh/b.txt

begin "a run with nothing to move or synchronize still renews a copy a day old with the record's changes" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
on_flash
: | gzip >"$SYNC_RECORD_FLASH"
touch -d '23 hours ago' "$SYNC_RECORD_FLASH"
plan
run_moves
log_lacks "LET THE MOVING SHOW BEGIN"
flash_holds user0/sh/k.txt

begin "a copy dated in the future (the clock went back) is renewed" synchronizeCache yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
on_flash
: | gzip >"$SYNC_RECORD_FLASH"
touch -d tomorrow "$SYNC_RECORD_FLASH"
plan sh/k.txt
run_moves
flash_holds user0/sh/k.txt

begin "a copy the flash drive cannot take is reported, and the next run tries again" synchronizeCache yes
mk cache sh/n.txt
# a file in place of the copy's folder: root writes past any mode
: >"${SYNC_RECORD_FLASH%/*}"
plan sh/n.txt
run_moves
log_has "Warning: cannot copy the sync record to \"$SYNC_RECORD_FLASH\": a later run tries again; after a restart before then, the record goes back to its last copy there, if there is one"
recorded user0/sh/n.txt
rm "${SYNC_RECORD_FLASH%/*}"
fresh synchronizeCache yes
plan sh/n.txt
run_moves
flash_holds user0/sh/n.txt

begin "a folder in the copy's place is reported, never written into" synchronizeCache yes
mk cache sh/n.txt
on_flash
mkdir "$SYNC_RECORD_FLASH"
plan sh/n.txt
run_moves
log_has "Warning: cannot copy the sync record to \"$SYNC_RECORD_FLASH\": a later run tries again; after a restart before then, the record goes back to its last copy there, if there is one"
check "nothing written into it" "" "$(ls -A "$SYNC_RECORD_FLASH")"
check "no temporary copy left" no "$([ -e "$SYNC_RECORD_FLASH.tmp" ] && echo yes || echo no)"
recorded user0/sh/n.txt

begin "a sync that leaves the record's lines as they were does not renew a copy a day old" synchronizeCache yes
mk cache sh/k.txt sh/n.txt
old sh/k.txt sh/n.txt
copy_of sh/k.txt sh/n.txt
mkdir -p "$T/record"
{ line_of sh/k.txt; line_of sh/n.txt; } >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 day ago' "$SYNC_RECORD_FLASH"
# as syncRecordSave leaves them: the record dated as its copy
touch -r "$SYNC_RECORD_FLASH" "$SYNC_RECORD"
BEFORE=$(stat -c %.9Y "$SYNC_RECORD")
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
row 'sync from primary' f sh/n.txt | list
SYNC_RECORD_OK=yes
run_moves
check "the record keeps its date" "$BEFORE" "$(stat -c %.9Y "$SYNC_RECORD")"
check "the copy is not written again" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"
recorded user0/sh/k.txt user0/sh/n.txt
content_is "$SYNC_RECORD" "$(line_of sh/k.txt)" "$(line_of sh/n.txt)"

begin "test mode writes no copy to the flash drive" synchronizeCache yes testmode yes
mk cache sh/k.txt
old sh/k.txt
copy_of sh/k.txt
mkdir -p "$T/record"
line_of sh/k.txt >"$SYNC_RECORD"
plan sh/k.txt
run_moves
check "nothing on the flash drive" "" "$(ls -A "$T/boot")"

begin "a run that moves a file keeps the copy on the flash drive until its end, which writes one without that file though it is an hour old" synchronizeCache yes
mk cache sh/k.txt sh/m.txt
old sh/k.txt sh/m.txt
copy_of sh/k.txt
mkdir -p "$T/record"
{ line_of sh/k.txt; printf '%s\n' '2|1.0|1.0|user0/sh/m.txt'; } >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
after_first_rsync "if [ -e '$SYNC_RECORD_FLASH' ]; then echo there; else echo gone; fi >'$T/at_move'"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
check "the copy is there when the move's rsync ends" there "$(cat "$T/at_move" 2>&1)"
array_is sh sh/k.txt sh/m.txt
recorded user0/sh/k.txt
flash_holds user0/sh/k.txt

begin "a run that moves only folders keeps the copy on the flash drive" synchronizeCache yes
mkdir -p /mnt/cache/sh/e "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
row 'move from primary' d sh/e | list
SYNC_RECORD_OK=yes
run_moves
check "the copy is not written again" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"

begin "a run that moves only files the record does not name keeps the copy on the flash drive" synchronizeCache yes
mk cache sh/n.txt
mk disk1 sh/q.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' '2|1.0|1.0|user0/sh/n.txt.old' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
{ row 'move from primary' f sh/n.txt; row 'move from secondary' f sh/q.txt; } | list
SYNC_RECORD_OK=yes
run_moves
cache_is sh sh/q.txt
check "the copy is not written again" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"

begin "a run that moves a recorded file from an array disk writes a copy on the flash drive without that file at its end" synchronizeCache yes
mk disk1 sh/p.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' '2|1.0|1.0|user0/sh/p.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
row 'move from secondary' f sh/p.txt | list
SYNC_RECORD_OK=yes
run_moves
cache_is sh sh/p.txt
recorded user0/sh/k.txt
flash_holds user0/sh/k.txt

begin "a run that could not read the record removes it and its copy on the flash drive when it moves any file" synchronizeCache yes
mk cache sh/n.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
row 'move from primary' f sh/n.txt | list
SYNC_RECORD_OK=no
run_moves
check "no copy on the flash drive" no "$([ -e "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"
array_is sh sh/n.txt
cache_is sh
check "no record" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"
log_has "Warning: the sync record \"$SYNC_RECORD\" cannot note this run's moves: it is removed, and the next run starts it anew"

begin "a run that could not read the record keeps it when it moves no file" synchronizeCache yes
mk cache sh/s.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$SYNC_RECORD"
row 'sync from primary' f sh/s.txt | list
SYNC_RECORD_OK=no
run_moves
recorded user0/sh/k.txt
log_lacks "cannot note this run's moves"

begin "a run that could not restore the record keeps its copy on the flash drive when it moves no file" synchronizeCache yes
mk cache sh/s.txt
mkdir -p "$T/record"
on_flash
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' | gzip >"$SYNC_RECORD_FLASH"
cp "$SYNC_RECORD_FLASH" "$T/flash.kept"
row 'sync from primary' f sh/s.txt | list
SYNC_RECORD_OK=no
run_moves
check "the copy on the flash drive stays as it is" "" "$(cmp "$T/flash.kept" "$SYNC_RECORD_FLASH" 2>&1)"
log_lacks "cannot note this run's moves"

begin "a run that could not read a record in a folder not the mover's leaves it when it moves a file" synchronizeCache yes
mk cache sh/n.txt
mkdir -p "$T/elsewhere"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$T/elsewhere/${SYNC_RECORD##*/}"
ln -s "$T/elsewhere" "${SYNC_RECORD%/*}"
row 'move from primary' f sh/n.txt | list
SYNC_RECORD_OK=no
run_moves
check "the record through the link stays" yes "$([ -e "$T/elsewhere/${SYNC_RECORD##*/}" ] && echo yes || echo no)"
log_lacks "cannot note this run's moves"
marked yes

begin "a pipe named as the record in a folder not the mover's does not hold up a run that moves a file" synchronizeCache yes
mk cache sh/n.txt
mkdir -m 777 "$T/record"
mkfifo "$SYNC_RECORD"
row 'move from primary' f sh/n.txt | list
SYNC_RECORD_OK=no
# a writer waits on the pipe: its mark says that something opened the pipe to read it
(exec 3>"$SYNC_RECORD" && : >"$T/piperead") &
writer=$!
# opens the pipe both ways after 30 s, which lets a run that waits on it go on; it marks that it did, first
(sleep 30; : >"$T/pipetimeout"; exec 3<>"$SYNC_RECORD"; sleep 1) &
opener=$!
run_moves
if [ -e "$T/pipetimeout" ]; then
    check "the run ended before the 30 s fallback opened the pipe" no yes
else
    check "nothing opened the pipe to read it" no "$([ -e "$T/piperead" ] && echo yes || echo no)"
fi
array_is sh sh/n.txt
kill "$opener" 2>/dev/null
# the writer still waits unless something read the pipe: opening it lets the writer go
if kill -0 "$writer" 2>/dev/null; then
    exec 4<"$SYNC_RECORD"
    exec 4<&-
fi
wait "$writer" "$opener" 2>/dev/null
rm -f "$T/piperead" "$T/pipetimeout"

begin "a record in a folder not the mover's that cannot be marked does not hold the run's moves, and one line says so" synchronizeCache yes
mk cache sh/n.txt sh/o.txt
mkdir -p "$T/elsewhere" "$SYNC_RECORD_UNTRUSTED"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$T/elsewhere/${SYNC_RECORD##*/}"
ln -s "$T/elsewhere" "${SYNC_RECORD%/*}"
{ row 'move from primary' f sh/n.txt; row 'move from primary' f sh/o.txt; } | list
SYNC_RECORD_OK=no
run_moves
cache_is sh
array_is sh sh/n.txt sh/o.txt
log_count 1 "Warning: cannot remove the sync record \"$SYNC_RECORD\" or its changes \"$SYNC_RECORD.changes\", which cannot note this run's moves: delete them before the next run"

begin "a run that cannot note a move before the record's first line says nothing of removing a record" synchronizeCache yes
mk cache sh/m.txt
mkdir -p "$T/record"
ln -s "$T/nowhere/changes" "$SYNC_RECORD.changes"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
log_lacks "cannot note this run's moves"

begin "a run that moves a recorded file once the record cannot note it removes the record" synchronizeCache yes
mk cache sh/m.txt
copy_of sh/m.txt
mkdir -p "$T/record"
line_of sh/m.txt >"$SYNC_RECORD"
ln -s "$T/nowhere/changes" "$SYNC_RECORD.changes"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
array_is sh sh/m.txt
check "no record" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"
log_has "Warning: the sync record \"$SYNC_RECORD\" cannot note this run's moves: it is removed, and the next run starts it anew"

begin "a move takes its keys out of the record before its transfer" synchronizeCache yes
mk cache sh/m.txt
copy_of sh/m.txt
mkdir -p "$T/record"
line_of sh/m.txt >"$SYNC_RECORD"
# begin removes this stand-in
printf '#!/bin/bash\ncp %q %q 2>/dev/null\nexec /usr/bin/rsync "$@"\n' "$SYNC_RECORD.changes" "$T/changes.before" >"$T/bin/rsync"
chmod 755 "$T/bin/rsync"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
check "the changes before the transfer" "$(printf '%s\n' -cache/sh/m.txt -user0/sh/m.txt)" "$(cat "$T/changes.before" 2>&1)"
recorded

begin "a record that cannot note a move nor be removed is named, with its changes, as a notice too, and the move goes on" synchronizeCache yes
mk cache sh/n.txt
mkdir -p "$SYNC_RECORD"
row 'move from primary' f sh/n.txt | list
SYNC_RECORD_OK=no
run_moves
array_is sh sh/n.txt
notices "warning|Sync record \"$SYNC_RECORD\" not removed: delete it and \"$SYNC_RECORD.changes\" before the next run"
log_has "Warning: cannot remove the sync record \"$SYNC_RECORD\" or its changes \"$SYNC_RECORD.changes\", which cannot note this run's moves: delete them before the next run"

begin "test mode keeps the copy on the flash drive, and the record's key, when it moves a file" synchronizeCache yes testmode yes
mk cache sh/m.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
check "the copy stays as it is" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"
recorded user0/sh/m.txt

begin "with Unraid's move, a synchronized file whose copy is there moves as with the Rsync tool and loses its key" synchronizeCache yes \
    movefilesTool move
mk cache sh/m.txt
copy_of sh/m.txt
mkdir -p "$T/record"
line_of sh/m.txt >"$SYNC_RECORD"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
cache_is sh
array_is sh sh/m.txt
recorded

begin "with Unraid's move, a synchronized file whose copy went as the move began moves all the same and loses its key" synchronizeCache yes movefilesTool move
mk cache sh/m.txt
copy_of sh/m.txt
mkdir -p "$T/record"
line_of sh/m.txt >"$SYNC_RECORD"
mv /usr/libexec/unraid/move "$T/move.real"
printf '#!/bin/bash\nrm -f /mnt/user0/sh/m.txt\nexec %q "$@"\n' "$T/move.real" >/usr/libexec/unraid/move
chmod 755 /usr/libexec/unraid/move
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
mv "$T/move.real" /usr/libexec/unraid/move
array_is sh sh/m.txt
recorded

begin "a run that cannot remove the record's copy on the flash drive moves and synchronizes its files" synchronizeCache yes
mk cache sh/m.txt sh/s.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' '2|1.0|1.0|user0/sh/m.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
mkdir -p /mnt/cache/sh/d
mk other sh/u.txt
{ row 'move from primary' f sh/m.txt; row 'move from primary' d sh/d; row 'sync from primary' f sh/s.txt
  row 'move unattended to primary' f sh/u.txt; } | list
SYNC_RECORD_OK=yes
PATH=$T/keepflash:$PATH run_moves
cache_is sh sh/s.txt sh/u.txt
array_is sh sh/d sh/m.txt sh/s.txt
counter NOTMOVEDFILES 0
counter SYNCFAILED 0
recorded user0/sh/k.txt user0/sh/s.txt
flash_holds user0/sh/k.txt user0/sh/s.txt

begin "a run that leaves an empty record leaves no copy on the flash drive" synchronizeCache yes
mk cache sh/m.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
recorded
check "no copy on the flash drive" no "$([ -e "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"

begin "a run that leaves an empty record says nothing of a folder in the copy's place" synchronizeCache yes
mk cache sh/m.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' >"$SYNC_RECORD"
on_flash
mkdir "$SYNC_RECORD_FLASH"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
recorded
log_lacks "sync record's copy"
check "the folder stays" yes "$([ -d "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"

begin "an empty record whose copy on the flash drive cannot be removed says to resynchronize after a restart, as a notice too" synchronizeCache yes
mkdir -p /mnt/cache/sh/e "$T/record"
: >"$SYNC_RECORD"
on_flash
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' | gzip >"$SYNC_RECORD_FLASH"
row 'move from primary' d sh/e | list
SYNC_RECORD_OK=yes
PATH=$T/keepflash:$PATH run_moves
flash_holds user0/sh/m.txt
notices "warning|Sync record's copy on the flash drive not removed: after a restart, set Resynchronize all Primary files to Secondary to Run once"
log_has "Warning: cannot remove the sync record's copy \"$SYNC_RECORD_FLASH\": until a later run removes or renews it, a restart brings back the lines the record dropped since, so after a restart set Resynchronize all Primary files to Secondary to Run once"

begin "an empty record removes a copy an earlier run could not" synchronizeCache yes
mkdir -p /mnt/cache/sh/e "$T/record"
: >"$SYNC_RECORD"
on_flash
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' | gzip >"$SYNC_RECORD_FLASH"
row 'move from primary' d sh/e | list
SYNC_RECORD_OK=yes
run_moves
check "no copy on the flash drive" no "$([ -e "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"

begin "a copy rsync reported an error for is not recorded, and a move it reported one for still drops its key" synchronizeCache yes
mk cache sh/e.txt sh/m.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' >"$SYNC_RECORD"
# begin removes this stand-in; the others in $T/bin stay for later cases
printf '#!/bin/bash\n/usr/bin/rsync "$@"\nexit 23\n' >"$T/bin/rsync"
chmod 755 "$T/bin/rsync"
{ row 'sync from primary' f sh/e.txt; row 'move from primary' f sh/m.txt; } | list
SYNC_RECORD_OK=yes
run_moves
array_is sh sh/e.txt sh/m.txt
recorded
counter TOOLERRORFILES 2
counter SYNCFAILED 1

# warn_2b_free: warnMinimumFreeSpace with disk1 holding 2 B free
warn_2b_free() { (array_disk_space() { echo "disk1 100 2"; } && warnMinimumFreeSpace >/dev/null); }

begin "the free-space warning counts a dated sync's bytes, and a sync for want of a recorded copy's only with no copy there"
mkdir -p /mnt/cache/sh /mnt/user0/sh
printf 'four\n' >/mnt/cache/sh/a.txt
cp -a /mnt/cache/sh/a.txt /mnt/user0/sh/a.txt
row 'sync unrecorded from primary' f sh/a.txt | list
warn_2b_free
log_lacks 'Minimum free space'
rm /mnt/user0/sh/a.txt
warn_2b_free
log_has 'Warning: [sh] Minimum free space (not set) is below the largest file to move (5 B) and disk1 has 2 B free for 5 B'
: >"$MOVER_LOG"
# a different, smaller copy there: a dated sync still sends the whole file
printf 'x\n' >/mnt/user0/sh/a.txt
row 'sync from primary' f sh/a.txt | list
warn_2b_free
log_has 'Warning: [sh] Minimum free space (not set) is below the largest file to move (5 B) and disk1 has 2 B free for 5 B'

begin "the free-space warning looks for the copy of a name that ends in a tab by its whole name"
t=$'a.txt\t'
mkdir -p /mnt/cache/sh /mnt/user0/sh
printf 'four\n' >"/mnt/cache/sh/$t"
cp -a "/mnt/cache/sh/$t" "/mnt/user0/sh/$t"
row 'sync unrecorded from primary' f "sh/$t" | list
warn_2b_free
log_lacks 'Minimum free space'
: >"$MOVER_LOG"
# the name without its tab is another file: the copy is still to send
mv "/mnt/user0/sh/$t" /mnt/user0/sh/a.txt
warn_2b_free
log_has 'Warning: [sh] Minimum free space (not set) is below the largest file to move (5 B) and disk1 has 2 B free for 5 B'

begin "the free-space warning counts moves and dated syncs without reading them in the shell, one by one"
mkdir -p /mnt/cache/sh /mnt/user0/sh
printf 'four\n' >/mnt/cache/sh/a.txt
printf 'four\n' >/mnt/cache/sh/b.txt
printf 'four\n' >/mnt/cache/sh/c.txt
# shell_reads: the reads of the shell's read builtin in one warn_2b_free
# shellcheck disable=SC2162,SC2329 # read stands in for the builtin and passes its caller's options on
shell_reads() { : >"$T/reads"; (read() { echo >>"$T/reads"; builtin read "$@"; } && warn_2b_free); wc -l <"$T/reads"; }
row 'sync unrecorded from primary' f sh/a.txt | list
alone=$(shell_reads)
: >"$MOVER_LOG"
{ row 'sync unrecorded from primary' f sh/a.txt; row 'move from primary' f sh/b.txt; row 'sync from primary' f sh/c.txt; } | list
check "a move and a dated sync add no read" "$alone" "$(shell_reads)"
log_has 'Warning: [sh] Minimum free space (not set) is below the largest file to move (5 B) and disk1 has 2 B free for 15 B'

finish
