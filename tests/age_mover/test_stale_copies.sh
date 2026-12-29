#!/bin/bash
# Remove stale copies on Secondary: what a run removes, keeps and reports of the recorded copies of files gone from the
# primary, and the shares the share loop lists for it.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/record_lib.sh"

# a stand-in stat that cannot read eio.txt's copy, or moved.txt on pool other2, as on a failing disk, and finds back.txt's,
# as one put back since the scan
mkdir -p "$T/eiostat"
cat >"$T/eiostat/stat" <<EOF
#!/bin/bash
case "\$*" in
*"%.9Y -- /mnt/user0/sh/eio.txt" | *"%F -- /mnt/other2/sh/moved.txt") echo "stat: cannot stat '\${*: -1}': Input/output error" >&2; exit 1 ;;
*"%F -- /mnt/user0/sh/back.txt") echo regular file; exit ;;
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

# kept <share/path>...: a file on the primary and its recorded copy; stale <share/path>...: a recorded copy alone; both still in
# the share, as a version before .mover_tuning_copies left them
kept() { local p; mkdir -p "$T/record"; for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD"; done; }
stale() { local p; mkdir -p "$T/record"; for p; do mk user0 "$p" && line_of "$p" >>"$SYNC_RECORD"; done; }
# out <share/path>...: a recorded copy alone, out of the share; noted: the record line of one there; copies_are: exactly these
C=/mnt/disk1/$COPIES_DIR
out() { mk "disk1/$COPIES_DIR" "$@" && noted "$@"; }
noted() {
    local p
    for p; do mkdir -p "$T/record" "/mnt/user0/${p%%/*}" && printf '%s|user0/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "$C/$p")" "$p" >>"$SYNC_RECORD"; done
}
copies_are() { holds "disk1/$COPIES_DIR" "$@"; }
# settled: the record's own line of share sh, as a run before this one wrote it
settled() { printf 'cache|%s|%s|user0/sh\n' "$(stat -c %.9W /mnt/cache/sh)" "$(stat -c %.9W /mnt/cache)" >>"$SYNC_RECORD"; }
# prune [share]...: a run of the listed rows, with these shares (sh by default) listed as the share loop lists them; each
# recorded share's own line is as a run before this one wrote it, unless ORIGIN=none or the record has one
prune() {
    local s
    for s in "${@:-sh}"; do
        [ "${ORIGIN:-}" = none ] || [ ! -s "$SYNC_RECORD" ] || [ ! -d "/mnt/cache/$s" ] || grep -q "[|]user0/$s\$" "$SYNC_RECORD" ||
            printf 'cache|%s|%s|user0/%s\n' "$(stat -c %.9W "/mnt/cache/$s")" "$(stat -c %.9W /mnt/cache)" "$s" >>"$SYNC_RECORD"
    done
    PRUNE_SHARES=$(printf 'cache|user0|%s\n' "${@:-sh}")
    SYNC_RECORD_OK=yes
    run_moves
}

for mode in no yes; do
    begin "a run that moves the last recorded file left on the primary names the copy the share shows of one gone from it, as Test Mode says: Test Mode $mode" \
        synchronizeCache yes testmode $mode
    kept sh/keep.txt
    stale sh/a.txt
    row 'move from primary' f sh/keep.txt | list
    prune
    array_is sh sh/a.txt sh/keep.txt
    counter STALESHOWN 1
    counter STALENOTREMOVED 0
    log_has "/mnt/user0/sh/a.txt\" in the share as its file from now on"
done

for mode in no yes; do
    begin "a run that synchronizes a file before the stale-copy check counts it as left on the primary, as Test Mode says: Test Mode $mode" \
        synchronizeCache yes testmode $mode
    out sh/a.txt
    mk cache sh/new.txt
    row 'sync unrecorded from primary' f sh/new.txt | list
    prune
    counter STALEREMOVED 1
    log_lacks "none of the files recorded as synchronized is left in"
    if [ "$mode" = yes ]; then log_has 'TEST MODE: Would remove "'"$C/sh/a.txt\""; else array_is sh sh/new.txt && copies_are; fi
done

begin "a recorded file gone from the primary has its copy removed and its key dropped, with the folders this empties" synchronizeCache yes
kept sh/keep.txt sh/nocopy.txt
rm /mnt/user0/sh/nocopy.txt
out sh/a/b/gone.txt sh/p/gone.txt sh/linked.txt
mkdir /mnt/user0/sh/p
: >/mnt/user0/sh/p/.placeholder
ln -s nowhere /mnt/cache/sh/linked.txt
# a link on the primary whose copy is gone: the link is the file, so its key stays
ln -s nowhere /mnt/cache/sh/linkonly.txt
printf '%s\n' '1|1.0|1.0|user0/sh/linkonly.txt' >>"$SYNC_RECORD"
mk cache sh/new.txt
row 'sync from primary' f sh/new.txt | list
prune
array_is sh sh/keep.txt sh/new.txt sh/p sh/p/.placeholder
copies_are sh sh/linked.txt
recorded user0/sh/keep.txt user0/sh/linked.txt user0/sh/linkonly.txt user0/sh/new.txt user0/sh/nocopy.txt
origin "cache|$(stat -c %.9W /mnt/cache/sh)"
counter STALEREMOVED 2
log_has "Removed \"$C/sh/a/b/gone.txt\", the copy of a file gone from \"/mnt/cache/sh\""
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text normal '1 files and 0 folders (2B) moved or synchronized in 1 sec.' \
    '• 2 copies of files gone from Primary removed')"
