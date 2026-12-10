#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# The sync record: the real decideMoveActions syncs a kept file whose copy the record lacks, whatever its date, and the real
# processTheMoves notes each copy and move it verified.
. "$(dirname "$0")/lib.sh"
# the share loop's getMoverSettings reads Unraid's /boot/config/ident.cfg: a mount at /boot (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
    echo "test_sync_record.sh writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
mkdir -p /boot/config
printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg

# before every case's lastCacheSync, so the date rule alone syncs none of the files given it; nanoseconds as a real file has
OLD="2020-01-01 00:00:00.123456789"
MARK=1767323045

# plan [share/path]...: decideMoveActions on these /mnt/cache rows of share sh, which keeps them and syncs from MARK; RULES,
# TIME (each file's list time, as a change or access time), SHARESYNC (its own Synchronize) and SECONDARY (its
# secondary storage, user0) override the defaults; SYNCROWS replaces the share rows whole, as the share loop writes them
plan() {
    local p m s n i y
    FILTERED_FILELIST=$T/filtered HELD_FILELIST=$T/held overrideFlag=0
    : >"$HELD_FILELIST"
    {
        echo 'PRIMARYSTORAGENAME|SECONDARYSTORAGENAME|SHARENAME|SHAREUSECACHE|MODIFYTIME|PRIMARYSIZETHRESH|POOLUSED|FILESIZE|MTIME|NBLINKS|INODE|FILETYPE|FILEPATH'
        for p; do
            read -r m s n i < <(stat -c '%Y %s %h %i' "/mnt/cache/$p")
            y=f
            [ ! -d "/mnt/cache/$p" ] || y=d
            printf 'cache|%s|sh|yes|%s|0|0|%s|%s|%s|%s|%s|/mnt/cache/%s\n' "${SECONDARY:-user0}" "${TIME:-$m}" "$s" "$m" "$n" "$i" "$y" "$p"
        done
    } >"$FILTERED_FILELIST"
    SHARE_PLAN_RULES=${RULES:-"sh|1|0|0|0|0"} SHARE_SYNC_SETTINGS=${SYNCROWS:-"${SHARESYNC:-$SYNCHRONIZECACHE}|$MARK|sh"$'\n'}
    decideMoveActions >/dev/null 2>"$T/plan.err"
    check "decideMoveActions wrote nothing on stderr" "" "$(cat "$T/plan.err")"
}
# actions <expected>: each row's action and path, as the planner wrote them
actions() {
    check "the planner's actions" "$1" "$(awk -F'|' 'NR > 1 { p = $15; for (i = 16; i <= NF; i++) p = p "|" $i; print $11 ": " p }' "$MOVER_ACTIONLIST")"
}
old() { local p; for p; do touch -d "$OLD" "/mnt/cache/$p"; done; }
# copy_of <share/path>...: a copy on /mnt/user0 as rsync --archive leaves one
copy_of() { local p; for p; do mkdir -p "/mnt/user0/${p%/*}" && cp -a "/mnt/cache/$p" "/mnt/user0/$p"; done; }
# line_of <share/path>: the record line of its copy on /mnt/user0 as stat sees it now
line_of() { printf '%s|user0/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/user0/$1")" "$1"; }
# recorded <key>...: exactly these keys of files in the record (a share's own line: origin)
recorded() {
    check "the record holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" \
        "$(sed -E "s/$SYNC_RECORD_KEY//" "$SYNC_RECORD" 2>/dev/null | grep '/.*/' | LC_ALL=C sort)"
}
# flash_holds <key>...: the record's copy on the flash drive decompresses whole and holds exactly these keys of files
flash_holds() {
    check "the copy on the flash drive decompresses whole" yes "$(gzip -t "$SYNC_RECORD_FLASH" 2>/dev/null && echo yes || echo no)"
    check "the copy on the flash drive holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" \
        "$(gzip -dc "$SYNC_RECORD_FLASH" 2>/dev/null | sed -E "s/$SYNC_RECORD_KEY//" | grep '/.*/' | LC_ALL=C sort)"
}
# origin [pool|birth time]: the record's own line of share sh on user0, the folder its copies came from; none by default
origin() {
    check "the record's line of sh: ${1:-none}" "${1:-}" \
        "$(sed -nE 's#^([^|]*[|][^|]*)[|][|]user0/sh$#\1#p' "$SYNC_RECORD" 2>/dev/null)"
}
# on_flash: the copy's folder on the flash drive, which a run makes with its first copy
on_flash() { mkdir -p "${SYNC_RECORD_FLASH%/*}"; }
# marked yes|no: whether the record's folder is marked as found untrusted
marked() { check "the folder's mark is there: $1" "$1" "$([ -e "$SYNC_RECORD_UNTRUSTED" ] && echo yes || echo no)"; }
# a stand-in rm that cannot remove the copy, as on a flash drive gone read-only
mkdir -p "$T/keepflash"
printf '#!/bin/sh\ncase "$*" in *%s*) exit 1 ;; esac\nexec %q "$@"\n' "$SYNC_RECORD_FLASH" "$(command -v rm)" >"$T/keepflash/rm"
chmod 755 "$T/keepflash/rm"
# a stand-in stat that cannot read eio.txt's copy, or moved.txt on pool other2, as on a failing disk, and finds back.txt's,
# as one put back since the scan
mkdir -p "$T/eiostat"
cat >"$T/eiostat/stat" <<EOF
#!/bin/bash
case "\$*" in
*"%.9Y -- /mnt/user0/sh/eio.txt" | *"%i -- /mnt/other2/sh/moved.txt") echo "stat: cannot stat '\${*: -1}': Input/output error" >&2; exit 1 ;;
*"%i -- /mnt/user0/sh/back.txt") echo 1; exit ;;
esac
exec -a stat $(printf %q "$(command -v stat)") "\$@"
EOF
chmod 755 "$T/eiostat/stat"
# a stand-in stat that, as Unraid's /mnt/user0, tells no birth time
mkdir -p "$T/fusestat"
cat >"$T/fusestat/stat" <<EOF
#!/bin/bash
case "\$*" in "-c %.9W -- /mnt/user0/"*) echo 0.000000000; exit ;; esac
exec -a stat $(printf %q "$(command -v stat)") "\$@"
EOF
chmod 755 "$T/fusestat/stat"
# the pools as Unraid configures them: the shares' primary and two others
mkdir -p "$POOLCFG_DIR" && touch "$POOLCFG_DIR"/cache.cfg "$POOLCFG_DIR"/other.cfg "$POOLCFG_DIR"/other2.cfg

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
notices "$(printf '%s\n' 'normal|No files were moved/synced by Mover Tuning plugin. Elapsed time:  1 sec' \
    'warning|1 files were not synchronized: something else is already in their place or on their way on the secondary storage. If Mover Tuning logs its actions, its log shows what is in the way, for up to 100 names a run.')"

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
RULES="sh|1|0|5|0|0" plan sh/k.txt
actions "keep on primary: sh/k.txt"

begin "a file at the sync size limit syncs neither by date nor for want of a copy" synchronizeCache yes
mk cache sh/big.txt sh/new.txt
old sh/big.txt
RULES="sh|1|2|0|0|0" plan sh/big.txt sh/new.txt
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
content_is /mnt/other/sh/k.txt x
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

begin "with a share's own access time setting on, the share loop lists access times: one before the sync mark keeps a file written since" \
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
actions "keep on primary: sh/k.txt"
rm -rf "$CFGPATH" "$MOVERTUNING_OVERRIDE_CFGFOLDER"

