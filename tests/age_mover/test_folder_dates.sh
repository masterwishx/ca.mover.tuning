#!/bin/bash
# The dates of the folders a run moves or syncs files into: each takes its source folder's date once the moves are done;
# a folder it only moves names out of keeps its own.
. "$(dirname "$0")/lib.sh"
# getMoverSettings reads Unraid's /boot/config/ident.cfg: a mount at /boot (Unraid's flash drive) refuses
if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
    echo "test_folder_dates.sh writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
    exit 2
fi
mkdir -p /boot/config
printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg

D19=1546300800.000000000 D20=1577836800.250000000 D21=1609459200.000000000 D25=1735689600.000000000
# dated <path> <date>: its modification time, to the nanosecond
dated() { check "$1 is dated $2" "$2" "$(stat -c %.9Y -- "$1" 2>&1)"; }
# date_to <date> <path>...: sets each path's modification time
date_to() {
    local d=$1
    shift
    touch -m -d "@$d" -- "$@"
}

for tool in rsync move; do
    begin "the folders a moved file or folder lands in take their source folders' dates ($tool)" movefilesTool "$tool"
    mk cache sh/d/a.txt sh/d/b.txt sh/x/y/z/f.txt
    mkdir -p /mnt/cache/sh/e
    date_to $D19 /mnt/cache/sh
    date_to $D20 /mnt/cache/sh/d
    date_to $D21 /mnt/cache/sh/x /mnt/cache/sh/x/y/z /mnt/cache/sh/e
    date_to $D25 /mnt/cache/sh/x/y
    { for n in d/a.txt d/b.txt x/y/z/f.txt; do row 'move from primary' f "sh/$n"; done; row 'move from primary' d sh/e; } | list
    run_moves
    array_is sh sh/d sh/d/a.txt sh/d/b.txt sh/e sh/x sh/x/y sh/x/y/z sh/x/y/z/f.txt
    counter MOVEDFILES 3
    dated /mnt/user0/sh $D19
    dated /mnt/user0/sh/d $D20
    dated /mnt/user0/sh/e $D21
    dated /mnt/user0/sh/x $D21
    dated /mnt/user0/sh/x/y $D25
    dated /mnt/user0/sh/x/y/z $D21

    begin "a folder already on the array takes its source folder's date ($tool)" movefilesTool "$tool"
    mk cache sh/d/a.txt
    mk user0 sh/d/old.txt
    date_to $D25 /mnt/user0/sh/d /mnt/user0/sh
    date_to $D20 /mnt/cache/sh/d
    date_to $D19 /mnt/cache/sh
    { row 'move from primary' f sh/d/a.txt; ROW_FROM=/mnt/user0 ROW_TO=none row 'keep on secondary' f sh/d/old.txt; } | list
    run_moves
    array_is sh sh/d sh/d/a.txt sh/d/old.txt
    dated /mnt/user0/sh/d $D20
    dated /mnt/user0/sh $D19

    # read before each disk's first move, which re-dates its folders: the first row's disk has the newer sh/d, the
    # second row's the newer sh/e and sh
    begin "a folder moved from two disks takes the newer of their dates ($tool)" movefilesTool "$tool"
    mk disk1 sh/d/a.txt sh/e/c.txt
    mk disk2 sh/d/b.txt sh/e/g.txt
    date_to $D21 /mnt/disk1/sh/d /mnt/disk2/sh/e
    date_to $D20 /mnt/disk2/sh/d /mnt/disk1/sh/e
    date_to $D19 /mnt/disk1/sh
    date_to $D25 /mnt/disk2/sh
    for n in d/a.txt d/b.txt e/c.txt e/g.txt; do row 'move from secondary' f "sh/$n"; done | list
    run_moves
    cache_is sh sh/d sh/d/a.txt sh/d/b.txt sh/e sh/e/c.txt sh/e/g.txt
    dated /mnt/cache/sh/d $D21
    dated /mnt/cache/sh/e $D21
    dated /mnt/cache/sh $D25
    dated /mnt/disk1/sh/d $D21
    dated /mnt/disk2/sh/e $D21

    begin "a folder only some of whose files move keeps its date, which a later run's move of the rest takes ($tool)" movefilesTool "$tool"
    mk cache sh/d/a.txt sh/d/b.txt
    date_to $D20 /mnt/cache/sh/d
    date_to $D19 /mnt/cache/sh
    row 'move from primary' f sh/d/a.txt | list
    run_moves
    cache_is sh sh/d sh/d/b.txt
    dated /mnt/cache/sh/d $D20
    dated /mnt/user0/sh/d $D20
    row 'move from primary' f sh/d/b.txt | list
    run_moves
    array_is sh sh/d sh/d/a.txt sh/d/b.txt
    dated /mnt/user0/sh/d $D20
    dated /mnt/cache/sh/d $D20

    # rsync leaves a folder row's source for the walk to remove; Unraid's move removes it itself
    begin "the folders a moved empty folder leaves keep their dates ($tool)" movefilesTool "$tool"
    mk cache sh/e/keep.txt
    mkdir -p /mnt/cache/sh/e/f /mnt/cache/sh/g/h
    date_to $D21 /mnt/cache/sh/e/f /mnt/cache/sh/g/h
    date_to $D20 /mnt/cache/sh/e /mnt/cache/sh/g
    date_to $D19 /mnt/cache/sh
    { row 'move from primary' d sh/e/f; row 'move from primary' d sh/g/h; } | list
    run_moves
    cache_is sh sh/e sh/e/keep.txt
    array_is sh sh/e sh/e/f sh/g sh/g/h
    dated /mnt/cache/sh/e $D20
    dated /mnt/cache/sh $D19