log_has '2 copies on the secondary storage of files gone from the primary storage were removed.'

begin "a copy still in the share whose file is gone from the primary stays as the share's file and leaves the record, in a notice" synchronizeCache yes
kept sh/keep.txt
stale sh/a.txt sh/d/b.txt
: | list
prune
array_is sh sh/a.txt sh/d sh/d/b.txt sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 0
counter STALENOTREMOVED 0
log_has 'Left "/mnt/user0/sh/d/b.txt" in the share as its file from now on: the share shows this copy since the file is gone from "/mnt/cache/sh". If you deleted or renamed that file, delete this one too'
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 problem: 2 copies of files gone from Primary still show in their shares.' \
    '• 2 copies of files gone from Primary still show in their shares' \
    '' "$DETAILS")"
log_has '2 copies on the secondary storage of files gone from the primary storage still show in their shares, and no run removes them.'
: | list
prune
array_is sh sh/a.txt sh/d sh/d/b.txt sh/keep.txt
log_lacks 'in the share as its file from now on'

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
array_is sh sh/back.txt sh/keep.txt sh/odd.txt
recorded user0/sh/keep.txt
counter STALESHOWN 1
log_count 1 'in the share as its file from now on'
log_has 'Kept "/mnt/user0/sh/back.txt", though its file is gone from "/mnt/cache/sh": it changed since its sync or was put there after it, or a link leads to it'
check "the odd ctime ran nothing" no "$([ -e "$T/ran" ] && echo yes || echo no)"

begin "/mnt/user0 tells no birth time, so a copy's is read on the array disks: one made there after its sync is no copy" synchronizeCache yes
kept sh/keep.txt
mk disk1 sh/old.txt
stale sh/old.txt sh/back.txt
sleep 0.05
mk disk2 sh/back.txt
# not an array disk, though its name starts as one's
mkdir -p /mnt/disk1-old/sh && printf 'x\n' >/mnt/disk1-old/sh/old.txt
: | list
PATH=$T/fusestat:$PATH prune
array_is sh sh/back.txt sh/keep.txt sh/old.txt
recorded user0/sh/keep.txt
counter STALESHOWN 1
log_count 1 'in the share as its file from now on'
log_has 'Kept "/mnt/user0/sh/back.txt", though its file is gone from "/mnt/cache/sh"'
rm -rf /mnt/disk1-old

begin "a copy whose ctime alone changed since its sync still counts as its sync's, as do both names of a hardlinked copy" synchronizeCache yes
kept sh/keep.txt
stale sh/perm.txt
mk user0 sh/l1.txt
ln /mnt/user0/sh/l1.txt /mnt/user0/sh/l2.txt
line_of sh/l1.txt >>"$SYNC_RECORD"
line_of sh/l2.txt >>"$SYNC_RECORD"
chmod 600 /mnt/user0/sh/perm.txt
: | list
prune
array_is sh sh/keep.txt sh/l1.txt sh/l2.txt sh/perm.txt
recorded user0/sh/keep.txt
counter STALESHOWN 3