begin "a share's age filter keeps a file the record lacks out of the share loop's list until it is older than the filter's days" \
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
actions ""
old sh/y.txt
createFilteredFilelist >/dev/null 2>"$T/loop.err"
getMoverSettings "$MOVERTUNINGCFGFILE" >/dev/null 2>&1
decideMoveActions >/dev/null 2>"$T/plan.err"
check "decideMoveActions wrote nothing on stderr" "" "$(cat "$T/plan.err")"
actions "sync unrecorded from primary: sh/y.txt"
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
notices "warning|Warning: cannot read or update the sync record \"$SYNC_RECORD\": this run does not use it to pick files, and records nothing"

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
notices "$(printf '%s\n' "warning|Warning: cannot read or update the sync record \"$SYNC_RECORD\": this run does not use it to pick files, and records nothing" \
    "normal|A total of 1 files and 0 folders representing $(bytes_to_human "$(stat -c %s /mnt/cache/sh/u.txt)") were successfully moved/synced by Mover Tuning plugin. Elapsed time:  1 sec")"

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
log_has "Warning: cannot copy the sync record to \"$SYNC_RECORD_FLASH\": a later run tries again; after a restart before then, the files synchronized since its last copy there and missing from it are checked again"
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
log_has "Warning: cannot copy the sync record to \"$SYNC_RECORD_FLASH\": a later run tries again; after a restart before then, the files synchronized since its last copy there and missing from it are checked again"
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

begin "a run that moves a file removes the copy on the flash drive before it moves, and its end writes one without that file" synchronizeCache yes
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
check "the copy is gone when the move's rsync ends" gone "$(cat "$T/at_move" 2>&1)"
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

begin "a run that moves a recorded file from an array disk removes the copy on the flash drive, and its end writes one without that file" synchronizeCache yes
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

begin "a run that could not read the record removes it and its copy on the flash drive when it moves any file, and moves it" synchronizeCache yes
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
log_has "Warning: the sync record \"$SYNC_RECORD\" cannot note this run's moves: it is removed, and the next run starts as after a restart"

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

begin "a record in a folder not the mover's that cannot be marked holds the run's moves" synchronizeCache yes
mk cache sh/n.txt
mkdir -p "$T/elsewhere" "$SYNC_RECORD_UNTRUSTED"
printf '%s\n' '2|1.0|1.0|user0/sh/k.txt' >"$T/elsewhere/${SYNC_RECORD##*/}"
ln -s "$T/elsewhere" "${SYNC_RECORD%/*}"
row 'move from primary' f sh/n.txt | list
SYNC_RECORD_OK=no
run_moves
cache_is sh sh/n.txt
log_has "Warning: cannot mark the sync record's folder \"${SYNC_RECORD%/*}\" as one the mover does not trust (\"$SYNC_RECORD_UNTRUSTED\"): this run moves no file, as a record there would be read again once the folder is put right"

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
log_has "Warning: the sync record \"$SYNC_RECORD\" cannot note this run's moves: it is removed, and the next run starts as after a restart"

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
LOGLEVEL=0 run_moves
array_is sh sh/n.txt
notices "warning|Warning: cannot remove the sync record \"$SYNC_RECORD\" or its changes \"$SYNC_RECORD.changes\", which cannot note this run's moves: delete them before the next run"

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

begin "with Unraid's move, a synchronized file whose copy is there stays on the primary and keeps its key" synchronizeCache yes movefilesTool move
mk cache sh/m.txt
copy_of sh/m.txt
mkdir -p "$T/record"
line_of sh/m.txt >"$SYNC_RECORD"
row 'move from primary' f sh/m.txt | list
SYNC_RECORD_OK=yes
run_moves
cache_is sh sh/m.txt
recorded user0/sh/m.txt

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

begin "a run that cannot remove the record's copy on the flash drive moves no file, and still synchronizes" synchronizeCache yes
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
log_count 1 "Warning: cannot remove the sync record's copy \"$SYNC_RECORD_FLASH\": this run moves no file, as a restart would bring back their records; it still synchronizes"
cache_is sh sh/d sh/m.txt sh/s.txt
array_is sh sh/s.txt
check "the unattended file stays where it is" yes "$([ -f /mnt/other/sh/u.txt ] && echo yes || echo no)"
counter NOTMOVEDFILES 2
counter NOTMOVEDFOLDERS 1
counter NOTMOVEDSIZE 4
counter SYNCFAILED 1
recorded user0/sh/k.txt user0/sh/m.txt user0/sh/s.txt
flash_holds user0/sh/k.txt user0/sh/m.txt

begin "a held move from primary holds lastCacheSync, as its file was not synced either" synchronizeCache yes
mk cache sh/m.txt sh/s.txt
mkdir -p "$T/record"
printf '%s\n' '2|1.0|1.0|user0/sh/m.txt' >"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
{ row 'move from primary' f sh/m.txt; row 'sync from primary' f sh/s.txt; } | list
SYNC_RECORD_OK=yes
PATH=$T/keepflash:$PATH run_moves
array_is sh sh/s.txt
counter SYNCFAILED 1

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
LOGLEVEL=0 PATH=$T/keepflash:$PATH run_moves
flash_holds user0/sh/m.txt
notices "warning|Warning: cannot remove the sync record's copy \"$SYNC_RECORD_FLASH\": until a later run removes or renews it, a restart brings back the lines the record dropped since, so after a restart set Resynchronize all Primary files to Secondary to Run once"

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