done

begin "a folder moved empty from one disk and with a file from another takes the newer of their dates"
mk disk1 sh/x.txt
mkdir -p /mnt/disk1/sh/e
mk disk2 sh/e/f.txt
date_to $D25 /mnt/disk1/sh/e
date_to $D20 /mnt/disk2/sh/e
date_to $D19 /mnt/disk1/sh /mnt/disk2/sh
{
    row 'move from secondary' f sh/x.txt
    ROW_FROM=/mnt/disk1 row 'move from secondary' d sh/e
    row 'move from secondary' f sh/e/f.txt
} | list
run_moves
cache_is sh sh/e sh/e/f.txt sh/x.txt
dated /mnt/cache/sh/e $D25
dated /mnt/cache/sh $D19

begin "a synchronized file's folders on the array take the pool folders' dates, which stay" synchronizeCache yes
mk cache sh/s/a.txt
date_to $D20 /mnt/cache/sh/s
date_to $D19 /mnt/cache/sh
row 'sync from primary' f sh/s/a.txt | list
run_moves
array_is sh sh/s sh/s/a.txt
cache_is sh sh/s sh/s/a.txt
dated /mnt/user0/sh/s $D20
dated /mnt/user0/sh $D19
dated /mnt/cache/sh/s $D20
dated /mnt/cache/sh $D19

# m1.txt's move re-dates other's sh/d, and m2.txt's copy gives that date to other2's sh/d before s.txt leaves it
begin "the primary's folders take a Secondary pool's dates from before an earlier pass landed files there"
mk other sh/d/m1.txt sh/d/m2.txt
mk other2 sh/d/s.txt
date_to $D19 /mnt/other/sh/d /mnt/other/sh
date_to $D21 /mnt/other2/sh
date_to $D25 /mnt/other2/sh/d
{
    for n in m1 m2; do ROW_FROM=/mnt/other ROW_TO=/mnt/other2 row 'move unattended to secondary' f "sh/d/$n.txt"; done
    ROW_FROM=/mnt/other2 ROW_TO=/mnt/cache row 'move from secondary' f sh/d/s.txt
} | list
run_moves
holds other2 sh sh/d sh/d/m1.txt sh/d/m2.txt
cache_is sh sh/d sh/d/s.txt
dated /mnt/cache/sh/d $D25
dated /mnt/cache/sh $D21
dated /mnt/other2/sh/d $D25
dated /mnt/other/sh/d $D19