begin "a copy stays while stat cannot check it, or its file on the primary or another pool, and goes when a folder there became a file" synchronizeCache yes
kept sh/keep.txt
stale sh/oloop/f.txt sh/eio.txt sh/gl/f.txt
out sh/loop/f.txt sh/nd/f.txt sh/moved.txt
ln -s loop /mnt/cache/sh/loop
# a copy [ -e ] cannot see, read as gone by the scan
rm -r /mnt/user0/sh/gl && ln -s gl /mnt/user0/sh/gl
mkdir -p /mnt/other/sh
ln -s oloop /mnt/other/sh/oloop
: >/mnt/cache/sh/nd
: | list
PATH=$T/eiostat:$PATH prune
array_is sh sh/eio.txt sh/gl sh/keep.txt sh/oloop sh/oloop/f.txt
copies_are sh sh/loop sh/loop/f.txt sh/moved.txt
recorded user0/sh/eio.txt user0/sh/gl/f.txt user0/sh/keep.txt user0/sh/loop/f.txt user0/sh/moved.txt user0/sh/oloop/f.txt
counter STALEREMOVED 1
counter STALENOTREMOVED 5
# coreutils 9 says "cannot statx"
log_has "Warning: kept \"$C/sh/loop/f.txt\", as its file cannot be checked: stat: cannot stat"
log_has "'/mnt/cache/sh/loop/f.txt': Too many levels of symbolic links"
log_has 'Warning: kept "/mnt/user0/sh/oloop/f.txt", as its file cannot be checked: stat: cannot stat'
log_has "'/mnt/other/sh/oloop/f.txt': Too many levels of symbolic links"
log_has "Warning: kept \"/mnt/user0/sh/eio.txt\", as it cannot be checked: stat: cannot stat '/mnt/user0/sh/eio.txt': Input/output error"
log_has "Warning: kept \"/mnt/user0/sh/gl/f.txt\", as it cannot be checked: stat: cannot stat"
log_has "'/mnt/user0/sh/gl/f.txt': Too many levels of symbolic links"
# other2's folder, which [ -d ] cannot see either, is checked
log_has "Warning: kept \"$C/sh/moved.txt\", as its file cannot be checked: stat: cannot stat '/mnt/other2/sh/moved.txt': Input/output error"

begin "a folder that took a recorded file's name is not that file: on the primary or another pool, the copy goes; at the copy's place, the record line does" synchronizeCache yes
kept sh/keep.txt
stale sh/c
out sh/f sh/o
ln -s nowhere "$C/sh/l" && noted sh/l
mk cache sh/f/in.txt sh/l/in.txt
mk other sh/o/in.txt
rm /mnt/user0/sh/c && mk user0 sh/c/in.txt
: | list
prune
array_is sh sh/c sh/c/in.txt sh/keep.txt
copies_are
recorded user0/sh/keep.txt
counter STALEREMOVED 3
counter STALENOTREMOVED 0
log_lacks 'Kept "/mnt/user0/sh/c"'

begin "a folder that took the name of a share's only recorded file shows that the pool is there: the copy goes" synchronizeCache yes
out sh/f
mk cache sh/f/in.txt
: | list
prune
copies_are
recorded
counter STALEREMOVED 1
counter STALENOTREMOVED 0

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
mkdir -p "$C/sh" && ln -s /mnt/cache/sh/dl.txt "$C/sh/dl.txt" && noted sh/dl.txt
: | list
prune
copies_are
recorded user0/sh/keep.txt
counter STALEREMOVED 1

begin "a recorded name that starts with a tab is checked and removed as itself" synchronizeCache yes
kept sh/gone.txt
out "sh/$(printf '\t')gone.txt"
: | list
prune
copies_are
recorded user0/sh/gone.txt

begin "test mode names the copies it would remove, and those the share would keep, and removes none, nor any key" synchronizeCache yes testmode yes
kept sh/keep.txt
stale sh/shown.txt sh/changed.txt sh/both.txt
out sh/gone.txt
printf 'y\n' >>/mnt/user0/sh/changed.txt
rm /mnt/user0/sh/both.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
prune
check "the copy on the flash drive stays" yes "$([ -f "$SYNC_RECORD_FLASH" ] && echo yes || echo no)"
array_is sh sh/changed.txt sh/keep.txt sh/shown.txt
copies_are sh sh/gone.txt
recorded user0/sh/both.txt user0/sh/changed.txt user0/sh/gone.txt user0/sh/keep.txt user0/sh/shown.txt
log_has "TEST MODE: Would remove \"$C/sh/gone.txt\", the copy of a file gone from \"/mnt/cache/sh\""
log_has 'TEST MODE: Would leave "/mnt/user0/sh/shown.txt" in the share as its file from now on'
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'TEST MODE: no files would be moved or synchronized in 1 sec.' \
    '• TEST MODE: 1 copies of files gone from Primary would be removed')"