# kept <share/path>...: a file on the primary and its recorded copy; stale <share/path>...: a recorded copy alone
kept() { local p; mkdir -p "$T/record"; for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD"; done; }
stale() { local p; mkdir -p "$T/record"; for p; do mk user0 "$p" && line_of "$p" >>"$SYNC_RECORD"; done; }
# settled: the record's own line of share sh, as a run before this one wrote it
settled() { printf 'cache|%s||user0/sh\n' "$(stat -c %.9W /mnt/cache/sh)" >>"$SYNC_RECORD"; }
# prune [share]...: a run of the listed rows, with these shares (sh by default) listed as the share loop lists them; each
# recorded share's own line is as a run before this one wrote it, unless ORIGIN=none or the record has one
prune() {
    local s
    for s in "${@:-sh}"; do
        [ "${ORIGIN:-}" = none ] || [ ! -s "$SYNC_RECORD" ] || [ ! -d "/mnt/cache/$s" ] || grep -q "[|][|]user0/$s\$" "$SYNC_RECORD" ||
            printf 'cache|%s||user0/%s\n' "$(stat -c %.9W "/mnt/cache/$s")" "$s" >>"$SYNC_RECORD"
    done
    PRUNE_SHARES=$(printf 'cache|user0|%s\n' "${@:-sh}")
    SYNC_RECORD_OK=yes
    run_moves
}

for mode in no yes; do
    begin "a run that moves the last recorded file left on the primary keeps the copy of one gone from it, as Test Mode says: Test Mode $mode" \
        synchronizeCache yes testmode $mode
    kept sh/keep.txt
    stale sh/a.txt
    row 'move from primary' f sh/keep.txt | list
    prune
    array_is sh sh/a.txt sh/keep.txt
    counter STALENOTREMOVED 1
    log_has "Warning: [sh] none of the files recorded as synchronized is left in"
done

for mode in no yes; do
    begin "a run that synchronizes a file before the stale-copy check counts it as left on the primary, as Test Mode says: Test Mode $mode" \
        synchronizeCache yes testmode $mode
    stale sh/a.txt
    mk cache sh/new.txt
    row 'sync unrecorded from primary' f sh/new.txt | list
    prune
    counter STALEREMOVED 1
    log_lacks "none of the files recorded as synchronized is left in"
    if [ "$mode" = yes ]; then log_has 'TEST MODE: Would remove "/mnt/user0/sh/a.txt"'; else array_is sh sh/new.txt; fi
done

begin "a recorded file gone from the primary has its copy removed and its key dropped, with the folders this empties" synchronizeCache yes
kept sh/keep.txt sh/nocopy.txt
rm /mnt/user0/sh/nocopy.txt
stale sh/a/b/gone.txt sh/p/gone.txt sh/linked.txt
: >/mnt/user0/sh/p/.placeholder
ln -s nowhere /mnt/cache/sh/linked.txt
# a link on the primary whose copy is gone: the link is the file, so its key stays
ln -s nowhere /mnt/cache/sh/linkonly.txt
printf '%s\n' '1|1.0|1.0|user0/sh/linkonly.txt' >>"$SYNC_RECORD"
mk cache sh/new.txt
row 'sync from primary' f sh/new.txt | list
prune
array_is sh sh/keep.txt sh/linked.txt sh/new.txt sh/p sh/p/.placeholder
recorded user0/sh/keep.txt user0/sh/linked.txt user0/sh/linkonly.txt user0/sh/new.txt user0/sh/nocopy.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
counter STALEREMOVED 2
log_has 'Removed "/mnt/user0/sh/a/b/gone.txt", the copy of a file gone from "/mnt/cache/sh"'
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(printf '%s\n' 'normal|A total of 1 files and 0 folders representing 2B were successfully moved/synced by Mover Tuning plugin. Elapsed time:  1 sec' \
    'normal|2 copies on the secondary storage of files gone from the primary storage were removed.')"

begin "a copy changed since its sync, one reached through a link and one already gone stay, and leave the record" synchronizeCache yes
kept sh/keep.txt
stale sh/changed.txt sh/real/f.txt sh/gone.txt
printf 'y\n' >>/mnt/user0/sh/changed.txt
rm /mnt/user0/sh/gone.txt
ln -s real /mnt/user0/sh/ln
sed -i 's|user0/sh/real/f.txt$|user0/sh/ln/f.txt|' "$SYNC_RECORD"
: | list
prune
array_is sh sh/changed.txt sh/keep.txt sh/ln sh/real sh/real/f.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 0
for f in changed.txt ln/f.txt; do
    log_has "Kept \"/mnt/user0/sh/$f\", though its file is gone from \"/mnt/cache/sh\": it changed since its sync or was put there after it, or a link leads to it"
done
log_lacks gone.txt

begin "a copy made after its sync, as one Unraid's move puts back where the copy was lost, stays and leaves the record" synchronizeCache yes
kept sh/keep.txt
stale sh/back.txt
mk user0 sh/odd.txt
# a ctime no stat prints, which the check must never evaluate; begin leaves $T/ran
rm -f "$T/ran"
# shellcheck disable=SC2016 # the line holds the $( ) itself
printf '%s|x[$(touch %s)]|user0/sh/odd.txt\n' "$(stat -c '%s|%.9Y' /mnt/user0/sh/odd.txt)" "$T/ran" >>"$SYNC_RECORD"
cp -p /mnt/user0/sh/back.txt "$T/back.txt" && rm /mnt/user0/sh/back.txt
# past the clock's tick, which file times keep
sleep 0.05
cp -p "$T/back.txt" /mnt/user0/sh/back.txt
: | list
prune
array_is sh sh/back.txt sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 1
log_has 'Kept "/mnt/user0/sh/back.txt", though its file is gone from "/mnt/cache/sh": it changed since its sync or was put there after it, or a link leads to it'
check "the odd ctime ran nothing" no "$([ -e "$T/ran" ] && echo yes || echo no)"

begin "/mnt/user0 tells no birth time, so a copy's is read on the array disks: one made there after its sync stays" synchronizeCache yes
kept sh/keep.txt
mk disk1 sh/old.txt
stale sh/old.txt sh/back.txt
sleep 0.05
mk disk2 sh/back.txt
# not an array disk, though its name starts as one's
mkdir -p /mnt/disk1-old/sh && printf 'x\n' >/mnt/disk1-old/sh/old.txt
: | list
PATH=$T/fusestat:$PATH prune
array_is sh sh/back.txt sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 1
rm -rf /mnt/disk1-old

begin "a copy whose ctime alone changed since its sync goes, as do both names of a hardlinked copy" synchronizeCache yes
kept sh/keep.txt
stale sh/perm.txt
mk user0 sh/l1.txt
ln /mnt/user0/sh/l1.txt /mnt/user0/sh/l2.txt
line_of sh/l1.txt >>"$SYNC_RECORD"
line_of sh/l2.txt >>"$SYNC_RECORD"
chmod 600 /mnt/user0/sh/perm.txt
: | list
prune
array_is sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 3

begin "a copy stays while stat cannot check it, or its file on the primary or another pool, and goes when a folder there became a file" synchronizeCache yes
kept sh/keep.txt
stale sh/loop/f.txt sh/oloop/f.txt sh/nd/f.txt sh/eio.txt sh/gl/f.txt sh/moved.txt
ln -s loop /mnt/cache/sh/loop
# a copy [ -e ] cannot see, read as gone by the scan
rm -r /mnt/user0/sh/gl && ln -s gl /mnt/user0/sh/gl
mkdir -p /mnt/other/sh
ln -s oloop /mnt/other/sh/oloop
: >/mnt/cache/sh/nd
: | list
PATH=$T/eiostat:$PATH prune
array_is sh sh/eio.txt sh/gl sh/keep.txt sh/loop sh/loop/f.txt sh/moved.txt sh/oloop sh/oloop/f.txt
recorded user0/sh/eio.txt user0/sh/gl/f.txt user0/sh/keep.txt user0/sh/loop/f.txt user0/sh/moved.txt user0/sh/oloop/f.txt
counter STALEREMOVED 1
counter STALENOTREMOVED 5
# coreutils 9 says "cannot statx"
for f in cache/sh/loop/f.txt other/sh/oloop/f.txt; do
    log_has "Warning: kept \"/mnt/user0/${f#*/}\", as its file cannot be checked: stat: cannot stat"
    log_has "'/mnt/$f': Too many levels of symbolic links"
done
log_has "Warning: kept \"/mnt/user0/sh/eio.txt\", as it cannot be checked: stat: cannot stat '/mnt/user0/sh/eio.txt': Input/output error"
log_has "Warning: kept \"/mnt/user0/sh/gl/f.txt\", as it cannot be checked: stat: cannot stat"
log_has "'/mnt/user0/sh/gl/f.txt': Too many levels of symbolic links"
# other2's folder, which [ -d ] cannot see either, is checked
log_has "Warning: kept \"/mnt/user0/sh/moved.txt\", as its file cannot be checked: stat: cannot stat '/mnt/other2/sh/moved.txt': Input/output error"

begin "a copy put back since the scan keeps its key, for the next run to check" synchronizeCache yes
kept sh/keep.txt
stale sh/back.txt
rm /mnt/user0/sh/back.txt
: | list
PATH=$T/eiostat:$PATH prune
recorded user0/sh/back.txt user0/sh/keep.txt
counter STALENOTREMOVED 0
log_lacks back.txt

begin "a copy that is a link leading nowhere is removed as the copy its sync made" synchronizeCache yes
kept sh/keep.txt
ln -s /mnt/cache/sh/dl.txt /mnt/user0/sh/dl.txt
line_of sh/dl.txt >>"$SYNC_RECORD"
: | list
prune
array_is sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 1

begin "a recorded name that starts with a tab is checked and removed as itself" synchronizeCache yes
kept sh/gone.txt
stale "sh/$(printf '\t')gone.txt"
: | list
prune
array_is sh sh/gone.txt
recorded user0/sh/gone.txt

begin "test mode names the copies it would remove, and removes none, nor any key" synchronizeCache yes testmode yes
kept sh/keep.txt
stale sh/gone.txt sh/changed.txt sh/both.txt
printf 'y\n' >>/mnt/user0/sh/changed.txt
rm /mnt/user0/sh/both.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
prune
check "the copy on the flash drive stays" yes "$([ -f "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"
array_is sh sh/changed.txt sh/gone.txt sh/keep.txt
recorded user0/sh/both.txt user0/sh/changed.txt user0/sh/gone.txt user0/sh/keep.txt
log_has 'TEST MODE: Would remove "/mnt/user0/sh/gone.txt", the copy of a file gone from "/mnt/cache/sh"'
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(printf '%s\n' 'warning|TEST MODE: No files would be moved/synced by Mover Tuning plugin. Elapsed time:  1 sec' \
    'warning|TEST MODE: 1 copies on the secondary storage of files gone from the primary storage would be removed.')"
# a share with no line of its own gets none in Test Mode
sed -i '/[|][|]user0[/]sh$/d' "$SYNC_RECORD"
ORIGIN=none prune
origin

begin "a share with none of its recorded files left on the primary, as on a pool not mounted, keeps its copies, in a failure notice" synchronizeCache yes notify errorsOnly
mkdir -p /mnt/cache/sh
stale sh/a.txt sh/b.txt
: | list
prune
array_is sh sh/a.txt sh/b.txt
recorded user0/sh/a.txt user0/sh/b.txt
counter STALENOTREMOVED 2
log_has 'Warning: [sh] none of the files recorded as synchronized is left in "/mnt/cache/sh", as on a pool not mounted or replaced: the 2 copies on user0 of its files are kept. If the files were deleted, delete them from the share too.'
ELAPSED_TIME=' 1 sec' reportTotals
notices 'warning|2 copies on the secondary storage of files gone from the primary storage were not removed. If Mover Tuning logs its actions, its log says why.'

begin "a share whose primary pool was replaced keeps the copies of the files left on the old one, though a new file synced that run" synchronizeCache yes
mkdir -p "$T/record" /mnt/user0/sh
for p in sh/a.txt sh/b.txt; do mk other "$p" && cp -a "/mnt/other/$p" "/mnt/user0/$p" && line_of "$p" >>"$SYNC_RECORD"; done
mkdir -p /mnt/cache/sh
: | list
prune
# their files are not gone: no warning that would have the user delete them from the share
log_lacks 'none of the files recorded as synchronized'
mk cache sh/new.txt
row 'sync unrecorded from primary' f sh/new.txt | list
prune
array_is sh sh/a.txt sh/b.txt sh/new.txt
recorded user0/sh/a.txt user0/sh/b.txt user0/sh/new.txt
counter STALEREMOVED 0
counter STALENOTREMOVED 0

begin "a share whose folder on its pool is made anew, as on a pool replaced, keeps the copies of files not in it, as its files, and no longer records them" synchronizeCache yes
kept sh/a.txt sh/b.txt
: | list
ORIGIN=none prune
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
# a new pool of the same name: the share's folder there is made after the first, past the coarse clock's tick
rm -r /mnt/cache/sh
sleep 0.1
mk cache sh/new.txt
row 'sync unrecorded from primary' f sh/new.txt | list
prune
array_is sh sh/a.txt sh/b.txt sh/new.txt
recorded user0/sh/new.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
counter STALEREMOVED 0
counter STALENOTREMOVED 0
log_has "[sh] kept 2 copies on user0 as the share's files: they were synchronized from another folder, on another pool or made anew, or the record does not say from which, and \"/mnt/cache/sh\" holds no file of their size and date in their place"

begin "a share whose copies were synchronized from another pool keeps those of files not on its pool, whose folder is older and holds a recorded file" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt sh/b.txt sh/c.txt
rm /mnt/user0/sh/c.txt
# the pool they were synchronized from, since removed
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
: | list
prune
array_is sh sh/a.txt sh/b.txt sh/keep.txt
recorded user0/sh/keep.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
counter STALEREMOVED 0
counter STALENOTREMOVED 0
log_has "[sh] kept 2 copies on user0 as the share's files: they were synchronized from another folder, on another pool or made anew, or the record does not say from which, and \"/mnt/cache/sh\" holds no file of their size and date in their place"

begin "a share whose copies were synchronized from another pool keeps the copy of a file not the same in its place, unrecorded, so it stays when that file is deleted" synchronizeCache yes
kept sh/a.txt sh/keep.txt
# the file in a.txt's place on the share's pool is not the one its copy was synchronized from
printf 'other\n' >/mnt/cache/sh/a.txt
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
: | list
prune
recorded user0/sh/keep.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
log_has "[sh] kept 1 copies on user0 as the share's files: they were synchronized from another folder, on another pool or made anew, or the record does not say from which, and \"/mnt/cache/sh\" holds no file of their size and date in their place"
rm /mnt/cache/sh/a.txt
: | list
prune
array_is sh sh/a.txt sh/keep.txt
content_is /mnt/user0/sh/a.txt x
counter STALEREMOVED 0

begin "a share whose copies were synchronized from another pool, which now holds an older file in a copy's place, does not sync it over that copy" synchronizeCache yes
for p in sh/a.txt sh/keep.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
mkdir -p "$T/record"
for p in sh/a.txt sh/keep.txt; do line_of "$p" >>"$SYNC_RECORD"; done
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
printf 'older\n' >/mnt/cache/sh/a.txt
touch -d '2019-01-01 00:00:00' /mnt/cache/sh/a.txt
PRUNE_SHARES='cache|user0|sh'
plan sh/a.txt sh/keep.txt
actions "sync unrecorded from primary: sh/a.txt
keep on primary: sh/keep.txt"
recorded user0/sh/keep.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
run_moves
content_is /mnt/user0/sh/a.txt x
recorded user0/sh/keep.txt

begin "a share whose copies were synchronized from another pool, which now holds an older file in a copy's place, does not sync it over that copy while the record's copy on the flash drive cannot be removed" synchronizeCache yes
for p in sh/a.txt sh/keep.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
mkdir -p "$T/record"
for p in sh/a.txt sh/keep.txt; do line_of "$p" >>"$SYNC_RECORD"; done
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
printf 'older\n' >/mnt/cache/sh/a.txt
touch -d '2019-01-01 00:00:00' /mnt/cache/sh/a.txt
PRUNE_SHARES='cache|user0|sh'
PATH=$T/keepflash:$PATH plan sh/a.txt sh/keep.txt
actions "sync unrecorded from primary: sh/a.txt
keep on primary: sh/keep.txt"
PATH=$T/keepflash:$PATH run_moves
content_is /mnt/user0/sh/a.txt x
recorded user0/sh/a.txt user0/sh/keep.txt
origin 'other|1.000000000'

begin "Test Mode plans as a real run for a share whose copies were synchronized from another pool, which now holds an older file in a copy's place, and changes no record" synchronizeCache yes testmode yes
for p in sh/a.txt sh/keep.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
mkdir -p "$T/record"
for p in sh/a.txt sh/keep.txt; do line_of "$p" >>"$SYNC_RECORD"; done
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
printf 'older\n' >/mnt/cache/sh/a.txt
touch -d '2019-01-01 00:00:00' /mnt/cache/sh/a.txt
PRUNE_SHARES='cache|user0|sh'
plan sh/a.txt sh/keep.txt
actions "sync unrecorded from primary: sh/a.txt
keep on primary: sh/keep.txt"
recorded user0/sh/a.txt user0/sh/keep.txt
origin 'other|1.000000000'
run_moves
content_is /mnt/user0/sh/a.txt x
recorded user0/sh/a.txt user0/sh/keep.txt

for mode in no yes; do
    begin "a share whose copies were synchronized from another pool, with a file synchronized in the run, keeps none of its copies as another folder's at the run's end, as Test Mode says: Test Mode $mode" \
        synchronizeCache yes testmode $mode
    for p in sh/keep.txt sh/new.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
    mkdir -p "$T/record"
    line_of sh/keep.txt >"$SYNC_RECORD"
    printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
    PRUNE_SHARES='cache|user0|sh'
    plan sh/keep.txt sh/new.txt
    actions "keep on primary: sh/keep.txt
sync unrecorded from primary: sh/new.txt"
    run_moves
    log_lacks "as the share's files"
    if [ "$mode" = yes ]; then
        recorded user0/sh/keep.txt
        origin 'other|1.000000000'
    else
        recorded user0/sh/keep.txt user0/sh/new.txt
        origin "cache|$(stat -c %.9W /mnt/cache/sh)"
    fi
done

# nobirth: a stat in $T/record/nobirth that gives no birth time for /mnt/cache/sh, as on ReiserFS; begin removes it
nobirth() {
    mkdir -p "$T/record/nobirth" &&
        printf '#!/bin/bash\n[ "$*" = "-c %%.9W -- /mnt/cache/sh" ] && { echo 0; exit 0; }\nexec %q "$@"\n' "$(command -v stat)" >"$T/record/nobirth/stat" &&
        chmod 755 "$T/record/nobirth/stat"
}

begin "a share whose folder on the primary has no birth time, as on ReiserFS, keeps its copies and keys, as one made anew would look the same" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt
# the line a run wrote with no birth time
printf 'cache|0||user0/sh\n' >>"$SYNC_RECORD"
nobirth
: | list
PATH=$T/record/nobirth:$PATH prune
array_is sh sh/a.txt sh/keep.txt
recorded user0/sh/a.txt user0/sh/keep.txt
origin 'cache|0'
log_has 'Warning: [sh] its copies on user0 are kept, as the file system of "/mnt/cache/sh" gives no birth time to tell it from a folder made anew'

begin "a share moved to a pool with no birth time, which holds an older file in a copy's place, does not sync it over that copy" synchronizeCache yes
for p in sh/a.txt sh/keep.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
mkdir -p "$T/record"
for p in sh/a.txt sh/keep.txt; do line_of "$p" >>"$SYNC_RECORD"; done
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
printf 'older\n' >/mnt/cache/sh/a.txt
touch -d '2019-01-01 00:00:00' /mnt/cache/sh/a.txt
nobirth
PRUNE_SHARES='cache|user0|sh'
PATH=$T/record/nobirth:$PATH plan sh/a.txt sh/keep.txt
actions "sync unrecorded from primary: sh/a.txt
keep on primary: sh/keep.txt"
recorded user0/sh/keep.txt
origin 'cache|0'
PATH=$T/record/nobirth:$PATH run_moves
content_is /mnt/user0/sh/a.txt x
recorded user0/sh/keep.txt

begin "a soft stop while the removal checks the copies of files gone from both storages leaves the keys not yet checked" synchronizeCache yes
kept sh/keep.txt
stale sh/g1.txt sh/g2.txt
rm /mnt/user0/sh/g1.txt /mnt/user0/sh/g2.txt
# a stat that asks for a soft stop as it checks g1.txt's copy; begin removes it with $T/record
mkdir -p "$T/record/stopping"
printf '#!/bin/bash\ncase "$*" in *" /mnt/user0/sh/g1.txt") : >%q ;; esac\nexec %q "$@"\n' "$SOFTSTOPFILE" "$(command -v stat)" >"$T/record/stopping/stat"
chmod 755 "$T/record/stopping/stat"
: | list
PATH=$T/record/stopping:$PATH prune
recorded user0/sh/g2.txt user0/sh/keep.txt
log_has "Soft Stopping requested"

begin "a soft stop while the removal reads a share's keys acts on none of them" synchronizeCache yes
for p in sh/a.txt sh/keep.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
mkdir -p "$T/record"
for p in sh/a.txt sh/keep.txt; do line_of "$p" >>"$SYNC_RECORD"; done
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
printf 'older\n' >/mnt/cache/sh/a.txt
# a stat that asks for a soft stop as the removal reads a.txt's key, before keep.txt's; begin removes it with $T/record
mkdir -p "$T/record/stopping"
printf '#!/bin/bash\ncase "$*" in *" /mnt/cache/sh/a.txt") : >%q ;; esac\nexec %q "$@"\n' "$SOFTSTOPFILE" "$(command -v stat)" >"$T/record/stopping/stat"
chmod 755 "$T/record/stopping/stat"
: | list
PATH=$T/record/stopping:$PATH prune
recorded user0/sh/a.txt user0/sh/keep.txt
origin 'other|1.000000000'
log_has "Soft Stopping requested"

begin "a soft stop after the removal reads a share's last key drops none of the keys of copies synchronized from another pool" synchronizeCache yes
for p in sh/a.txt sh/keep.txt; do mk cache "$p" && old "$p" && copy_of "$p"; done
mkdir -p "$T/record"
for p in sh/a.txt sh/keep.txt; do line_of "$p" >>"$SYNC_RECORD"; done
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
printf 'older\n' >/mnt/cache/sh/a.txt
# a stat that asks for a soft stop as the removal reads keep.txt's key, its last; begin removes it with $T/record
mkdir -p "$T/record/stopping"
printf '#!/bin/bash\ncase "$*" in *" /mnt/cache/sh/keep.txt") : >%q ;; esac\nexec %q "$@"\n' "$SOFTSTOPFILE" "$(command -v stat)" >"$T/record/stopping/stat"
chmod 755 "$T/record/stopping/stat"
: | list
PATH=$T/record/stopping:$PATH prune
recorded user0/sh/a.txt user0/sh/keep.txt
origin 'other|1.000000000'
log_has "Soft Stopping requested"

begin "a share whose copies were synchronized from another pool loses the record's copy on the flash drive before their keys, so a restart cannot bring one back" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
prune
recorded user0/sh/keep.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
flash_holds user0/sh/keep.txt
array_is sh sh/a.txt sh/keep.txt

begin "a share whose copies were synchronized from another pool keeps their keys and its line while the record's copy on the flash drive cannot be removed" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
PATH=$T/keepflash:$PATH prune
recorded user0/sh/a.txt user0/sh/keep.txt
origin 'other|1.000000000'
array_is sh sh/a.txt sh/keep.txt
log_count 1 "Warning: cannot remove the sync record's copy \"$SYNC_RECORD_FLASH\": this run removes no stale copy, as a restart would bring back their records"

begin "a share first synchronized in a run that a soft stop ends before its line keeps the copies of files not in its folder made anew" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt sh/b.txt
settled
mk cache sh2/x.txt
row 'sync from primary' f sh2/x.txt | list
mkdir -p "$T/prunerm"
printf '#!/bin/sh\n%q "$@" || exit\ncase "$*" in */sh/a.txt) : >%q ;; esac\n' "$(command -v rm)" "$SOFTSTOPFILE" >"$T/prunerm/rm"
chmod 755 "$T/prunerm/rm"
PATH=$T/prunerm:$PATH ORIGIN=none prune sh sh2
log_has 'Soft Stopping requested'
recorded user0/sh/b.txt user0/sh/keep.txt user0/sh2/x.txt
check "sh2's lines after the soft stop" 0 "$(grep -c '[|][|]user0/sh2$' "$SYNC_RECORD")"
rm -f -- "$SOFTSTOPFILE"
rm -r /mnt/cache/sh2
sleep 0.1
mk cache sh2/y.txt
row 'sync from primary' f sh2/y.txt | list
ORIGIN=none prune sh2
array_is sh sh/b.txt sh/keep.txt sh2 sh2/x.txt sh2/y.txt
recorded user0/sh/b.txt user0/sh/keep.txt user0/sh2/y.txt
check "sh2's line" "cache|$(stat -c %.9W /mnt/cache/sh2)" "$(sed -nE 's#^([^|]*[|][^|]*)[|][|]user0/sh2$#\1#p' "$SYNC_RECORD")"
log_has "[sh2] kept 1 copies on user0 as the share's files: they were synchronized from another folder, on another pool or made anew, or the record does not say from which, and \"/mnt/cache/sh2\" holds no file of their size and date in their place"

begin "the files of a ZFS dataset not mounted, canmount=off too, keep their copies and keys; one deleted on a mounted dataset, inside one not mounted too, loses it" synchronizeCache yes
kept sh/keep.txt sh/child/a.txt sh/up/u.txt
stale sh/gone.txt sh/up/c.txt sh/box/b.txt sh/box/in/i.txt
printf '%s\n' /mnt/cache /mnt/cache/sh/child /mnt/cache/sh/up /mnt/cache/sh/box/in >"$T/zfs"
echo /mnt/cache/sh/box >"$T/zfs.container"
zfs unmount cache/sh/child
: | list
prune
array_is sh sh/box sh/box/b.txt sh/child sh/child/a.txt sh/keep.txt sh/up sh/up/u.txt
recorded user0/sh/box/b.txt user0/sh/child/a.txt user0/sh/keep.txt user0/sh/up/u.txt
counter STALEREMOVED 3
counter STALENOTREMOVED 0

# cache: the pool's root dataset, of which the share is a plain folder
for ds in cache/sh cache; do
    begin "a share in a ZFS dataset not mounted ($ds) keeps every copy and key, with no warning that its files are gone" synchronizeCache yes
    kept sh/a.txt
    stale sh/b.txt
    printf '%s\n' /mnt/cache "/mnt/$ds" | uniq >"$T/zfs"
    zfs unmount "$ds"
    : | list
    ORIGIN=none prune
    array_is sh sh/a.txt sh/b.txt
    recorded user0/sh/a.txt user0/sh/b.txt
    origin
    counter STALENOTREMOVED 0
    log_lacks 'none of the files recorded as synchronized'
done

begin "when zfs cannot list datasets, a share on a ZFS pool keeps its copies that run, and so does one with a ZFS pool among its other pools" synchronizeCache yes
kept sh/keep.txt
stale sh/gone.txt
mk other sh2/keep.txt
mkdir -p /mnt/user0/sh2 && cp -a /mnt/other/sh2/keep.txt /mnt/user0/sh2/keep.txt
printf '%s|user0/sh2/keep.txt\n' "$(stat -c '%s|%.9Y|%.9Z' /mnt/user0/sh2/keep.txt)" >>"$SYNC_RECORD"
stale sh2/gone.txt
settled
printf 'other|%s||user0/sh2\n' "$(stat -c %.9W /mnt/other/sh2)" >>"$SYNC_RECORD"
echo /mnt/cache >"$T/zfs"
echo list >"$T/zfs.fail"
echo 'the ZFS modules cannot be loaded' >"$T/zfs.reason"
: | list
PRUNE_SHARES=$'cache|user0|sh\nother|user0|sh2'
SYNC_RECORD_OK=yes
run_moves
array_is sh sh/gone.txt sh/keep.txt sh2 sh2/gone.txt sh2/keep.txt
recorded user0/sh/gone.txt user0/sh/keep.txt user0/sh2/gone.txt user0/sh2/keep.txt
log_has "Warning: [sh] its copies on user0 are kept this run, as zfs cannot list its datasets to tell one not mounted from deleted files: cannot list 'filesystem': the ZFS modules cannot be loaded"
log_has "Warning: [sh2] its copies on user0 are kept this run, as zfs cannot list the datasets of cache to tell one not mounted from deleted files: cannot list 'filesystem': the ZFS modules cannot be loaded"

begin "a file moved into a ZFS dataset not mounted on another pool keeps its copy and key, under a deeper one mounted on the primary too; one gone from all loses it" synchronizeCache yes
kept sh/keep.txt sh/child/a.txt sh/child/sub/b.txt
stale sh/gone.txt
printf '%s\n' /mnt/cache /mnt/cache/sh/child/sub /mnt/other /mnt/other/sh/child >"$T/zfs"
mkdir -p /mnt/other/sh/child/sub && mv /mnt/cache/sh/child/a.txt /mnt/other/sh/child/a.txt &&
    mv /mnt/cache/sh/child/sub/b.txt /mnt/other/sh/child/sub/b.txt
zfs unmount other/sh/child
: | list
prune
array_is sh sh/child sh/child/a.txt sh/child/sub sh/child/sub/b.txt sh/keep.txt
recorded user0/sh/child/a.txt user0/sh/child/sub/b.txt user0/sh/keep.txt
counter STALEREMOVED 1

begin "a file moved into a plain folder of another pool whose root ZFS dataset is not mounted keeps its copy and key; one deleted in a deeper dataset mounted there loses it" synchronizeCache yes
kept sh/keep.txt sh/a.txt
stale sh/deep/d.txt
printf '%s\n' /mnt/cache /mnt/other /mnt/other/sh/deep >"$T/zfs"
mkdir -p /mnt/other/sh && mv /mnt/cache/sh/a.txt /mnt/other/sh/a.txt
zfs unmount other
# other/sh/deep stays mounted: its folder, which the stand-in's unmount took with the root's files
mkdir -p /mnt/other/sh/deep
: | list
prune
array_is sh sh/a.txt sh/keep.txt
recorded user0/sh/a.txt user0/sh/keep.txt
counter STALEREMOVED 1

begin "a file moved into a ZFS dataset not mounted on another pool whose root is not mounted either keeps its copy and key, as does any file the root may hold" synchronizeCache yes
kept sh/keep.txt sh/child/a.txt
stale sh/gone.txt
# the other pools read as mounted, not ZFS
printf '/mnt/cache\tbtrfs\n/mnt/other2\tbtrfs\n' >"$T/fstypes"
printf '%s\n' /mnt/other /mnt/other/sh/child >"$T/zfs"
mkdir -p /mnt/other/sh/child && mv /mnt/cache/sh/child/a.txt /mnt/other/sh/child/a.txt
zfs unmount other/sh/child
zfs unmount other
: | list
prune
array_is sh sh/child sh/child/a.txt sh/gone.txt sh/keep.txt
recorded user0/sh/child/a.txt user0/sh/gone.txt user0/sh/keep.txt
counter STALEREMOVED 0

begin "with a pool as the secondary, a file moved into a ZFS dataset not mounted on an array disk keeps its copy and key" synchronizeCache yes
mkdir -p "$T/record" /mnt/user0/sh
mk cache sh/keep.txt
mk other sh/keep.txt sh/child/a.txt sh/gone.txt
for p in sh/keep.txt sh/child/a.txt sh/gone.txt; do printf '%s|other/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/other/$p")" "$p" >>"$SYNC_RECORD"; done
printf 'cache|%s||other/sh\n' "$(stat -c %.9W /mnt/cache/sh)" >>"$SYNC_RECORD"
printf '%s\n' /mnt/disk1 /mnt/disk1/sh/child >"$T/zfs"
mkdir -p /mnt/disk1/sh/child && cp -a /mnt/other/sh/child/a.txt /mnt/disk1/sh/child/a.txt
zfs unmount disk1/sh/child
: | list
PRUNE_SHARES='cache|other|sh'
SYNC_RECORD_OK=yes
run_moves
holds other sh sh/child sh/child/a.txt sh/keep.txt
recorded other/sh/child/a.txt other/sh/keep.txt
log_has 'Removed "/mnt/other/sh/gone.txt", the copy of a file gone from "/mnt/cache/sh"'

begin "with a pool as the secondary, a file gone from the primary but on the array keeps its copy, and one gone from both loses it" synchronizeCache yes
mkdir -p "$T/record" /mnt/user0/sh
mk cache sh/keep.txt
mk other sh/keep.txt sh/arr.txt sh/gone.txt
cp -a /mnt/other/sh/arr.txt /mnt/user0/sh/arr.txt
for p in sh/keep.txt sh/arr.txt sh/gone.txt; do printf '%s|other/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/other/$p")" "$p" >>"$SYNC_RECORD"; done
printf 'cache|%s||other/sh\n' "$(stat -c %.9W /mnt/cache/sh)" >>"$SYNC_RECORD"
: | list
PRUNE_SHARES='cache|other|sh'
SYNC_RECORD_OK=yes
run_moves
holds other sh sh/arr.txt sh/keep.txt
recorded other/sh/arr.txt other/sh/keep.txt
log_has 'Removed "/mnt/other/sh/gone.txt", the copy of a file gone from "/mnt/cache/sh"'

begin "a share whose folder on the secondary is missing, as on a pool not mounted, keeps the keys of its files gone from the primary" synchronizeCache yes
kept sh/keep.txt
stale sh/gone.txt
mv /mnt/user0/sh "$T/away"
: | list
prune
recorded user0/sh/gone.txt user0/sh/keep.txt
counter STALENOTREMOVED 0
mv "$T/away" /mnt/user0/sh
prune
array_is sh sh/keep.txt
recorded user0/sh/keep.txt

begin "a key the removal drops leaves the flash drive's copy too, so a restart cannot bring it back for a file moved there since" synchronizeCache yes
kept sh/keep.txt sh/x.txt
on_flash
: | list
prune
flash_holds user0/sh/keep.txt user0/sh/x.txt
# renamed away, as into a recycle bin: the copy at the old name goes
mkdir -p /mnt/cache/sh/old
mv /mnt/cache/sh/x.txt /mnt/cache/sh/old/x.txt
prune
array_is sh sh/keep.txt
flash_holds user0/sh/keep.txt
# renamed back and moved to the array, then a restart, whose run takes the record from the flash drive
mv /mnt/cache/sh/old/x.txt /mnt/cache/sh/x.txt
row 'move from primary' f sh/x.txt | list
prune
rm -rf "$T/record"
syncRecordLoad
: | list
prune
array_is sh sh/keep.txt sh/x.txt
log_lacks 'Removed "/mnt/user0/sh/x.txt"'

begin "a run with nothing to remove or drop leaves the record's copy on the flash drive as it is" synchronizeCache yes
kept sh/keep.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
: | list
prune
check "the copy stays as it is" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"

begin "a run that keeps every stale copy and drops no key leaves the record's copy on the flash drive as it is" synchronizeCache yes
kept sh/keep.txt
stale sh/eio.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
touch -d '1 hour ago' "$SYNC_RECORD_FLASH"
COPIED=$(stat -c %.9Y "$SYNC_RECORD_FLASH")
: | list
PATH=$T/eiostat:$PATH prune
array_is sh sh/eio.txt sh/keep.txt
counter STALENOTREMOVED 1
check "the copy stays as it is" "$COPIED" "$(stat -c %.9Y "$SYNC_RECORD_FLASH" 2>&1)"

begin "a run that cannot remove the record's copy on the flash drive removes no stale copy and drops no key, in a failure notice" synchronizeCache yes notify errorsOnly
kept sh/keep.txt sh2/keep.txt
stale sh/gone.txt sh/nocopy.txt sh2/gone.txt sh2/changed.txt
rm /mnt/user0/sh/nocopy.txt
printf 'y\n' >>/mnt/user0/sh2/changed.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
PATH=$T/keepflash:$PATH prune sh sh2
holds user0 sh sh/gone.txt sh/keep.txt sh2 sh2/changed.txt sh2/gone.txt sh2/keep.txt
recorded user0/sh/gone.txt user0/sh/keep.txt user0/sh/nocopy.txt user0/sh2/changed.txt user0/sh2/gone.txt user0/sh2/keep.txt
counter STALENOTREMOVED 2
log_count 1 "Warning: cannot remove the sync record's copy \"$SYNC_RECORD_FLASH\": this run removes no stale copy, as a restart would bring back their records"
ELAPSED_TIME=' 1 sec' reportTotals
notices 'warning|2 copies on the secondary storage of files gone from the primary storage were not removed. If Mover Tuning logs its actions, its log says why.'

begin "a share removes none when more than 100 of its recorded files, or more than 10 and over a tenth of them, are gone at once with a copy still on Secondary" synchronizeCache yes
mkdir -p "$T/record"
for s in max:101:910 ok:100:900 tenth:11:98 floor:10:1; do
    IFS=: read -r share n k <<<"$s"
    mkdir -p "/mnt/cache/$share/k" "/mnt/user0/$share/s"
    (cd "/mnt/cache/$share/k" && touch $(seq "$k")) && seq "$k" | awk -v p="user0/$share/k/" '{ print "1|1.0|1.0|" p $0 }' >>"$SYNC_RECORD"
    (cd "/mnt/user0/$share/s" && touch $(seq "$n") && stat -c "%s|%.9Y|%.9Z|user0/$share/s/%n" $(seq "$n")) >>"$SYNC_RECORD"
done
: | list
prune max ok tenth floor
counter STALEREMOVED 110
counter STALENOTREMOVED 112
check "max keeps its 101 copies and tenth its 11; ok and floor keep their share folders alone" "101 11 /mnt/user0/floor /mnt/user0/ok" \
    "$(ls /mnt/user0/max/s | wc -l) $(ls /mnt/user0/tenth/s | wc -l) $(find /mnt/user0/ok /mnt/user0/floor | LC_ALL=C sort | paste -sd' ')"
log_has 'Warning: [max] 101 of the 1011 files recorded as synchronized are gone from "/mnt/cache/max" with a copy still on user0, more than 100 or a tenth of them at once: those copies are kept. If the files were deleted or renamed, set Remove stale copies on Secondary (Mover Tuning settings) to Run once, or delete the copies from the share.'
log_has 'Warning: [tenth] 11 of the 109 files recorded as synchronized are gone'

begin "the limit counts gone files whose copy is still on Secondary, not those whose copy is gone too" synchronizeCache yes
mkdir -p "$T/record" /mnt/cache/sh/k /mnt/user0/sh/s
touch /mnt/cache/sh/k/1 && echo '1|1.0|1.0|user0/sh/k/1' >>"$SYNC_RECORD"
seq 101 | awk '{ print "1|1.0|1.0|user0/sh/g/" $0 }' >>"$SYNC_RECORD"
(cd /mnt/user0/sh/s && touch $(seq 9) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 9)) >>"$SYNC_RECORD"
: | list
prune
counter STALEREMOVED 9
counter STALENOTREMOVED 0
recorded user0/sh/k/1
log_lacks 'files recorded as synchronized are gone'