# m1.txt arrived in other2's sh/d; before s.txt leaves it, a writer adds a file there
begin "a folder files arrived in that something else changed before the run moved names out of it keeps that change's date"
mk other sh/d/m1.txt
mk other2 sh/d/s.txt
date_to $D19 /mnt/other/sh/d /mnt/other/sh
date_to $D21 /mnt/other2/sh
date_to $D25 /mnt/other2/sh/d
{
    ROW_FROM=/mnt/other ROW_TO=/mnt/other2 row 'move unattended to secondary' f sh/d/m1.txt
    ROW_FROM=/mnt/other2 ROW_TO=/mnt/cache row 'move from secondary' f sh/d/s.txt
} | list
standin rsync 'case "$*" in *sh/d/s.txt*) [ -e /mnt/other2/sh/d/new.txt ] || { sleep 0.05; : >/mnt/other2/sh/d/new.txt; stat -c %.9Y /mnt/other2/sh/d >'"$T"'/wrote; } ;; esac'
run_moves
holds other2 sh sh/d sh/d/m1.txt sh/d/new.txt
cache_is sh sh/d sh/d/s.txt
dated /mnt/other2/sh/d "$(cat "$T/wrote")"

# g.txt is in use; h.txt's copy fails
begin "a folder no file arrived in keeps its date"
mk cache sh/a/f.txt sh/u/g.txt sh/v/h.txt
mkdir -p /mnt/user0/sh/u /mnt/user0/sh/v
date_to $D25 /mnt/user0/sh/u /mnt/user0/sh/v
date_to $D20 /mnt/cache/sh/a /mnt/cache/sh/u /mnt/cache/sh/v
date_to $D19 /mnt/cache/sh
for n in a/f.txt u/g.txt v/h.txt; do row 'move from primary' f "sh/$n"; done | list
standin rsync 'case "$*" in *sh/v/h.txt*) exit 11 ;; esac'
sleep 60 9</mnt/cache/sh/u/g.txt &
holder=$!
for _ in {1..100}; do [ "$(readlink "/proc/$holder/fd/9" 2>/dev/null)" = /mnt/cache/sh/u/g.txt ] && break; sleep 0.05; done
check "the holder has g.txt open" /mnt/cache/sh/u/g.txt "$(readlink "/proc/$holder/fd/9" 2>/dev/null)"
run_moves
kill "$holder"
wait "$holder" 2>/dev/null
counter INUSEFILES 1
counter NOTMOVEDFILES 1
array_is sh sh/a sh/a/f.txt sh/u sh/v
dated /mnt/user0/sh/u $D25
dated /mnt/user0/sh/v $D25
dated /mnt/user0/sh/a $D20
dated /mnt/user0/sh $D19

# Clean folders removes the emptied sh/a after a/2.txt, which re-dates the source sh; rsync gives that date to the array's sh
# with b/2.txt, and the run must count that as its own change
begin "the share's folder takes its source date after Clean folders re-dated the source between rows" cleanFolders yes
mk cache sh/a/1.txt sh/a/2.txt sh/b/1.txt sh/b/2.txt
date_to $D20 /mnt/cache/sh/a
date_to $D21 /mnt/cache/sh/b
date_to $D19 /mnt/cache/sh
for n in a/1.txt b/1.txt a/2.txt b/2.txt; do row 'move from primary' f "sh/$n"; done | list
run_moves
array_is sh sh/a sh/a/1.txt sh/a/2.txt sh/b sh/b/1.txt sh/b/2.txt
log_has 'Deleted empty folder: /mnt/cache/sh/a'
dated /mnt/user0/sh $D19
dated /mnt/user0/sh/a $D20
dated /mnt/user0/sh/b $D21
dated /mnt/cache/sh $D19