log_has 'TEST MODE: 1 copies on the secondary storage of files gone from the primary storage would be removed.'
# a share with no line of its own gets none in Test Mode
sed -i '/[|]user0[/]sh$/d' "$SYNC_RECORD"
ORIGIN=none prune
origin

begin "a share whose pool is no longer mounted once its moves are done keeps its copies, in a failure notice" synchronizeCache yes notify errorsOnly
mkdir -p /mnt/cache/sh
stale sh/a.txt sh/b.txt
settled
: | list
rm -r /mnt/cache/sh
unmounted /mnt/cache
prune
array_is sh sh/a.txt sh/b.txt
recorded user0/sh/a.txt user0/sh/b.txt
counter STALENOTREMOVED 2
log_has 'Warning: [sh] none of the files recorded as synchronized is left in "/mnt/cache/sh", as on a pool not mounted or replaced: the 2 copies on user0 of its files are kept. If the files were deleted, delete them from the share too.'
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 problem: 2 copies of files gone from Primary not removed.' \
    '• 2 copies of files gone from Primary not removed' \
    '' "$DETAILS")"
log_has '2 copies on the secondary storage of files gone from the primary storage were not removed. If Mover Tuning logs its actions, its log says why.'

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
# a new pool of the same name: its root and the share's folder there are made after the first folder, past the coarse clock's tick
rm -r /mnt/cache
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

begin "a share whose copies were synchronized from another pool keeps the record line of a link to nowhere that is the same in its place" synchronizeCache yes
kept sh/keep.txt
ln -s nowhere /mnt/cache/sh/dl.txt && copy_of sh/dl.txt && line_of sh/dl.txt >>"$SYNC_RECORD"
printf 'other|1.000000000||user0/sh\n' >>"$SYNC_RECORD"
: | list
prune
recorded user0/sh/dl.txt user0/sh/keep.txt
log_lacks "copies on user0 as the share's files"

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

begin "a share first synchronized in a run that a soft stop ends before its line keeps the copies of files not in its folder made anew, as its files" synchronizeCache yes
kept sh/keep.txt
out sh/a.txt sh/b.txt
settled
mk cache sh2/x.txt
row 'sync from primary' f sh2/x.txt | list
mkdir -p "$T/prunerm"
printf '#!/bin/sh\n%q "$@" || exit\ncase "$*" in */sh/a.txt) : >%q ;; esac\n' "$(command -v rm)" "$SOFTSTOPFILE" >"$T/prunerm/rm"
chmod 755 "$T/prunerm/rm"
PATH=$T/prunerm:$PATH ORIGIN=none prune sh sh2
log_has 'Soft Stopping requested'
recorded user0/sh/b.txt user0/sh/keep.txt user0/sh2/x.txt
check "sh2's lines after the soft stop" 0 "$(grep -c '[|]user0/sh2$' "$SYNC_RECORD")"
rm -f -- "$SOFTSTOPFILE"
rm -r /mnt/cache/sh2
sleep 0.1
mk cache sh2/y.txt
row 'sync from primary' f sh2/y.txt | list
ORIGIN=none prune sh2
array_is sh sh/keep.txt sh2 sh2/x.txt sh2/y.txt
# sh, which has a line and no settings, reads as a deleted share: its pool is the same, so the copy the soft stop left goes
copies_are
recorded user0/sh/keep.txt user0/sh2/y.txt
check "sh2's line" "cache|$(stat -c %.9W /mnt/cache/sh2)" "$(sed -nE 's#^([^|]*[|][^|]*)[|][^|]*[|]user0/sh2$#\1#p' "$SYNC_RECORD")"
log_has "[sh2] kept 1 copies on user0 as the share's files: they were synchronized from another folder, on another pool or made anew, or the record does not say from which, and \"/mnt/cache/sh2\" holds no file of their size and date in their place"

begin "the files of a ZFS dataset not mounted, canmount=off too, keep their copies and keys; one deleted on a mounted dataset, inside one not mounted too, loses it" synchronizeCache yes
kept sh/keep.txt sh/child/a.txt sh/up/u.txt
out sh/gone.txt sh/up/c.txt sh/box/b.txt sh/box/in/i.txt
printf '%s\n' /mnt/cache /mnt/cache/sh/child /mnt/cache/sh/up /mnt/cache/sh/box/in >"$T/zfs"
echo /mnt/cache/sh/box >"$T/zfs.container"
zfs unmount cache/sh/child
: | list
prune
array_is sh sh/child sh/child/a.txt sh/keep.txt sh/up sh/up/u.txt
copies_are sh sh/box sh/box/b.txt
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
out sh/gone.txt
printf '%s\n' /mnt/cache /mnt/cache/sh/child/sub /mnt/other /mnt/other/sh/child >"$T/zfs"
mkdir -p /mnt/other/sh/child/sub && mv /mnt/cache/sh/child/a.txt /mnt/other/sh/child/a.txt &&
    mv /mnt/cache/sh/child/sub/b.txt /mnt/other/sh/child/sub/b.txt