begin "the limit counts a gone file whose copy changed since its sync, which no run removes" synchronizeCache yes
kept sh/keep.txt
stale sh/u.txt $(printf 'sh/c%s.txt ' $(seq 11))
for i in $(seq 11); do printf 'y\n' >>"/mnt/user0/sh/c$i.txt"; done
: | list
prune
counter STALEREMOVED 0
counter STALENOTREMOVED 12
check "every copy stays" 13 "$(ls /mnt/user0/sh | wc -l)"
check "every key stays" 13 "$(grep -c '/.*/' "$SYNC_RECORD")"
log_has 'Warning: [sh] 12 of the 13 files recorded as synchronized are gone from "/mnt/cache/sh" with a copy still on user0'

begin "a copy that cannot be removed stays recorded and is counted, one whose file is back stays, and a soft stop leaves the rest" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt sh/b.txt sh/c.txt sh/d.txt sh/e.txt
mkdir -p "$T/prunerm"
# a.txt cannot be removed; removing b.txt brings c.txt back on the primary, and removing d.txt asks for a soft stop
printf '#!/bin/sh\ncase "$*" in */sh/a.txt) exit 1 ;; esac\n%q "$@" || exit\ncase "$*" in */sh/b.txt) : >%q ;; */sh/d.txt) : >%q ;; esac\n' \
    "$(command -v rm)" /mnt/cache/sh/c.txt "$SOFTSTOPFILE" >"$T/prunerm/rm"
