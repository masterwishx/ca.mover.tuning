#!/bin/bash
# shellcheck disable=SC1091,SC2034 # lib.sh is sourced from this folder and reads CASE
# The list of copies Synchronize left before the sync record: once per cache:yes share that synchronized before, when its
# storage is mounted, each file on its secondary storage with no name of its own on the share's other storage and no record
# line but a twin on a pool, through the real share loop and listOldCopies; then the real age_mover start.
. "$(dirname "$0")/lib.sh"
ident_cfg

LIST=$T/boot/ca.mover.tuning/old-copies.txt
TITLE='Copies left before the sync record'
yes='shareUseCache="yes"\nshareCachePool="cache"'
REAL_FIND=$(PATH=${PATH#"$T/bin:"} command -v find)
# line_of <count> <list>: the old copies' line in the run's notice
line_of() {
    echo ">• $1 files may be copies Synchronize left under old names: $2 lists them"
}
# synced_before: the global config holds a lastCacheSync, as after a sync by an earlier version
synced_before() { cfg_set "$T/cfg" lastCacheSync 1700000000 && getMoverSettings "$T/cfg" >/dev/null 2>&1; }
# twin <pool> <path> <array path>: a 2-byte file on the pool and one on the array, of a modification second no other pair has
TWIN_AT=1700000000
twin() {
    TWIN_AT=$((TWIN_AT + 1))
    mk "$1" "$2" && mk user0 "$3" && touch -d "@$TWIN_AT.123456789" "/mnt/$1/$2" "/mnt/user0/$3"
}
# record_line <share/path>: the sync record's line of its copy on /mnt/user0, as stat sees it now
record_line() { printf '%s|user0/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/user0/$1")" "$1"; }
# looked [share cfg [stderr]]: the share loop of share sh, then listOldCopies, as planAndMove runs them, with $BETWEEN run
# between them and the pools $POOLS set up (cache and other); stderr is that text
looked() {
    local p pools
    read -ra pools <<<"${POOLS-cache other}"
    rm -rf "$POOLCFG_DIR" "$T/filtered"
    mkdir -p "$T/shares" "$POOLCFG_DIR" && printf '%b\n' "${1:-$yes}" >"$T/shares/sh.cfg"
    for p in "${pools[@]}"; do touch "$POOLCFG_DIR/$p.cfg"; done
    (
        CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered HELD_FILELIST=$T/held overrideFlag=0
        createFilteredFilelist || exit
        eval "${BETWEEN:-}"
        listOldCopies
    ) >/dev/null 2>"$T/plan.err"
    check "the share loop and listOldCopies wrote ${2:-nothing} on stderr" "${2:-}" "$(cat "$T/plan.err")"
}
# listed [line]...: the list's lines below its header
listed() {
    check "the list's lines: ${*:-none}" "$( (($#)) && printf '%s\n' "$@")" "$(grep -v '^#' "$LIST" 2>&1)"
}
# mk_bytes: stdin as /mnt/user0/sh/old.txt
mk_bytes() { mkdir -p /mnt/user0/sh && cat >/mnt/user0/sh/old.txt; }
# shares_checked [share]...: the shares the list names as looked at, each on a dated line
shares_checked() {
    check "the shares the list names as checked: ${*:-none}" "$( (($#)) && printf '%s\n' "$@")" \
        "$(sed -n 's/^# Share checked on [0-9]\{4\}-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]: //p' "$LIST" 2>&1)"
}
# shares_due [share]...: the shares the list's first look named as due, in any order
shares_due() {
    check "the shares the list names as due: ${*:-none}" "$( (($#)) && printf '%s\n' "$@" | sort)" \
        "$(sed -n 's/^# Share to check: //p' "$LIST" 2>&1 | sort)"
}
unlisted() { check "no list and no folder for it" no "$([ -e "${LIST%/*}" ] && echo yes || echo no)"; }
no_list() { check "no list" no "$([ -e "$LIST" ] && echo yes || echo no)"; }
# saved_due <share>...: a list that names the shares due and lists no pair, with no share checked
saved_due() { listed; shares_due "$@"; shares_checked; }
# stand_in <command> <words> <script>: <command> runs the script when its arguments hold these words, else the real one
stand_in() {
    printf '#!/bin/bash\ncase " $* " in *%q*) %s ;; esac\nexec %s "$@"\n' " $2" "$3" "$(PATH=${PATH#"$T/bin:"} command -v "$1")" \
        >"$T/bin/$1"
    chmod 755 "$T/bin/$1"
    hash -r
}
unstand() { rm -f "$T/bin/$1"; hash -r; }
POOLS_WALK="/mnt/cache/sh -mindepth 1 -printf %y|%s"
ARRAY_WALK="/mnt/user0/sh -type f -printf %s|%T@"
OLD='"/mnt/user0/sh/old.txt"	"/mnt/cache/sh/new.txt"'
OLD2='"/mnt/user0/sh2/old.txt"	"/mnt/other/sh2/new.txt"'

begin "a renamed file's copy on the array is listed with its new name on the pool, and stays there" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
looked
listed "$OLD"
check "the list's header says nothing was removed" \
    "# Each may be a copy Synchronize left under a name its file no longer has, before the sync record. Mover Tuning removed none of them." \
    "$(sed -n 2p "$LIST")"
check "the list's third line names the share due" "# Share to check: sh" "$(sed -n 3p "$LIST")"
shares_checked sh
there /mnt/user0/sh/old.txt
# the notice waits for the run's totals (reportTotals)
notices ""
log_has "Listed 1 files that may be copies Synchronize left under old names before the sync record: \"$LIST\""

fresh synchronizeCache yes
synced_before
rm -f "$NOTIFY_LOG" "$MOVER_LOG"
twin cache sh/new2.txt sh/old2.txt
looked
listed "$OLD"
log_lacks "$TITLE"
notices ""

begin "a copy at its own name on the pool, or of another time, size or no bytes, is not listed: the list says none" \
    synchronizeCache yes
synced_before
mk cache sh/same.txt sh/b.txt sh/c.txt
cp -a /mnt/cache/sh/same.txt /mnt/user0/sh/same.txt 2>/dev/null || { mkdir -p /mnt/user0/sh && cp -a /mnt/cache/sh/same.txt /mnt/user0/sh/; }
mk user0 sh/a.txt
touch -d '2020-01-01 00:00:00.5' /mnt/user0/sh/a.txt
printf 'xyz\n' >/mnt/user0/sh/d.txt
touch -r /mnt/cache/sh/c.txt /mnt/user0/sh/d.txt
: >/mnt/cache/sh/e1
: >/mnt/user0/sh/e2
touch -r /mnt/cache/sh/e1 /mnt/user0/sh/e2
looked
there "$LIST"
listed
notices ""
log_has "Found no copy left under an old name before the sync record in sh"

begin "a copy whose time lost its fraction of a second is listed, as same_copy takes it for a copy" synchronizeCache yes
synced_before
mk cache sh/new.txt
mk user0 sh/old.txt
touch -d '@1700000500.123456789' /mnt/cache/sh/new.txt
touch -d '@1700000500' /mnt/user0/sh/old.txt
looked
listed "$OLD"

begin "a share that no longer synchronizes is looked at too"
synced_before
twin cache sh/new.txt sh/old.txt
looked
listed "$OLD"

begin "a file at the copy's name on another pool keeps it off the list; a twin on another pool lists it" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mk other sh/old.txt
twin other sh/n2.txt sh/o2.txt
looked
listed '"/mnt/user0/sh/o2.txt"	"/mnt/other/sh/n2.txt"'

begin "a Mover Tuning temporary name on the pool is no twin" synchronizeCache yes
synced_before
twin cache sh/.ca.mover.tuning.x sh/old.txt
looked
listed

begin "names with a space, a quote, a backslash and a newline are listed one pair each, in name order" synchronizeCache yes
synced_before
twin cache 'sh/new "q".txt' 'sh/old \ x.txt'
twin cache $'sh/n\nl.txt' $'sh/o\nl.txt'
# the share loop's own line: it moves no such name
looked "$yes" 'Skipping a name holding a line break: /mnt/cache/sh/n?l.txt'
listed $'"/mnt/user0/sh/o\nl.txt"\t"/mnt/cache/sh/n\nl.txt"' '"/mnt/user0/sh/old \\ x.txt"	"/mnt/cache/sh/new \"q\".txt"'

begin "with no lastCacheSync, nothing is looked at" synchronizeCache yes
twin cache sh/new.txt sh/old.txt
looked
unlisted
log_lacks "$TITLE"

begin "a share override's lastCacheSync alone makes the look due"
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' 'lastCacheSync="1700000000"' >"$T/shareOverrideConfig/sh.cfg"
twin cache sh/new.txt sh/old.txt
looked
listed "$OLD"
rm -rf "$T/shareOverrideConfig"

begin "a share whose override synchronizes but never did is not looked at, though the global config synchronized before"
synced_before
mkdir -p "$T/shareOverrideConfig"
printf '%s\n' 'moverOverride="yes"' 'synchronizeCache="yes"' >"$T/shareOverrideConfig/sh.cfg"
twin cache sh/new.txt sh/old.txt
looked
unlisted
log_lacks "$TITLE"
rm -rf "$T/shareOverrideConfig"

begin "a sync record in RAM and its folder on the flash drive, as after a version with the record: the look comes, and leaves out a copy the record holds" \
    synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
twin cache sh/n2.txt sh/kept.txt
mkdir -p "${SYNC_RECORD%/*}" "${LIST%/*}"
record_line sh/kept.txt >"$SYNC_RECORD"
looked
listed "$OLD"

begin "the record's changes not merged, or its copy on the flash drive only: the look waits for the run that loads it" \
    synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "${SYNC_RECORD%/*}"
: >"$SYNC_RECORD"
: >"$SYNC_RECORD.changes"
looked
unlisted
log_lacks "$TITLE"
rm -f "$SYNC_RECORD" "$SYNC_RECORD.changes"
mkdir -p "${SYNC_RECORD_FLASH%/*}"
printf '2|1.000000000|1.000000000|user0/sh/x.txt\n' | gzip >"$SYNC_RECORD_FLASH"
looked
no_list
log_lacks "$TITLE"
: >"$SYNC_RECORD"
looked
listed "$OLD"

begin "Test Mode lists nothing and leaves the look due" synchronizeCache yes testmode yes
synced_before
twin cache sh/new.txt sh/old.txt
looked
unlisted
fresh synchronizeCache yes
synced_before
looked
listed "$OLD"

begin "the pass before Unraid's move does not look" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
SYNCED_PASS=yes looked
unlisted

begin "a soft stop asked during the look: no list, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
stand_in find "$ARRAY_WALK" "touch $(printf %q "$SOFTSTOPFILE")"
looked
no_list
log_has 'Soft Stopping requested'
unstand find
rm -f "$SOFTSTOPFILE"
fresh synchronizeCache yes
synced_before
looked
listed "$OLD"

begin "a soft stop asked after the share loop took the share: nothing is walked, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
BETWEEN="touch $(printf %q "$SOFTSTOPFILE")" looked
unlisted
log_lacks "$TITLE"
rm -f "$SOFTSTOPFILE"
fresh synchronizeCache yes
synced_before
looked
listed "$OLD"

for walk in "$POOLS_WALK" "$ARRAY_WALK"; do
    side=${walk%% *}
    begin "a walk of $side that fails: the share saved as due, a warning, and the next run lists" synchronizeCache yes
    synced_before
    twin cache sh/new.txt sh/old.txt
    stand_in find "$walk" "echo \"find: '$side/x': Input/output error\" >&2; exit 1"
    looked
    saved_due sh
    log_has "Warning: [sh] cannot look for copies left before the sync record: find: '$side/x': Input/output error. The next run tries again"
    unstand find
    looked
    listed "$OLD"
    # as findutils does for a folder removed during its walk, even with -ignore_readdir_race
    for said in 'No such file or directory' 'Not a directory'; do
        begin "find's \"$said\" for a name gone from $side during its walk is no failure: the list comes" synchronizeCache yes
        synced_before
        twin cache sh/new.txt sh/old.txt
        stand_in find "$walk" "$(printf %q "$REAL_FIND") \"\$@\"; echo \"find: '$side/x': $said\" >&2; exit 1"
        looked
        listed "$OLD"
        log_lacks 'cannot look for copies'
        unstand find
    done
done

begin "a list that cannot be written: a warning, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
stand_in mv "$LIST" "echo 'mv: cannot move: Read-only file system' >&2; exit 1"
looked
no_list
log_has "Warning: cannot write \"$LIST\": the next run tries again"
unstand mv
looked
listed "$OLD"

begin "a flash drive folder that cannot be made: a warning, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
rm -rf "${T:?}/boot"
: >"$T/boot"
looked
log_has "Warning: cannot make \"${LIST%/*}\" for the list of copies left before the sync record: the next run tries again"
rm -f "$T/boot"
mkdir -p "$T/boot"
looked
listed "$OLD"

begin "a link leading nowhere at the flash drive folder: a warning, and the link stays" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
ln -s "$T/nowhere" "${LIST%/*}"
looked
check "the link is still there" yes "$([ -L "${LIST%/*}" ] && echo yes || echo no)"
log_has "Warning: cannot make \"${LIST%/*}\" for the list of copies left before the sync record: the next run tries again"

begin "a soft stop asked before the share loop: no list, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
touch "$SOFTSTOPFILE"
looked
unlisted
rm -f "$SOFTSTOPFILE"
fresh synchronizeCache yes
synced_before
looked
listed "$OLD"

begin "a walk that fails for one share: the other share is listed, and that one by the next run" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "$T/shares" && printf '%b\n' 'shareUseCache="yes"\nshareCachePool="other"' >"$T/shares/sh2.cfg"
twin other sh2/new.txt sh2/old.txt
stand_in find "$POOLS_WALK" "echo \"find: '/mnt/cache/sh/x': Input/output error\" >&2; exit 1"
looked
listed "$OLD2"
shares_checked sh2
log_has "Warning: [sh] cannot look for copies left before the sync record: find: '/mnt/cache/sh/x': Input/output error. The next run tries again"
unstand find
looked
listed "$OLD2" "$OLD"
shares_checked sh2 sh
rm -f "$T/shares/sh2.cfg"

begin "a pool or the array not mounted: a warning, nothing walked, the share saved as due, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
stand_in find "-printf %" "printf '%s\\n' \"\$*\" >>$(printf %q "$T/find.args")"
# the share loop skips the share too, so nothing may call find
: >"$T/find.args"
for up in /mnt/cache /mnt/user0; do
    printf '%s\n' "$up" >"$T/mounts"
    looked
    saved_due sh
    log_has "Warning: [sh] cannot look for copies left before the sync record: \"$( [ "$up" = /mnt/cache ] && echo /mnt/user0 || echo /mnt/cache)\" is not mounted. The next run tries again"
done
check "nothing was walked for the look" "" "$(grep -e '-printf %y|%s|%T@|%H' -e '-type f -printf %s|%T@|%P' "$T/find.args" 2>&1)"
unstand find
rm -f "$T/find.args"
pools_mounted
looked
listed "$OLD"

begin "a pool set up but not mounted, its folder under /mnt gone: the other share is listed, and that one once it is mounted" \
    synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "$T/shares" && printf '%b\n' 'shareUseCache="yes"\nshareCachePool="other"' >"$T/shares/sh2.cfg"
mk other sh2/a.txt
mv /mnt/cache "$T/cache.away"
printf '%s\n' /mnt/other /mnt/user0 >"$T/mounts"
looked
listed
shares_due sh sh2
shares_checked sh2
log_has "Warning: [sh] cannot look for copies left before the sync record: \"/mnt/cache\" is not mounted. The next run tries again"
mv "$T/cache.away" /mnt/cache
pools_mounted
rm -f "$MOVER_LOG"
looked
listed "$OLD"
shares_checked sh2 sh
log_lacks 'cannot look for copies'
rm -f "$T/shares/sh2.cfg"

begin "the array not mounted, its folder under /mnt gone, as a run with two pools goes on: the share saved as due, and the next run lists" \
    synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mv /mnt/user0 "$T/user0.away"
printf '%s\n' /mnt/cache /mnt/other >"$T/mounts"
looked
saved_due sh
log_has "Warning: [sh] cannot look for copies left before the sync record: \"/mnt/user0\" is not mounted. The next run tries again"
mv "$T/user0.away" /mnt/user0
pools_mounted
looked
listed "$OLD"

begin "a share on a pool removed from the server, primary or secondary, is left out, and the others are listed" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "$T/shares"
printf '%b\n' 'shareUseCache="yes"\nshareCachePool="gone"' >"$T/shares/sh2.cfg"
printf '%b\n' 'shareUseCache="yes"\nshareCachePool="cache"\nshareCachePool2="gone2"' >"$T/shares/sh3.cfg"
looked
listed "$OLD"
shares_checked sh
rm -f "$T/shares/sh2.cfg" "$T/shares/sh3.cfg"

begin "a list whose header cannot be written, with no copy to list: a warning, no list, and the next run lists" synchronizeCache yes
synced_before
mkdir -p "${LIST%/*}" && ln -s /dev/full "$LIST.tmp"
looked
no_list
log_has "Warning: cannot write \"$LIST\": the next run tries again"
looked
listed

begin "a share whose secondary storage is a pool: its copy there is listed" synchronizeCache yes
synced_before
mk cache sh/new.txt
mk other sh/old.txt
touch -d '@1700000000.5' /mnt/cache/sh/new.txt /mnt/other/sh/old.txt
looked 'shareUseCache="yes"\nshareCachePool="cache"\nshareCachePool2="other"'
listed '"/mnt/other/sh/old.txt"	"/mnt/cache/sh/new.txt"'

begin "a share whose secondary storage is a pool: a name on the array is its own, and a file there is no twin" synchronizeCache yes
synced_before
mk cache sh/new.txt
mk other sh/a.txt sh/b.txt
mk user0 sh/a.txt sh/c.txt
touch -d '@1700000600.5' /mnt/cache/sh/new.txt /mnt/other/sh/a.txt
touch -d '@1700000700.5' /mnt/other/sh/b.txt /mnt/user0/sh/c.txt
looked 'shareUseCache="yes"\nshareCachePool="cache"\nshareCachePool2="other"'
listed

begin "a share with no folder on its secondary storage: the list says none" synchronizeCache yes
synced_before
mk cache sh/new.txt
looked
listed
log_lacks 'cannot look for copies'

begin "a share with no folder on its pool, which the share loop skips: a twin on another pool lists its copy" synchronizeCache yes
synced_before
twin other sh/x.txt sh/old.txt
looked
listed '"/mnt/user0/sh/old.txt"	"/mnt/other/sh/x.txt"'
log_lacks 'cannot look for copies'

begin "a share with no folder on any pool: the list says none, and no pool is walked" synchronizeCache yes
synced_before
mk user0 sh/old.txt
stand_in find "-printf %y|%s|%T@|%H" "printf '%s\\n' \"\$*\" >>$(printf %q "$T/find.args")"
looked
listed
check "no pool was walked" "" "$(cat "$T/find.args" 2>/dev/null)"
unstand find
rm -f "$T/find.args"

begin "a share's pool that the pools' settings do not list is walked still" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
POOLS=other looked
listed "$OLD"

begin "a temporary folder that cannot be made: a warning, no list, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
: >"$T/notadir"
BETWEEN="export TMPDIR=$(printf %q "$T/notadir")" looked
no_list
log_has "Warning: cannot make a temporary folder to look for copies left before the sync record: the next run tries again"
rm -f "$T/notadir"
looked
listed "$OLD"

begin "an awk that fails with no word on stderr: the share saved as due, a warning, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
# it reads its walks to their end first, as one that quits at once can leave them starting after the run cleaned up
# shellcheck disable=SC2016 # the stand-in expands its own $f
stand_in awk "-v ROOT=/mnt/user0/sh" 'for f; do [[ $f != /dev/fd/* ]] || cat "$f" >/dev/null; done; exit 1'
looked
saved_due sh
log_has "Warning: [sh] cannot look for copies left before the sync record: awk exited 1. The next run tries again"
unstand awk
looked
listed "$OLD"

# the array's dataset shows its .zfs under /mnt/user0
begin "a dataset's snapshots, which snapdir=visible shows in its .zfs, are neither twins nor copies" synchronizeCache yes
synced_before
printf '%s\n' /mnt/cache/sh /mnt/disk1/sh >"$T/zfs"
# a pool file deleted since its snapshot, and a snapshot on the array side of a file still on the pool
mk cache sh/.zfs/snapshot/s1/old.txt
mk user0 sh/old.txt
touch -d '@1700000800.5' /mnt/cache/sh/.zfs/snapshot/s1/old.txt /mnt/user0/sh/old.txt
twin cache sh/new.txt sh/.zfs/snapshot/s1/x.txt
looked
listed

begin "a plain folder named .zfs on the pool is a folder like any other: a copy of its file is listed" synchronizeCache yes
synced_before
twin cache sh/.zfs/new.txt sh/old.txt
looked
listed '"/mnt/user0/sh/old.txt"	"/mnt/cache/sh/.zfs/new.txt"'

begin "a folder on the pool of a copy's size and time is no twin" synchronizeCache yes
synced_before
mkdir -p /mnt/cache/sh/dir
head -c "$(stat -c %s /mnt/cache/sh/dir)" /dev/zero | mk_bytes
touch -d '@1700000000.5' /mnt/cache/sh/dir /mnt/user0/sh/old.txt
looked
listed

begin "a cache:prefer share is not looked at" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
looked 'shareUseCache="prefer"\nshareCachePool="cache"'
unlisted
log_lacks "$TITLE"

begin "the pools' walk reads each pool's folder of the share once" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mk other sh/x.txt
stand_in find "-printf %y|%s|%T@|%H" "printf '%s\\n' \"\$*\" >>$(printf %q "$T/find.args")"
looked
check "the pools' walk" '/mnt/cache/sh /mnt/other/sh -mindepth 1 -printf %y|%s|%T@|%H|%P\0' "$(cat "$T/find.args")"
unstand find
rm -f "$T/find.args"

begin "the pools' walk goes straight to the matching: no temporary file holds a pool's name while the array is walked" \
    synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
TMPDIR_WAS=$TMPDIR
export TMPDIR=$T/tmpd
mkdir -p "$TMPDIR"
stand_in find "$ARRAY_WALK" "find $(printf %q "$TMPDIR") -mindepth 2 -type f -exec grep -laF new.txt {} + >>$(printf %q "$T/kept")"
looked
check "no temporary file held new.txt during the array's walk" "" "$(cat "$T/kept")"
listed "$OLD"
unstand find
export TMPDIR=$TMPDIR_WAS
rm -rf "$T/tmpd" "$T/kept"

begin "the list is in name order" synchronizeCache yes
synced_before
for n in d b a c; do twin cache "sh/new-$n.txt" "sh/old-$n.txt"; done
looked
listed '"/mnt/user0/sh/old-a.txt"	"/mnt/cache/sh/new-a.txt"' '"/mnt/user0/sh/old-b.txt"	"/mnt/cache/sh/new-b.txt"' \
    '"/mnt/user0/sh/old-c.txt"	"/mnt/cache/sh/new-c.txt"' '"/mnt/user0/sh/old-d.txt"	"/mnt/cache/sh/new-d.txt"'

begin "a pool file of two listed copies' size and time marks both, and a copy with its own twin is not marked" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mk user0 sh/older.txt
touch -r /mnt/user0/sh/old.txt /mnt/user0/sh/older.txt
twin cache sh/n2.txt sh/o2.txt
looked
listed '"/mnt/user0/sh/o2.txt"	"/mnt/cache/sh/n2.txt"' \
    '"/mnt/user0/sh/old.txt"	"/mnt/cache/sh/new.txt"	(its pool file pairs with 2 listed files: compare before deleting)' \
    '"/mnt/user0/sh/older.txt"	"/mnt/cache/sh/new.txt"	(its pool file pairs with 2 listed files: compare before deleting)'

begin "a share that synchronizes after the list's first look is not looked at: its copies are in the record" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
looked
mkdir -p "$T/shares" && printf '%b\n' 'shareUseCache="yes"\nshareCachePool="other"' >"$T/shares/sh2.cfg"
twin other sh2/new.txt sh2/old.txt
rm -f "$MOVER_LOG"
looked
listed "$OLD"
shares_due sh
shares_checked sh
log_lacks "$TITLE"
rm -f "$T/shares/sh2.cfg"

begin "a first look that can look at no share saves the shares due: a share synchronizing later is not looked at" \
    synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mv /mnt/cache "$T/cache.away"
printf '%s\n' /mnt/other /mnt/user0 >"$T/mounts"
looked
saved_due sh
log_lacks "Found no copy"
mv "$T/cache.away" /mnt/cache
pools_mounted
mkdir -p "$T/shares" && printf '%b\n' 'shareUseCache="yes"\nshareCachePool="other"' >"$T/shares/sh2.cfg"
twin other sh2/new.txt sh2/old.txt
looked
listed "$OLD"
shares_due sh
shares_checked sh
rm -f "$T/shares/sh2.cfg"

begin "two shares looked at in one run: each pair once, under its own share's line" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "$T/shares" && printf '%b\n' 'shareUseCache="yes"\nshareCachePool="other"' >"$T/shares/sh2.cfg"
twin other sh2/new.txt sh2/old.txt
looked
shares_due sh sh2
check "each pair under its share's line" "$(printf '%s\n' "sh|$OLD" "sh2|$OLD2" | sort)" \
    "$(awk -F': ' '/^# Share checked on /{s=$NF; next} /^#/{next} {print s "|" $0}' "$LIST" | sort)"
rm -f "$T/shares/sh2.cfg"

begin "a list from before shares were named in it: no share is looked at again" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "${LIST%/*}"
printf '# Listed by Mover Tuning on 2026-12-16 00:00:01: ...\n# Shares checked: other\n' >"$LIST"
looked
check "the list is as it was" $'# Listed by Mover Tuning on 2026-12-16 00:00:01: ...\n# Shares checked: other' "$(cat "$LIST")"
log_lacks "$TITLE"

begin "a list that cannot be read: a warning, nothing looked at, and the next run lists" synchronizeCache yes
synced_before
twin cache sh/new.txt sh/old.txt
mkdir -p "$LIST"
looked
log_has "Warning: cannot read \"$LIST\", the list of copies left before the sync record: the next run tries again"
log_lacks "$TITLE"
rmdir "$LIST"
looked
listed "$OLD"

# the real age_mover start, on Unraid's paths: the look comes before the moves, which take new.txt off the pool
unraid_paths
FLASH=/boot/ca.mover.tuning
cat >"$T/bin/logger" <<'EOF'
#!/bin/bash
:
EOF
chmod 755 "$T/bin/logger"
echo 'version="7.2.0"' >/etc/unraid-version
export MOVER_RUN_METHOD=cron
# started: the real age_mover start; its output is the log
started() {
    rm -f "$NOTIFY_LOG"
    (cd "$T/cwd" && bash "$AM" start) >"$T/out" 2>"$T/err"
    check "the run exited 0" 0 "$?"
    check "the run's stderr held nothing" "" "$(cat "$T/err")"
    cp "$T/out" "$MOVER_LOG"
}
share "the first run after the update lists the old copy before its moves, sends its notice with the run's totals under Notify Moved only, and the next run does not look again" yes \
    movingThreshold 0 freeingThreshold 0 loggingFolder "$T/logs" notify movedOnly
cfg_set "$CFG" lastCacheSync 1700000000
rm -rf "$FLASH" /tmp/ca.mover.tuning-sync "$T/logs"
twin cache sh/new.txt sh/old.txt
started
check "the list's lines" "$OLD" "$(grep -v '^#' "$FLASH/old-copies.txt" 2>&1)"
gone /mnt/cache/sh/new.txt
check "the run's notice holds the list's line" 1 "$(grep -cxF -- "$(line_of 1 "$FLASH/old-copies.txt")" "$NOTIFY_LOG")"
log_has "1 files on the secondary storage have the size and modification time, to the second, of a file of their share at another name on a pool: they may be copies Synchronize left under old names. $FLASH/old-copies.txt lists them, and Mover Tuning removes none of them."
twin cache sh/n3.txt sh/o3.txt
started
check "the list's lines after the next run" "$OLD" "$(grep -v '^#' "$FLASH/old-copies.txt" 2>&1)"
log_lacks "$TITLE"

share "a look that fails in a run that synchronizes and makes the sync record: the share saved as due, and the next run lists" yes \
    movingThreshold 100 freeingThreshold 0 synchronizeCache yes loggingFolder "$T/logs"
cfg_set "$CFG" lastCacheSync 1700000000
rm -rf "$FLASH" /tmp/ca.mover.tuning-sync "$T/logs"
twin cache sh/new.txt sh/old.txt
stand_in find "$POOLS_WALK" "echo \"find: '/mnt/cache/sh/x': Input/output error\" >&2; exit 1"
started
there "$FLASH/sync.record.gz"
there /mnt/user0/sh/new.txt
check "the list below its header after the failed look" "# Share to check: sh" "$(sed 1,2d "$FLASH/old-copies.txt" 2>&1)"
log_has "Warning: [sh] cannot look for copies left before the sync record: find: '/mnt/cache/sh/x': Input/output error. The next run tries again"
unstand find
started
check "the list's lines" "$OLD" "$(grep -v '^#' "$FLASH/old-copies.txt" 2>&1)"

share "logs on the flash drive: their age removes an old log, never the list beside them" yes \
    movingThreshold 0 freeingThreshold 0 loggingFolder /boot logfilesDaysold 1
cfg_set "$CFG" lastCacheSync 1700000000
rm -rf "$FLASH" /tmp/ca.mover.tuning-sync
mkdir -p "$FLASH"
printf '# kept\n' >"$FLASH/old-copies.txt"
printf 'x\n' >"$FLASH/old.txt"
touch -d '30 days ago' "$FLASH/old-copies.txt" "$FLASH/old.txt"
twin cache sh/new.txt sh/old.txt
started
check "the list is the one kept" "# kept" "$(cat "$FLASH/old-copies.txt" 2>&1)"
gone "$FLASH/old.txt"
rm -rf "$FLASH" /tmp/ca.mover.tuning-sync /boot/config /etc/unraid-version "$T/bin/logger"

finish