zfs unmount other/sh/child
: | list
prune
array_is sh sh/child sh/child/a.txt sh/child/sub sh/child/sub/b.txt sh/keep.txt
copies_are
recorded user0/sh/child/a.txt user0/sh/child/sub/b.txt user0/sh/keep.txt
counter STALEREMOVED 1

begin "a file moved into a plain folder of another pool whose root ZFS dataset is not mounted keeps its copy and key; one deleted in a deeper dataset mounted there loses it" synchronizeCache yes
kept sh/keep.txt sh/a.txt
out sh/deep/d.txt
printf '%s\n' /mnt/cache /mnt/other /mnt/other/sh/deep >"$T/zfs"
mkdir -p /mnt/other/sh && mv /mnt/cache/sh/a.txt /mnt/other/sh/a.txt
zfs unmount other
# other/sh/deep stays mounted: its folder, which the stand-in's unmount took with the root's files
mkdir -p /mnt/other/sh/deep
: | list
prune
array_is sh sh/a.txt sh/keep.txt
copies_are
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
mk other sh/keep.txt sh/child/a.txt
mk "other/$COPIES_DIR" sh/gone.txt
for p in sh/keep.txt sh/child/a.txt; do printf '%s|other/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/other/$p")" "$p" >>"$SYNC_RECORD"; done
printf '1|1.0|1.0|other/sh/gone.txt\n' >>"$SYNC_RECORD"
printf 'cache|%s||other/sh\n' "$(stat -c %.9W /mnt/cache/sh)" >>"$SYNC_RECORD"
printf '%s\n' /mnt/disk1 /mnt/disk1/sh/child >"$T/zfs"
mkdir -p /mnt/disk1/sh/child && cp -a /mnt/other/sh/child/a.txt /mnt/disk1/sh/child/a.txt
zfs unmount disk1/sh/child
: | list
PRUNE_SHARES='cache|other|sh'
SYNC_RECORD_OK=yes
run_moves
holds other "$COPIES_DIR" "$COPIES_DIR/sh" "$COPIES_DIR/sh/keep.txt" sh sh/child sh/child/a.txt
recorded other/sh/child/a.txt other/sh/keep.txt
log_has "Removed \"/mnt/other/$COPIES_DIR/sh/gone.txt\", the copy of a file gone from \"/mnt/cache/sh\""

begin "with a pool as the secondary, a file gone from the primary but on the array keeps its copy, and one gone from both loses it" synchronizeCache yes
mkdir -p "$T/record" /mnt/user0/sh
mk cache sh/keep.txt
mk other sh/keep.txt sh/arr.txt
mk "other/$COPIES_DIR" sh/gone.txt
cp -a /mnt/other/sh/arr.txt /mnt/user0/sh/arr.txt
for p in sh/keep.txt sh/arr.txt; do printf '%s|other/%s\n' "$(stat -c '%s|%.9Y|%.9Z' "/mnt/other/$p")" "$p" >>"$SYNC_RECORD"; done
printf '1|1.0|1.0|other/sh/gone.txt\n' >>"$SYNC_RECORD"
printf 'cache|%s||other/sh\n' "$(stat -c %.9W /mnt/cache/sh)" >>"$SYNC_RECORD"
: | list
PRUNE_SHARES='cache|other|sh'
# shellcheck disable=SC2034 # read by processTheMoves
SYNC_RECORD_OK=yes
run_moves
holds other "$COPIES_DIR" "$COPIES_DIR/sh" "$COPIES_DIR/sh/keep.txt" sh sh/arr.txt
recorded other/sh/arr.txt other/sh/keep.txt
log_has "Removed \"/mnt/other/$COPIES_DIR/sh/gone.txt\", the copy of a file gone from \"/mnt/cache/sh\""

begin "a share whose folder on the secondary is missing, as on a pool not mounted, keeps the keys of its files gone from the primary" synchronizeCache yes
kept sh/keep.txt
out sh/gone.txt
mv /mnt/user0/sh "$T/away"
: | list
prune
recorded user0/sh/gone.txt user0/sh/keep.txt
counter STALENOTREMOVED 0
mv "$T/away" /mnt/user0/sh
prune
array_is sh sh/keep.txt
copies_are
recorded user0/sh/keep.txt