chmod 755 "$T/prunerm/rm"
: | list
PATH=$T/prunerm:$PATH prune
array_is sh sh/a.txt sh/c.txt sh/e.txt sh/keep.txt
recorded user0/sh/a.txt user0/sh/c.txt user0/sh/e.txt user0/sh/keep.txt
counter STALEREMOVED 2
counter STALENOTREMOVED 1
log_has 'Warning: cannot remove "/mnt/user0/sh/a.txt", the copy of a file gone from "/mnt/cache/sh"'
log_has 'Soft Stopping requested'

# a change the removal cannot note, at a key whose copy is gone, at a changed copy and after a removal, ends the removal
for at in gone changed removed; do
    begin "a change the removal cannot note ends the removal: $at" synchronizeCache yes
    kept sh/keep.txt
    stale sh/a.txt sh/b.txt
    settled
    left="sh sh/b.txt sh/keep.txt"
    case $at in
    gone) rm /mnt/user0/sh/a.txt ;;
    changed) printf 'y\n' >>/mnt/user0/sh/a.txt && left="sh sh/a.txt sh/b.txt sh/keep.txt" ;;
    esac
    # a link into a missing folder: no changes to merge, and no file to write them to
    ln -s "$T/nowhere/changes" "$SYNC_RECORD.changes"
    : | list
    prune
    check "user0 holds exactly $left" "$left" "$(cd /mnt/user0 && find sh | LC_ALL=C sort | paste -sd' ')"
    log_count 1 "Warning: cannot write to \"$SYNC_RECORD.changes\": this run records nothing more in the sync record"
    counter STALEREMOVED "$([ "$at" = removed ] && echo 1 || echo 0)"
    check "the record stays" yes "$([ -s "$SYNC_RECORD" ] && echo yes || echo no)"