# before b.txt's copy, after a.txt arrived: a writer adds a file to sh/d
begin "a folder something else changed after the run's last arrival in it keeps that change's date"
mk cache sh/d/a.txt sh/e/b.txt
date_to $D20 /mnt/cache/sh/d /mnt/cache/sh/e
date_to $D19 /mnt/cache/sh
{ row 'move from primary' f sh/d/a.txt; row 'move from primary' f sh/e/b.txt; } | list
standin rsync 'case "$*" in *sh/e/b.txt*) [ -e /mnt/user0/sh/d/new.txt ] || { sleep 0.05; : >/mnt/user0/sh/d/new.txt; stat -c %.9Y /mnt/user0/sh/d >'"$T"'/wrote; } ;; esac'
run_moves
array_is sh sh/d sh/d/a.txt sh/d/new.txt sh/e sh/e/b.txt
dated /mnt/user0/sh/d "$(cat "$T/wrote")"
dated /mnt/user0/sh/e $D20
dated /mnt/user0/sh $D19

# after a.txt left sh/d, before b.txt leaves it: a writer adds a file to sh/d
begin "a source folder something else changed between two of the run's removals from it keeps that change's date"
mk cache sh/d/a.txt sh/d/b.txt sh/d/c.txt
date_to $D20 /mnt/cache/sh/d
date_to $D19 /mnt/cache/sh
{ row 'move from primary' f sh/d/a.txt; row 'move from primary' f sh/d/b.txt; } | list
standin rsync 'case "$*" in *sh/d/b.txt*) [ -e /mnt/cache/sh/d/new.txt ] || { sleep 0.05; : >/mnt/cache/sh/d/new.txt; stat -c %.9Y /mnt/cache/sh/d >'"$T"'/wrote; } ;; esac'
run_moves
cache_is sh sh/d sh/d/c.txt sh/d/new.txt
dated /mnt/cache/sh/d "$(cat "$T/wrote")"

# after a.txt left sh/d, the run's last removal there: a writer adds a file to sh/d
begin "a source folder something else changed after the run's last removal from it keeps that change's date"
mk cache sh/d/a.txt sh/e/b.txt sh/e/c.txt
date_to $D20 /mnt/cache/sh/d /mnt/cache/sh/e
date_to $D19 /mnt/cache/sh
{ row 'move from primary' f sh/d/a.txt; row 'move from primary' f sh/e/b.txt; } | list
standin rsync 'case "$*" in *sh/e/b.txt*) [ -e /mnt/cache/sh/d/new.txt ] || { sleep 0.05; : >/mnt/cache/sh/d/new.txt; stat -c %.9Y /mnt/cache/sh/d >'"$T"'/wrote; } ;; esac'
run_moves
cache_is sh sh/d sh/d/new.txt sh/e sh/e/c.txt
dated /mnt/cache/sh/d "$(cat "$T/wrote")"
dated /mnt/cache/sh/e $D20

# Unraid's move copies and removes in one call, so the run reads the source folder before the copy: the move stand-in
# copies with cp, and a writer adds or removes a file in that folder while the copy is in hand
for change in "added a file to" "removed a file from"; do
    begin "with Unraid's move, a source folder something else $change during the copy keeps the move's time" movefilesTool move
    mk cache sh/d/a.txt sh/d/b.txt
    date_to $D20 /mnt/cache/sh/d
    row 'move from primary' f sh/d/a.txt | list
    w=': >/mnt/cache/sh/d/new.txt' stays=(sh/d/b.txt sh/d/new.txt)
    [ "$change" = "added a file to" ] || w='rm /mnt/cache/sh/d/b.txt' stays=()
    standin cp "case \"\$*\" in */mnt/cache/sh/d/a.txt*) [ -e $T/changed ] || { : >$T/changed; sleep 0.05; $w; sleep 0.05; } ;; esac"
    t0=$EPOCHSECONDS
    run_moves
    rm -f "$T/bin/cp" "$T/changed"
    hash -r
    cache_is sh sh/d "${stays[@]}"
    array_is sh sh/d sh/d/a.txt
    check "/mnt/cache/sh/d keeps the move's time" yes "$([ "$(stat -c %Y /mnt/cache/sh/d)" -ge "$t0" ] && echo yes || echo no)"