begin "a key the removal drops leaves the flash drive's copy too, so a restart cannot bring it back for a file moved there since" synchronizeCache yes
kept sh/keep.txt
mk cache sh/x.txt && out sh/x.txt
on_flash
: | list
prune
flash_holds user0/sh/keep.txt user0/sh/x.txt
# renamed away, as into a recycle bin: the copy at the old name goes
mkdir -p /mnt/cache/sh/old
mv /mnt/cache/sh/x.txt /mnt/cache/sh/old/x.txt
prune
copies_are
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
stale sh/nocopy.txt sh2/changed.txt
out sh/gone.txt sh2/gone.txt
rm /mnt/user0/sh/nocopy.txt
printf 'y\n' >>/mnt/user0/sh2/changed.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
PATH=$T/keepflash:$PATH prune sh sh2
holds user0 sh sh/keep.txt sh2 sh2/changed.txt sh2/keep.txt
copies_are sh sh/gone.txt sh2 sh2/gone.txt
recorded user0/sh/gone.txt user0/sh/keep.txt user0/sh/nocopy.txt user0/sh2/changed.txt user0/sh2/gone.txt user0/sh2/keep.txt
counter STALENOTREMOVED 2
log_count 1 "Warning: cannot remove the sync record's copy \"$SYNC_RECORD_FLASH\": this run removes no stale copy, as a restart would bring back their records"
ELAPSED_TIME=' 1 sec' reportTotals
notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 problem: 2 copies of files gone from Primary not removed.' \
    '• 2 copies of files gone from Primary not removed' \
    '' "$DETAILS")"

begin "a share removes none when more than 100 of its recorded files, or more than 10 and over a tenth of them, are gone at once with a copy still on Secondary" synchronizeCache yes
mkdir -p "$T/record"
for s in max:101:910 ok:100:900 tenth:11:98 floor:10:1; do
    IFS=: read -r share n k <<<"$s"
    mkdir -p "/mnt/cache/$share/k" "/mnt/user0/$share" "$C/$share/s"
    (cd "/mnt/cache/$share/k" && touch $(seq "$k")) && seq "$k" | awk -v p="user0/$share/k/" '{ print "1|1.0|1.0|" p $0 }' >>"$SYNC_RECORD"
    (cd "$C/$share/s" && touch $(seq "$n") && stat -c "%s|%.9Y|%.9Z|user0/$share/s/%n" $(seq "$n")) >>"$SYNC_RECORD"
done
: | list
prune max ok tenth floor
counter STALEREMOVED 110
counter STALENOTREMOVED 112
# shellcheck disable=SC2012 # the case's own file names, plain ASCII
check "max keeps its 101 copies and tenth its 11; ok and floor keep none" "101 11 max tenth" \
    "$(ls "$C/max/s" | wc -l) $(ls "$C/tenth/s" | wc -l) $(ls "$C" | paste -sd' ')"
log_has 'Warning: [max] 101 of the 1011 files recorded as synchronized are gone from "/mnt/cache/max" with a copy still on user0, more than 100 or a tenth of them at once: those copies are kept. If the files were deleted or renamed, set Remove stale copies on Secondary (Mover Tuning settings) to Run once.'
log_has 'Warning: [tenth] 11 of the 109 files recorded as synchronized are gone'

begin "the limit counts gone files whose copy is still on Secondary, not those whose copy is gone too" synchronizeCache yes
mkdir -p "$T/record" /mnt/cache/sh/k /mnt/user0/sh "$C/sh/s"
touch /mnt/cache/sh/k/1 && echo '1|1.0|1.0|user0/sh/k/1' >>"$SYNC_RECORD"
seq 101 | awk '{ print "1|1.0|1.0|user0/sh/g/" $0 }' >>"$SYNC_RECORD"
(cd "$C/sh/s" && touch $(seq 9) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 9)) >>"$SYNC_RECORD"
: | list
prune
counter STALEREMOVED 9
counter STALENOTREMOVED 0
recorded user0/sh/k/1
log_lacks 'files recorded as synchronized are gone'