done

begin "a run that moves a recorded file once the record cannot note it removes the record, so no later run removes the copy" synchronizeCache yes
kept sh/m.txt
ln -s "$T/nowhere/changes" "$SYNC_RECORD.changes"
row 'move from primary' f sh/m.txt | list
prune
array_is sh sh/m.txt
check "no record" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"
log_has "Warning: the sync record \"$SYNC_RECORD\" cannot note this run's moves: it is removed, and the next run starts as after a restart"
: | list
prune
array_is sh sh/m.txt

begin "a run before the record's first line removes nothing and says nothing" synchronizeCache yes
mkdir -p "$T/record" /mnt/cache/sh /mnt/user0/sh
: | list
prune
check "no record" no "$([ -e "$SYNC_RECORD" ] && echo yes || echo no)"

# Remove stale copies on Secondary
begin "No keeps each stale copy and its key, in the log alone; a changed copy still leaves the record" synchronizeCache yes removeStaleCopies no
kept sh/keep.txt
stale sh/a.txt sh/b/c.txt sh/changed.txt sh/gone.txt
printf 'y\n' >>/mnt/user0/sh/changed.txt
rm /mnt/user0/sh/gone.txt
: | list
prune
array_is sh sh/a.txt sh/b sh/b/c.txt sh/changed.txt sh/keep.txt
recorded user0/sh/a.txt user0/sh/b/c.txt user0/sh/keep.txt
counter STALEKEPT 2
counter STALEREMOVED 0
counter STALENOTREMOVED 0
counter RUN_ONCE_READ ""
log_has 'Kept "/mnt/user0/sh/b/c.txt", the copy of a file gone from "/mnt/cache/sh": Remove stale copies on Secondary is No'
log_lacks 'Also kept'
ELAPSED_TIME=' 1 sec' reportTotals
notices 'normal|No files were moved/synced by Mover Tuning plugin. Elapsed time:  1 sec'