done

# a folder too large to count each row keeps the move's time; a find stand-in notes each count of it
begin "with Unraid's move, a source folder of over 10000 entries keeps the move's time and is counted once a run" movefilesTool move
mk cache sh/d/a.txt sh/d/b.txt
(cd /mnt/cache/sh/d && seq -f 'f%g' 9999 | xargs touch)
date_to $D20 /mnt/cache/sh/d
{ row 'move from primary' f sh/d/a.txt; row 'move from primary' f sh/d/b.txt; } | list
standin find "case \"\$*\" in '/mnt/cache/sh/d -mindepth 1 -maxdepth 1') echo >>$T/counted ;; esac"
t0=$EPOCHSECONDS
run_moves
rm -f "$T/bin/find"
hash -r
array_is sh sh/d sh/d/a.txt sh/d/b.txt
check "sh/d is counted once" 1 "$(wc -l <"$T/counted")"
rm -f "$T/counted"
check "/mnt/cache/sh/d keeps the move's time" yes "$([ "$(stat -c %Y /mnt/cache/sh/d)" -ge "$t0" ] && echo yes || echo no)"

# one row moves both names of a hardlink pair; Unraid's move leaves b.txt, as a different file has its name on the array
begin "with Unraid's move, a source folder a name of the row stays in keeps its date" movefilesTool move
mk cache sh/d/a.txt
ln /mnt/cache/sh/d/a.txt /mnt/cache/sh/d/b.txt
mkdir -p /mnt/user0/sh/d
echo other >/mnt/user0/sh/d/b.txt
date_to $D20 /mnt/cache/sh/d
date_to $D19 /mnt/cache/sh
{ row 'move from primary' f sh/d/a.txt; row 'move from primary' f sh/d/b.txt; } | list
run_moves
cache_is sh sh/d sh/d/b.txt
dated /mnt/cache/sh/d $D20

begin "a soft stop after the first row still dates the folders that row moved into"
mk cache sh/a/f.txt sh/b/g.txt
date_to $D20 /mnt/cache/sh/a /mnt/cache/sh/b
date_to $D19 /mnt/cache/sh
{ row 'move from primary' f sh/a/f.txt; row 'move from primary' f sh/b/g.txt; } | list
after_first_rsync "touch '$SOFTSTOPFILE'"
run_moves
array_is sh sh/a sh/a/f.txt
dated /mnt/user0/sh/a $D20
dated /mnt/user0/sh $D19

begin "test mode dates no folder" testmode yes
mk cache sh/d/a.txt
mk user0 sh/d/old.txt
date_to $D25 /mnt/user0/sh/d /mnt/user0/sh
date_to $D20 /mnt/cache/sh/d
date_to $D19 /mnt/cache/sh
row 'move from primary' f sh/d/a.txt | list
run_moves
array_is sh sh/d sh/d/old.txt
dated /mnt/user0/sh/d $D25
dated /mnt/user0/sh $D25
dated /mnt/cache/sh/d $D20

begin "a folder whose date cannot be set is logged, and Notify errors only hears nothing" notify errorsOnly
mk cache sh/d/a.txt
date_to $D20 /mnt/cache/sh/d
row 'move from primary' f sh/d/a.txt | list
# shellcheck disable=SC2016 # the stand-in expands its own $1 and $*
standin touch '[ "$1" != -m ] || { echo "touch: setting times of '\''${*: -1}'\'': Read-only file system" >&2; exit 1; }'
run_moves
rm -f "$T/bin/touch"
hash -r
array_is sh sh/d sh/d/a.txt
counter MOVEDFILES 1
counter NOTMOVEDFILES 0
log_has "touch: setting times of '/mnt/user0/sh/d': Read-only file system"
log_has "touch: setting times of '/mnt/user0/sh': Read-only file system"
reportTotals
notices ''

finish