begin "the limit does not count the copies still in the share, which no run removes; each run's log names 100, and those not named stay recorded" synchronizeCache yes
kept sh/keep.txt
out sh/u.txt
mkdir -p /mnt/user0/sh/s
(cd /mnt/user0/sh/s && touch $(seq 151 252) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 151 252)) >>"$SYNC_RECORD"
# every other one changed since its sync
for n in $(seq 151 2 252); do echo y >"/mnt/user0/sh/s/$n"; done
: | list
LOGLEVEL=0 prune
counter STALESHOWN 51
check "a run that logs nothing leaves every copy in the share recorded" 102 "$(grep -c '|user0/sh/s/' "$SYNC_RECORD")"
STALESHOWN=0 LOGLEVEL=1
prune
counter STALEREMOVED 1
counter STALENOTREMOVED 0
# not those changed: one may be a new file of the user's at that name
counter STALESHOWN 51
check "every copy in the share stays" 102 "$(find /mnt/user0/sh/s -type f | wc -l)"
copies_are
recorded user0/sh/keep.txt user0/sh/s/251 user0/sh/s/252
log_count 50 'in the share as its file from now on'
log_count 50 'it changed since its sync or was put there after it'
log_has '2 more copies in the shares of files gone from the primary storage are not named: later runs name them'
# Log Mover Tuning plugin actions set to File Only
# shellcheck disable=SC2034 # read by syncRecordPrune
STALESHOWN=0 LOGLEVEL=2
prune
recorded user0/sh/keep.txt
counter STALESHOWN 1
log_lacks 'are not named'
log_has 'Kept "/mnt/user0/sh/s/251", though its file is gone'
log_has 'Left "/mnt/user0/sh/s/252" in the share as its file from now on'

begin "a copy that cannot be removed stays recorded and is counted, one whose file is back stays, and a soft stop leaves the rest" synchronizeCache yes
kept sh/keep.txt
out sh/a.txt sh/b.txt sh/c.txt sh/d.txt sh/e.txt
mkdir -p "$T/prunerm"
# a.txt cannot be removed; removing b.txt brings c.txt back on the primary, and removing d.txt asks for a soft stop
printf '#!/bin/sh\ncase "$*" in */sh/a.txt) exit 1 ;; esac\n%q "$@" || exit\ncase "$*" in */sh/b.txt) : >%q ;; */sh/d.txt) : >%q ;; esac\n' \
    "$(command -v rm)" /mnt/cache/sh/c.txt "$SOFTSTOPFILE" >"$T/prunerm/rm"
chmod 755 "$T/prunerm/rm"
: | list
PATH=$T/prunerm:$PATH prune
array_is sh sh/keep.txt
copies_are sh sh/a.txt sh/c.txt sh/e.txt
recorded user0/sh/a.txt user0/sh/c.txt user0/sh/e.txt user0/sh/keep.txt
counter STALEREMOVED 2
counter STALENOTREMOVED 1
log_has "Warning: cannot remove \"$C/sh/a.txt\", the copy of a file gone from \"/mnt/cache/sh\""
log_has 'Soft Stopping requested'

# a change the removal cannot note, at a key whose copy is gone, at a copy the share keeps and after a removal, ends the removal
for at in gone changed shown removed; do
    begin "a change the removal cannot note ends the removal: $at" synchronizeCache yes
    kept sh/keep.txt
    if [ $at = removed ]; then out sh/a.txt sh/b.txt; else stale sh/a.txt sh/b.txt; fi
    settled
    left="sh sh/a.txt sh/b.txt sh/keep.txt"
    case $at in
    gone) rm /mnt/user0/sh/a.txt && left="sh sh/b.txt sh/keep.txt" ;;
    removed) left="sh sh/keep.txt" ;;
    changed) printf 'y\n' >>/mnt/user0/sh/a.txt ;;
    esac
    # a link into a missing folder: no changes to merge, and no file to write them to
    ln -s "$T/nowhere/changes" "$SYNC_RECORD.changes"
    : | list
    prune
    check "user0 holds exactly $left" "$left" "$(cd /mnt/user0 && find sh | LC_ALL=C sort | paste -sd' ')"
    if [ $at = removed ]; then copies_are sh sh/b.txt; else copies_are; fi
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
begin "No keeps each stale copy and its key, in the log alone; one still in the share, changed or not, leaves the record" synchronizeCache yes removeStaleCopies no
kept sh/keep.txt
stale sh/shown.txt sh/changed.txt sh/gone.txt
out sh/a.txt sh/b/c.txt
printf 'y\n' >>/mnt/user0/sh/changed.txt
rm /mnt/user0/sh/gone.txt
: | list
prune
array_is sh sh/changed.txt sh/keep.txt sh/shown.txt
copies_are sh sh/a.txt sh/b sh/b/c.txt
recorded user0/sh/a.txt user0/sh/b/c.txt user0/sh/keep.txt
counter STALEKEPT 2
counter STALESHOWN 1
log_count 1 'in the share as its file from now on'
counter STALEREMOVED 0
counter STALENOTREMOVED 0
counter RUN_ONCE_READ ""
log_has "Kept \"$C/sh/b/c.txt\", the copy of a file gone from \"/mnt/cache/sh\": Remove stale copies on Secondary is No"
log_lacks 'Also kept'
ELAPSED_TIME=' 1 sec' reportTotals
notices 'normal|No files moved or synchronized in 1 sec.'