begin "No in Test Mode keeps the copies rather than saying it would remove them" synchronizeCache yes removeStaleCopies no testmode yes
kept sh/keep.txt
stale sh/a.txt
: | list
prune
array_is sh sh/a.txt sh/keep.txt
counter STALEKEPT 1
counter STALEREMOVED 0
log_lacks 'Would remove'

begin "No names the first 100 copies it keeps and counts the rest, with no warning of the limit" synchronizeCache yes removeStaleCopies no
mkdir -p "$T/record" /mnt/cache/sh/k /mnt/user0/sh/s
touch /mnt/cache/sh/k/1 && echo '1|1.0|1.0|user0/sh/k/1' >>"$SYNC_RECORD"
(cd /mnt/user0/sh/s && touch $(seq 102) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 102)) >>"$SYNC_RECORD"
: | list
prune
counter STALEKEPT 102
counter STALENOTREMOVED 0
check "every copy stays" 102 "$(find /mnt/user0/sh/s -type f | wc -l)"
check "every key stays" 103 "$(grep -c '/.*/' "$SYNC_RECORD")"
log_count 100 'Remove stale copies on Secondary is No'
log_has 'Also kept: 2 more copies of files gone from the primary storage, not listed'
log_lacks 'files recorded as synchronized are gone'