begin "No in Test Mode keeps the copies rather than saying it would remove them" synchronizeCache yes removeStaleCopies no testmode yes
kept sh/keep.txt
out sh/a.txt
: | list
prune
copies_are sh sh/a.txt
counter STALEKEPT 1
counter STALEREMOVED 0
log_lacks 'Would remove'

begin "No names the first 100 copies it keeps and counts the rest, with no warning of the limit" synchronizeCache yes removeStaleCopies no
mkdir -p "$T/record" /mnt/cache/sh/k /mnt/user0/sh "$C/sh/s"
touch /mnt/cache/sh/k/1 && echo '1|1.0|1.0|user0/sh/k/1' >>"$SYNC_RECORD"
(cd "$C/sh/s" && touch $(seq 102) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 102)) >>"$SYNC_RECORD"
: | list
prune
counter STALEKEPT 102
counter STALENOTREMOVED 0
check "every copy stays" 102 "$(find "$C/sh/s" -type f | wc -l)"
check "every key stays" 103 "$(grep -c '/.*/' "$SYNC_RECORD")"
log_count 100 'Remove stale copies on Secondary is No'
log_has 'Also kept: 2 more copies of files gone from the primary storage, not listed'
log_lacks 'files recorded as synchronized are gone'

begin "Run once removes the copies past the limit, and the run's end sets it back to Yes" synchronizeCache yes removeStaleCopies run-once
mkdir -p "$T/record" /mnt/cache/sh/k /mnt/user0/sh "$C/sh/s"
touch /mnt/cache/sh/k/1 && echo '1|1.0|1.0|user0/sh/k/1' >>"$SYNC_RECORD"
(cd "$C/sh/s" && touch $(seq 101) && stat -c "%s|%.9Y|%.9Z|user0/sh/s/%n" $(seq 101)) >>"$SYNC_RECORD"
: | list
prune
counter STALEREMOVED 101
counter STALENOTREMOVED 0
copies_are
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
out sh/gone.txt
on_flash
gzip -c "$SYNC_RECORD" >"$SYNC_RECORD_FLASH"
: | list
PATH=$T/keepflash:$PATH prune
copies_are sh sh/gone.txt
counter RUN_ONCE_READ ""

begin "Run once stays set after a soft stop during the removal" synchronizeCache yes removeStaleCopies run-once
kept sh/keep.txt
out sh/a.txt sh/b.txt
mkdir -p "$T/prunerm"
printf '#!/bin/sh\n%q "$@" || exit\ncase "$*" in */sh/a.txt) : >%q ;; esac\n' "$(command -v rm)" "$SOFTSTOPFILE" >"$T/prunerm/rm"
chmod 755 "$T/prunerm/rm"
: | list
PATH=$T/prunerm:$PATH prune
copies_are sh sh/b.txt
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

begin "a run removes the stale copy of a share the share loop lists as synchronizing" synchronizeCache yes \
    movingThreshold 0 freeingThreshold 0 age yes daysold 5
mk cache sh/keep.txt
out sh/gone.txt
settled
planned 'shareUseCache="yes"\nshareCachePool="cache"' "sync from primary|/mnt/cache|/mnt/user0|sh/keep.txt"
array_is sh sh/keep.txt
copies_are
recorded user0/sh/keep.txt
counter STALEREMOVED 1

# keep.txt's copy is recorded: a share with none of its recorded files left would keep the stale copy even if listed
begin "a run keeps the stale copy of a share with Synchronize off" synchronizeCache no \
    movingThreshold 0 freeingThreshold 0 age yes daysold 5
kept sh/keep.txt
stale sh/gone.txt
settled
planned 'shareUseCache="yes"\nshareCachePool="cache"' "keep on primary|/mnt/cache|none|sh/keep.txt"
array_is sh sh/gone.txt sh/keep.txt
recorded user0/sh/gone.txt user0/sh/keep.txt
counter STALEREMOVED 0
counter STALENOTREMOVED 0
log_lacks 'none of the files recorded'

finish