begin "Run once removes the copies past the limit, and the run's end sets it back to Yes" synchronizeCache yes removeStaleCopies run-once
mkdir -p "$T/record" /mnt/cache/sh/k /mnt/user0/sh/s
touch /mnt/cache/sh/k/1 && echo '1|1.0|1.0|user0/sh/k/1' >>"$SYNC_RECORD"
(cd /mnt/user0/sh/s && touch $(seq 101) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 101)) >>"$SYNC_RECORD"
: | list
prune
counter STALEREMOVED 101
counter STALENOTREMOVED 0
array_is sh
recorded user0/sh/k/1
log_lacks 'files recorded as synchronized are gone'
counter RUN_ONCE_READ "$T/cfg|removeStaleCopies"$'\n'
: >"$MOVER_LOG"
resetRunOnceMoverSettings
check "the config reads Yes" yes "$(cfg_read "$T/cfg" removeStaleCopies)"
log_has "Reset removeStaleCopies from 'run-once' to 'yes' in $T/cfg"

begin "Run once is used up by a run with no sync record yet" synchronizeCache yes removeStaleCopies run-once
mkdir -p "$T/record" /mnt/cache/sh /mnt/user0/sh
: | list
prune
counter RUN_ONCE_READ "$T/cfg|removeStaleCopies"$'\n'

begin "Run once stays set after a run that cannot remove the record's copy on the flash drive" synchronizeCache yes removeStaleCopies run-once
kept sh/keep.txt
stale sh/gone.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
PATH=$T/keepflash:$PATH prune
holds user0 sh sh/gone.txt sh/keep.txt
counter RUN_ONCE_READ ""

begin "Run once stays set after a soft stop during the removal" synchronizeCache yes removeStaleCopies run-once
kept sh/keep.txt
stale sh/a.txt sh/b.txt
mkdir -p "$T/prunerm"
printf '#!/bin/sh\n%q "$@" || exit\ncase "$*" in */sh/a.txt) : >%q ;; esac\n' "$(command -v rm)" "$SOFTSTOPFILE" >"$T/prunerm/rm"
chmod 755 "$T/prunerm/rm"
: | list
PATH=$T/prunerm:$PATH prune
array_is sh sh/b.txt sh/keep.txt
counter STALEREMOVED 1
counter RUN_ONCE_READ ""

begin "the share loop lists for removal each cache:yes share that synchronizes, and no other" synchronizeCache yes
mkdir -p "$T/shares" /mnt/cache/yes /mnt/cache/pre /mnt/user0/pre
printf 'shareUseCache="yes"\nshareCachePool="cache"\n' >"$T/shares/yes.cfg"
printf 'shareUseCache="prefer"\nshareCachePool="cache"\n' >"$T/shares/pre.cfg"
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered createFilteredFilelist >/dev/null 2>&1
check "the shares listed" "cache|user0|yes" "$(printf '%s' "$PRUNE_SHARES")"
setting synchronizeCache no
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered createFilteredFilelist >/dev/null 2>&1
check "the shares listed with Synchronize off" "" "$(printf '%s' "$PRUNE_SHARES")"
rm -f "$T/shares/yes.cfg" "$T/shares/pre.cfg"

begin "the share loop lists no cache:yes share whose pool holds no folder of it, which Rebalance still walks" synchronizeCache yes \
    rebalanceShares yes
mkdir -p "$T/shares" "$POOLCFG_DIR"
touch "$POOLCFG_DIR/cache.cfg" "$POOLCFG_DIR/other.cfg"
mk other yes/f.txt
printf 'shareUseCache="yes"\nshareCachePool="cache"\n' >"$T/shares/yes.cfg"
CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered createFilteredFilelist >/dev/null 2>&1
check "the shares listed" "" "$(printf '%s' "$PRUNE_SHARES")"
check "the files listed" /mnt/other/yes/f.txt "$(awk -F'|' 'NR > 1 { print $13 }' "$T/filtered")"
rm -rf "$T/shares/yes.cfg" "$POOLCFG_DIR"

finish
