#!/bin/bash
# Symbolic links through the real share loop, holds, planner and moves, with both tools and in both directions: a link moves
# as a link, by the filters of the small file it is, or stays with Ignore symbolic links, and what it leads to stays as it was.
. "$(dirname "$0")/lib.sh"
ident_cfg

yes='shareUseCache="yes"\nshareCachePool="cache"'
prefer='shareUseCache="prefer"\nshareCachePool="cache"'
OUT=$T/outside
# outside: a folder that belongs to no share, for links to lead to, by hop too, a link to its dir; outside_as_was: nothing in it
# changed, and no link that leads to hop was followed, which would set hop's access time
outside() {
    rm -rf "$OUT" && mkdir -p "$OUT/dir" && printf 'x\n' >"$OUT/dir/in.txt" && ln -s dir "$OUT/hop" && touch -h -a -d 2020-01-01 "$OUT/hop" &&
        WAS=$(outside_now)
}
outside_now() { find "$OUT" '(' -type l -printf 'read %A@ ' -o -true ')' -printf '%p %s %T@ %U:%G %m\n' | LC_ALL=C sort; }
outside_as_was() { check "what the links lead to is as it was" "$WAS" "$(outside_now)"; }
# link <date> <target> <path>: a link of that date, of owner 99:100
link() { mkdir -p "${3%/*}" && ln -s "$2" "$3" && chown -h 99:100 "$3" && touch -h -d "$1" "$3"; }
# links_in <root>: each link there, with its target, date, owner and count of names
links_in() { (cd "/mnt/$1" && find . -type l -printf '%P -> %l %TY-%Tm-%Td %U:%G %n\n' | LC_ALL=C sort); }
# rows <action> <from> <to> <share/path>...: the planner's rows; kept <share/path>...: those of what stays on the pool
rows() { local a=$1 f=$2 t=$3; shift 3; printf "$a|/mnt/$f|/mnt/$t|%s\n" "$@"; }
kept() { printf 'keep on primary|/mnt/cache|none|%s\n' "$@"; }
# way <down|up>: from the pool to the array, where the oldest moves first, or back, where the newest does; days: 6 in that order
way() {
    if [ "$1" = down ]; then
        from=cache to=user0 act='move from primary' cfg=$yes days=(2020-01-0{1..6})
    else
        from=disk1 to=cache act='move from secondary' cfg=$prefer days=(2020-01-0{6..1})
    fi
}
MOVES=(movingThreshold 0 freeingThreshold 0 fillupThreshold 100)
# Unraid's move before 6.12 can leave a link behind: this one leaves each
# shellcheck disable=SC2016 # the hook expands its own $p
OLD_MOVE='exec < <(while IFS= read -r p; do if [ ! -L "$p" ]; then printf "%s\n" "$p"; else echo "move: $p No such file or directory" >&2; fi; done)'

begin "a look through a link shows in what outside_as_was compares"
outside
[ -e "$OUT/hop/in.txt" ]
check "what the links lead to is not as it was" yes "$([ "$(outside_now)" = "$WAS" ] || echo yes)"

# a.txt moves first: on the source, rel, h1 and h2 then lead nowhere, as gone always does
NAMES=(sh/d/a.txt sh/d/abs sh/d/dir sh/d/h1 sh/d/h2 sh/d/rel sh/only/gone)
move_hook "$OLD_MOVE"
for dir in down up; do for tool in rsync move; do for mode in no yes; do
    way $dir
    begin "links move $dir as links ($tool, testmode $mode)" movefilesTool $tool testmode $mode cleanFolders topFolder "${MOVES[@]}"
    outside
    mk $from sh/d/a.txt && touch -d "${days[0]}" /mnt/$from/sh/d/a.txt
    link "${days[1]}" "$OUT/hop/in.txt" /mnt/$from/sh/d/abs
    link "${days[2]}" "$OUT/hop" /mnt/$from/sh/d/dir
    link "${days[3]}" a.txt /mnt/$from/sh/d/h1 && ln /mnt/$from/sh/d/h1 /mnt/$from/sh/d/h2
    link "${days[4]}" a.txt /mnt/$from/sh/d/rel
    link "${days[5]}" nowhere.txt /mnt/$from/sh/only/gone
    before=$(links_in $from)
    planned "$cfg" "$(rows "$act" $from $to "${NAMES[@]}")"
    if [ $mode = no ]; then
        holds $to sh sh/d sh/only "${NAMES[@]}"
        holds $from
        check "each link kept its target, date, owner and names" "$before" "$(links_in $to)"
    else
        holds $to
        holds $from sh sh/d sh/only "${NAMES[@]}"
        log_has "TEST MODE: Would delete empty top-level folder: /mnt/$from/sh"
        [ $tool = rsync ] || log_count 5 "TEST MODE: Would move as with the Rsync tool, as Unraid's move before 6.12 can leave a link behind"
    fi
    log_has "Not deleting folder containing 5 files: /mnt/$from/sh/d"
    outside_as_was
    counter MOVEDFILES 7
    counter NOTMOVEDFILES 0
done; done; done
move_unhook

# find lists the folder it starts from too, when that is a link
for dirs in yes no; do for dir in down up; do
    way $dir
    begin "a share's top folder that is a link stays ($dir, Move empty folders $dirs)" moveEmptyFolders $dirs "${MOVES[@]}"
    outside
    link 2020-01-02 "$OUT/dir" /mnt/$from/sh
    planned "$cfg" ""
    check "the top folder's link" "$OUT/dir" "$(readlink /mnt/$from/sh)"
    [ "$dir.${AGE_MOVER_DEBUG:-0}" != up.2 ] || plan_dlog_lacks 'Amount of files on secondary storage: 1'
    outside_as_was
done; done

for second in disk1 other; do
    begin "a cache:prefer share with one link on its secondary ($second) and nothing else gets it back" "${MOVES[@]}"
    link 2020-01-02 nowhere /mnt/$second/sh/p/l
    cfg=$prefer
    [ $second = disk1 ] || cfg+='\nshareCachePool2="other"'
    planned "$cfg" "$(rows 'move from secondary' $second cache sh/p/l)"
    cache_is sh sh/p sh/p/l
    counter MOVEDFILES 1
    [ "${AGE_MOVER_DEBUG:-0}" != 2 ] || plan_dlog_has 'Amount of files on secondary storage: 1'
done

# rsync moves a misplaced file, whichever tool is chosen
for tool in rsync move; do for to in user0 cache; do
    begin "a link on a pool its share does not use moves to $to ($tool)" movefilesTool $tool rebalanceShares yes "${MOVES[@]}"
    cfg=$yes act='move unattended to secondary'
    [ $to = user0 ] || cfg=$prefer act='move unattended to primary'
    link 2020-01-02 nowhere /mnt/other/sh/p/l
    came=$(links_in other)
    planned "$cfg" "$(rows "$act" other $to sh/p/l)"
    check "the link is there as it was" "$came" "$(links_in $to)"
    check "no link is left" "" "$(links_in other)"
    counter MOVEDFILES 1
done; done

# as on Unraid, the array disk it landed on holds what /mnt/user0 shows
begin "the folder a link to nowhere lands in takes its source folder's date on the array disk that holds the link" "${MOVES[@]}"
link 2020-01-02 nowhere /mnt/cache/sh/d/l
touch -d 2020-01-03 /mnt/cache/sh/d
after_first_rsync 'mkdir -p /mnt/disk1/sh/d && cp -a /mnt/user0/sh/d/l /mnt/disk1/sh/d/l'
planned "$yes" "$(rows 'move from primary' cache user0 sh/d/l)"
check "the folder's date" 2020-01-03 "$(date -r /mnt/disk1/sh/d +%F)"

begin "a link goes by its own age, not its file's" age yes daysold 5 "${MOVES[@]}"
mk cache sh/new.txt sh/old.txt && touch -d 2019-01-01 /mnt/cache/sh/old.txt && touch -d '1 hour ago' /mnt/cache/sh/new.txt
link 2020-01-02 new.txt /mnt/cache/sh/oldlink
link now old.txt /mnt/cache/sh/newlink
planned "$yes" "$(rows 'move from primary' cache user0 sh/old.txt sh/oldlink; kept sh/new.txt sh/newlink)"
array_is sh sh/old.txt sh/oldlink
cache_is sh sh/new.txt sh/newlink

# big.iso is over 1 MB and holds no block: a link to it has neither its size nor its sparseness
begin "a link goes by its own size, not its file's" sizef yes sizeinM 1 "${MOVES[@]}"
mk cache sh/big.iso && truncate -s 2M /mnt/cache/sh/big.iso
link 2020-01-02 big.iso /mnt/cache/sh/l
planned "$yes" "$(kept sh/l; rows 'move from primary' cache user0 sh/big.iso)"
array_is sh sh/big.iso
cache_is sh sh/l

begin "the sparseness filter leaves a sparse file and moves a link" sparsnessf yes sparsnessv 5 "${MOVES[@]}"
mk cache sh/big.iso && truncate -s 2M /mnt/cache/sh/big.iso
link 2020-01-02 big.iso /mnt/cache/sh/l
planned "$yes" "$(rows 'move from primary' cache user0 sh/l)"
array_is sh sh/l
cache_is sh sh/big.iso

begin "the ignore list, hidden names and file types keep a link by its own name" filelistf yes filelistv "$T/skip.txt" ignoreHidden yes \
    filetypesf yes filetypesv iso "${MOVES[@]}"
outside
printf '%s\n' /mnt/cache/sh/gone /mnt/cache/sh/dir /mnt/cache/sh/p >"$T/skip.txt"
link 2020-01-02 nowhere /mnt/cache/sh/gone
link 2020-01-02 "$OUT/dir" /mnt/cache/sh/dir
link 2020-01-02 nowhere /mnt/cache/sh/p/l
link 2020-01-02 nowhere /mnt/cache/sh/.hidden
link 2020-01-02 nowhere /mnt/cache/sh/l.iso
link 2020-01-02 nowhere /mnt/cache/sh/l
planned "$yes" "$(kept 'sh/dir/*' 'sh/p/*' 'sh/ hidden files' 'sh/**/*.iso' sh/gone 'sh/ ignored files'; rows 'move from primary' cache user0 sh/l)"
array_is sh sh/l
cache_is sh sh/.hidden sh/dir sh/gone sh/l.iso sh/p sh/p/l
outside_as_was

# sh/only, which holds a link alone, is no empty folder to move or clean
for dir in down up; do
    way $dir
    begin "with Ignore symbolic links, files move $dir and links stay" ignoreSymlinks yes cleanFolders topFolder "${MOVES[@]}"
    outside
    mk $from sh/d/a.txt sh/b.txt && touch -d "${days[0]}" /mnt/$from/sh/d/a.txt && touch -d "${days[1]}" /mnt/$from/sh/b.txt
    link 2020-01-02 "$OUT/hop/in.txt" /mnt/$from/sh/d/abs
    link 2020-01-02 "$OUT/hop" /mnt/$from/sh/d/dir
    link 2020-01-02 a.txt /mnt/$from/sh/d/h1 && ln /mnt/$from/sh/d/h1 /mnt/$from/sh/d/h2
    link 2020-01-02 nowhere /mnt/$from/sh/only/gone
    before=$(links_in $from)
    planned "$cfg" "$(rows "$act" $from $to sh/d/a.txt sh/b.txt)"
    plan_log_has 'Skipping Symbolic Links: they stay where they are'
    holds $to sh sh/b.txt sh/d sh/d/a.txt
    holds $from sh sh/d sh/d/abs sh/d/dir sh/d/h1 sh/d/h2 sh/only sh/only/gone
    check "the links are as they were" "$before" "$(links_in $from)"
    counter MOVEDFILES 2
    outside_as_was
done

# sh has its own setting; sh2, after it, is on Use global
for own in yes no; do
    moves=sh2 stays=sh global=no
    [ $own = yes ] || moves=sh stays=sh2 global=yes
    begin "Ignore symbolic links $own for one share, $global for the next by the global setting" ignoreSymlinks $global "${MOVES[@]}"
    mkdir -p "$T/shares" "$T/shareOverrideConfig" && printf '%b\n' "$yes" >"$T/shares/sh2.cfg"
    printf '%s\n' 'moverOverride="yes"' "ignoreSymlinks=\"$own\"" >"$T/shareOverrideConfig/sh.cfg"
    printf '%s\n' 'moverOverride="yes"' 'ignoreSymlinks=""' >"$T/shareOverrideConfig/sh2.cfg"
    link 2020-01-02 nowhere /mnt/cache/sh/l
    link 2020-01-02 nowhere /mnt/cache/sh2/l
    planned "$yes" "$(rows 'move from primary' cache user0 $moves/l)"
    array_is $moves $moves/l
    cache_is sh sh2 $stays/l
    rm -rf "$T/shares/sh2.cfg" "$T/shareOverrideConfig"
done

begin "a misplaced link of a cache:yes share stays with Ignore symbolic links" ignoreSymlinks yes rebalanceShares yes "${MOVES[@]}"
link 2020-01-02 nowhere /mnt/other/sh/l
planned "$yes" ""
holds other sh sh/l

# all_ignored <case> <root> [key value]...: begin with the four ignore filters on, and at <root> one file for each, oldest first
all_ignored() {
    begin "$1" ignoreHidden yes filelistf yes filelistv "$T/skip.txt" filetypesf yes filetypesv iso ignoreSymlinks yes "${@:3}"
    echo /mnt/cache/sh/listed >"$T/skip.txt"
    mk "$2" sh/.hidden sh/listed sh/x.iso && touch -d 2020-01-01 "/mnt/$2/sh/.hidden" && touch -d 2020-01-02 "/mnt/$2/sh/listed" &&
        touch -d 2020-01-03 "/mnt/$2/sh/x.iso"
    link 2020-01-04 nowhere "/mnt/$2/sh/l"
}
all_ignored "a Move All run uses none of the ignore filters" cache omovercfg yes omoverthresh 0
planned "$yes" "$(rows 'move from primary' cache user0 sh/.hidden sh/listed sh/x.iso sh/l)"
array_is sh sh/.hidden sh/l sh/listed sh/x.iso
plan_log_lacks 'Skipping'

all_ignored "a cache:only share's misplaced files move by none of the ignore filters" other rebalanceShares yes "${MOVES[@]}"
planned 'shareUseCache="only"\nshareCachePool="cache"' "$(rows 'move unattended to primary' other cache sh/l sh/x.iso sh/listed sh/.hidden)"
cache_is sh sh/.hidden sh/l sh/listed sh/x.iso
plan_log_lacks 'Skipping'

# taken <root> <kind>: something at sh/l there, before a link to $leads comes
taken() {
    case $2 in
    same) link 2001-01-01 "$leads" "/mnt/$1/sh/l" && chown -h 0:0 "/mnt/$1/sh/l" ;;
    link) link 2001-01-01 elsewhere "/mnt/$1/sh/l" ;;
    file) mk "$1" sh/l ;;
    folder) mk "$1" sh/l/f.txt ;;
    esac
}
# Rsync replaces a link on the array and nothing else there, Unraid's move nothing; on the pool nothing is replaced by either, and
# a link there to the same target takes the date and owner of the one that comes
for leads in "$OUT/hop" nowhere; do for dir in down up; do for tool in rsync move; do for kind in same link file folder; do
    way $dir
    begin "a link to ${leads##*/} moves $dir where the target holds a $kind of its name ($tool)" movefilesTool $tool "${MOVES[@]}"
    outside
    link 2020-01-02 "$leads" /mnt/$from/sh/l
    came=$(links_in $from)
    taken $to $kind
    had=$(find "/mnt/$to" -printf '%P %y %l %T@ %U\n' | sort)
    planned "$cfg" "$(rows "$act" $from $to sh/l)"
    case $dir.$tool.$kind in
    down.rsync.same | down.rsync.link | up.*.same)
        check "the link is there as it was" "$came" "$(links_in $to)"
        holds $from sh
        counter MOVEDFILES 1
        ;;
    *)
        check "what was there is as it was" "$had" "$(find "/mnt/$to" -printf '%P %y %l %T@ %U\n' | sort)"
        check "the link is still on the source" "$came" "$(links_in $from)"
        counter MOVEDFILES 0
        case $dir.$tool in
        up.*) counter PRIMARYCONFLICTFILES 1 ;;
        down.rsync) counter MOVECONFLICTFILES 1 ;;
        *) counter NOTMOVEDFILES 1 ;;
        esac
        ;;
    esac
    outside_as_was
done; done; done; done

# only_copy <path>: a file there that no other has; only_copy_is <path>: it is still there
only_copy() { mkdir -p "${1%/*}" && printf 'the only copy\n' >"$1"; }
only_copy_is() { check "the file at $1" "the only copy" "$([ -L "$1" ] || cat "$1")"; }
for tool in rsync move; do for root in user0 user; do for mode in no yes; do
    begin "a link that leads to the file at its own place on the array stays, and so does the file ($tool, by /mnt/$root, testmode $mode)" \
        movefilesTool $tool testmode $mode "${MOVES[@]}"
    only_copy /mnt/user0/sh/l
    link 2020-01-02 /mnt/$root/sh/l /mnt/cache/sh/l
    planned "$yes" "$(rows 'move from primary' cache user0 sh/l)"
    only_copy_is /mnt/user0/sh/l
    check "the link" "/mnt/$root/sh/l" "$(readlink /mnt/cache/sh/l)"
    counter MOVEDFILES 0
    [ $tool = move ] || log_has 'Not moved: something else is already at "/mnt/user0/sh/l"; move it aside to move "/mnt/cache/sh/l"'
    [ $tool = move ] || counter MOVECONFLICTFILES 1
done; done; done

# a file moves first, and with it the link's first name goes; Unraid's move leaves the link when its other name's place is taken
for tool in rsync move; do
    begin "a link whose first name is deleted during the run stays, and so does the file at its other name's place ($tool)" \
        movefilesTool $tool "${MOVES[@]}"
    mk cache sh/a.txt && touch -d 2020-01-01 /mnt/cache/sh/a.txt
    link 2020-01-02 nowhere /mnt/cache/sh/h1 && ln /mnt/cache/sh/h1 /mnt/cache/sh/h2
    only_copy /mnt/user0/sh/h2
    if [ $tool = rsync ]; then after_first_rsync 'rm /mnt/cache/sh/h1'; else move_hook 'rm -f /mnt/cache/sh/h1'; fi
    planned "$yes" "$(rows 'move from primary' cache user0 sh/a.txt sh/h1 sh/h2)"
    [ $tool = rsync ] || move_unhook
    only_copy_is /mnt/user0/sh/h2
    check "the link" nowhere "$(readlink /mnt/cache/sh/h2)"
    counter MOVEDFILES 1
    [ $tool = move ] || counter MOVECONFLICTFILES 1
done

begin "a link whose first name is deleted during the run moves by its other name with Unraid's move chosen" movefilesTool move "${MOVES[@]}"
mk cache sh/a.txt && touch -d 2020-01-01 /mnt/cache/sh/a.txt
link 2020-01-02 nowhere /mnt/cache/sh/h1 && ln /mnt/cache/sh/h1 /mnt/cache/sh/h2
move_hook "rm -f /mnt/cache/sh/h1; $OLD_MOVE"
planned "$yes" "$(rows 'move from primary' cache user0 sh/a.txt sh/h1 sh/h2)"
move_unhook
array_is sh sh/a.txt sh/h2
cache_is sh

for kind in file folder; do
    begin "a link on a pool stays for a $kind on the array of a cache:no share, and the notice names Primary, its only storage" \
        notify errorsOnly rebalanceShares yes "${MOVES[@]}"
    if [ $kind = file ]; then mk user0 sh/l; else mk user0 sh/l/f.txt; fi
    link 2020-01-02 nowhere /mnt/cache/sh/l
    had=$(find /mnt/user0 -printf '%P %y %T@\n' | sort)
    planned 'shareUseCache="no"\nshareCachePool=""' "$(rows 'move unattended to primary' cache user0 sh/l)"
    check "what was there is as it was" "$had" "$(find /mnt/user0 -printf '%P %y %T@\n' | sort)"
    check "the link" nowhere "$(readlink /mnt/cache/sh/l)"
    ELAPSED_TIME=' 1 sec' reportTotals
    notices "$(notice_text warning 'No files moved or synchronized in 1 sec. 1 files not moved. 1 problem: 1 files not moved to Primary: something else is in their place there.' \
        '• 1 files not moved to Primary: something else is in their place there' \
        '' "$DETAILS")"
    log_has '1 files were not moved to the primary storage: something else is already in their place or on their way there. If Mover Tuning logs its actions, its log shows what is in the way, for up to 100 names a run.'
    log_has 'Not moved: something else is already at "/mnt/user0/sh/l"; move it aside to move "/mnt/cache/sh/l"'
done

# with either tool this link goes to rsync, which replaces what is on a file's way with a folder
for tool in rsync move; do for kind in file link; do for mode in no yes; do
    begin "a link to nowhere stays when the array holds a $kind at its folder's place, which stays too ($tool, testmode $mode)" \
        movefilesTool $tool testmode $mode "${MOVES[@]}"
    outside
    # with Rsync, the folder a link on the way leads to holds a link of that name too, which is not at the link's place
    [ $tool = move ] || { link 2020-01-01 nowhere "$OUT/dir/l" && WAS=$(outside_now); }
    if [ $kind = file ]; then only_copy /mnt/user0/sh/d; else link 2020-01-01 "$OUT/dir" /mnt/user0/sh/d; fi
    link 2020-01-02 nowhere /mnt/cache/sh/d/l
    planned "$yes" "$(rows 'move from primary' cache user0 sh/d/l)"
    if [ $kind = file ]; then only_copy_is /mnt/user0/sh/d; else check "the link on the way" "$OUT/dir" "$(readlink /mnt/user0/sh/d)"; fi
    check "the link" nowhere "$(readlink /mnt/cache/sh/d/l)"
    counter MOVECONFLICTFILES 1
    log_has 'Not moved: something else is already at "/mnt/user0/sh/d"; move it aside to move "/mnt/cache/sh/d/l"'
    outside_as_was
done; done; done

for mode in no yes; do for kind in file link; do
    begin "a link moves over a link another pool's move put there, not over a file (a $kind, testmode $mode)" testmode $mode rebalanceShares yes "${MOVES[@]}"
    if [ $kind = file ]; then only_copy /mnt/cache/sh/l && touch -d 2020-01-01 /mnt/cache/sh/l; else link 2020-01-01 first /mnt/cache/sh/l; fi
    link 2020-01-02 nowhere /mnt/other/sh/l
    planned "$yes" "$(rows 'move from primary' cache user0 sh/l; rows 'move unattended to secondary' other user0 sh/l)"
    if [ $kind = file ]; then counter MOVECONFLICTFILES 1; else counter MOVEDFILES 2; fi
    case $kind.$mode in
    file.no) only_copy_is /mnt/user0/sh/l ;;
    link.no) check "the link on the array" nowhere "$(readlink /mnt/user0/sh/l)" ;;
    esac
done; done

begin "a first sync of a link leaves the file at its place on the array, which it leads to" synchronizeCache yes movingThreshold 100 freeingThreshold 0
only_copy /mnt/user0/sh/l
link 2020-01-02 /mnt/user0/sh/l /mnt/cache/sh/l
planned "$yes" "$(rows 'sync from primary' cache user0 sh/l)"
only_copy_is /mnt/user0/sh/l
counter SYNCCONFLICTFILES 1
log_has 'Not synchronized: something else is already at "/mnt/user0/sh/l"; move it aside to synchronize "/mnt/cache/sh/l"'

for tool in rsync move; do
    begin "a link with a name outside the plan stays ($tool)" movefilesTool $tool
    link 2020-01-02 nowhere /mnt/cache/sh/l && ln /mnt/cache/sh/l /mnt/cache/sh/new
    row 'move from primary' f sh/l | list
    run_moves
    cache_is sh sh/l sh/new
    log_has 'Expected 2 files, got 1. Not moving "/mnt/cache/./sh/l"  to prevent breaking hardlinks'
    counter NOTMOVEDFILES 1
done

for tool in rsync move; do
    begin "a link to a file in use moves, and the file stays ($tool)" movefilesTool $tool "${MOVES[@]}"
    mk cache sh/a.txt
    link 2020-01-02 a.txt /mnt/cache/sh/l
    exec {held}<>/mnt/cache/sh/a.txt
    planned "$yes" "$(rows 'move from primary' cache user0 sh/l; kept sh/a.txt)"
    exec {held}>&-
    array_is sh sh/l
    cache_is sh sh/a.txt
done

# the targets have a dot, at which copyOf cuts the fraction off a file's time
for when in before after; do
    begin "a link given another target right $when Rsync copies it stays on the pool, and no copy of it on the array" "${MOVES[@]}"
    link 2020-01-02 release.1 /mnt/cache/sh/current
    if [ $when = before ]; then
        standin rsync 'ln -sfn release.2 /mnt/cache/sh/current'
    else
        after_first_rsync 'ln -sfn release.2 /mnt/cache/sh/current'
    fi
    planned "$yes" "$(rows 'move from primary' cache user0 sh/current)"
    check "the link on the pool" release.2 "$(readlink /mnt/cache/sh/current)"
    array_is sh
    counter MOVEDFILES 0
done

begin "a link given another target while it is copied to the pool stays on the array" "${MOVES[@]}"
mkdir -p /mnt/cache/sh
link 2020-01-02 release.1 /mnt/disk1/sh/current
after_first_rsync 'ln -sfn release.2 /mnt/disk1/sh/current'
planned "$prefer" "$(rows 'move from secondary' disk1 cache sh/current)"
check "the link on the array" release.2 "$(readlink /mnt/disk1/sh/current)"
cache_is sh
counter MOVEDFILES 0

begin "a link to nowhere stays when a file takes its place on the pool during its copy, and counts as left for it" "${MOVES[@]}"
mkdir -p /mnt/cache/sh
link 2020-01-02 nowhere /mnt/disk1/sh/l
after_first_rsync "printf 'the only copy\n' >/mnt/cache/sh/l"
planned "$prefer" "$(rows 'move from secondary' disk1 cache sh/l)"
only_copy_is /mnt/cache/sh/l
check "the link" nowhere "$(readlink /mnt/disk1/sh/l)"
counter PRIMARYCONFLICTFILES 1
counter VANISHEDFILES 0

for cmd in chown touch; do
    begin "a link stays on the array when $cmd cannot give the same link on the pool its owner or date" "${MOVES[@]}"
    link 2020-01-02 nowhere /mnt/disk1/sh/l
    link 2001-01-01 nowhere /mnt/cache/sh/l && chown -h 0:0 /mnt/cache/sh/l
    # shellcheck disable=SC2016 # the stand-in expands its own $*
    standin $cmd 'case " $* " in *" -h "*) echo "'$cmd': refused" >&2; exit 1 ;; esac'
    planned "$prefer" "$(rows 'move from secondary' disk1 cache sh/l)"
    rm -f "$T/bin/$cmd" && hash -r
    check "the link" nowhere "$(readlink /mnt/disk1/sh/l)"
    counter MOVEDFILES 0
    counter NOTMOVEDFILES 1
    log_has "$cmd: refused"
done

for ignore in no yes; do
    begin "a temporary copy of a link that an earlier run left on the pool goes, and is not moved (Ignore symbolic links $ignore)" \
        ignoreSymlinks $ignore "${MOVES[@]}"
    link 2020-01-02 nowhere /mnt/cache/sh/.ca.mover.tuning.Ab12Cd
    link 2020-01-02 nowhere /mnt/cache/sh/l
    if [ $ignore = no ]; then
        planned "$yes" "$(rows 'move from primary' cache user0 sh/l)"
        array_is sh sh/l
        cache_is sh
    else
        planned "$yes" ""
        array_is
        cache_is sh sh/l
    fi
    plan_log_has 'Removed "/mnt/cache/sh/.ca.mover.tuning.Ab12Cd", a temporary copy an earlier run left'
done

for mode in no yes; do
    begin "a link the filters keep counts as a file left in the top folder (testmode $mode)" testmode $mode cleanFolders topFolder age yes daysold 5 \
        "${MOVES[@]}"
    mk cache sh/p/a.txt && touch -d 2019-01-01 /mnt/cache/sh/p/a.txt
    link now nowhere /mnt/cache/sh/l
    planned "$yes" "$(rows 'move from primary' cache user0 sh/p/a.txt; kept sh/l)"
    log_has 'Not deleting top-level folder: contains 1 file(s), 0 subfolder(s): /mnt/cache/sh'
done

# Synchronize: what stays on the pool is copied to the array, and the sync record names its copies
KEEP=(movingThreshold 100 freeingThreshold 0)
sync() { rows 'sync from primary' cache user0 "$@"; }
unrecorded() { rows 'sync unrecorded from primary' cache user0 "$@"; }
recorded() { keys "the record" "$SYNC_RECORD" "${@/#/user0/}"; }

for mode in no yes; do
    first "links that stay on the pool are copied to the array as links, once (testmode $mode)" synchronizeCache yes testmode $mode "${KEEP[@]}"
    outside
    mk cache sh/d/a.txt && touch -d 2020-01-01 /mnt/cache/sh/d/a.txt
    link 2020-01-02 "$OUT/hop/in.txt" /mnt/cache/sh/d/abs
    link 2020-01-03 "$OUT/hop" /mnt/cache/sh/d/dir
    link 2020-01-04 a.txt /mnt/cache/sh/d/h1 && ln /mnt/cache/sh/d/h1 /mnt/cache/sh/d/h2
    link 2020-01-05 a.txt /mnt/cache/sh/d/rel
    link 2020-01-06 nowhere.txt /mnt/cache/sh/only/gone
    before=$(links_in cache)
    planned "$yes" "$(sync "${NAMES[@]}")"
    counter MOVEDFILES 7
    counter SYNCFAILED 0
    if [ $mode = yes ]; then
        array_is
    else
        array_is sh sh/d sh/only "${NAMES[@]}"
        check "each copy has its link's target, date, owner and names" "$before" "$(links_in user0)"
        recorded "${NAMES[@]}"
        again
        planned "$yes" "$(kept "${NAMES[@]}")"
        array_is sh sh/d sh/only "${NAMES[@]}"
        recorded "${NAMES[@]}"
    fi
    check "the links on the pool" "$before" "$(links_in cache)"
    outside_as_was
done

first "with Ignore symbolic links, a link already synchronized keeps its copy, and a new one gets none" synchronizeCache yes "${KEEP[@]}"
mk cache sh/a.txt && touch -d 2020-01-01 /mnt/cache/sh/a.txt
link 2020-01-02 nowhere /mnt/cache/sh/l
planned "$yes" "$(sync sh/a.txt sh/l)"
link now nowhere /mnt/cache/sh/new
again ignoreSymlinks yes
planned "$yes" "$(kept sh/a.txt)"
array_is sh sh/a.txt sh/l
cache_is sh sh/a.txt sh/l sh/new
recorded sh/a.txt sh/l
counter STALEREMOVED 0

for date in now 2020-01-03; do
    first "the copy of a link given another target follows it (its new date: $date)" synchronizeCache yes "${KEEP[@]}"
    link 2020-01-02 release.9 /mnt/cache/sh/current
    planned "$yes" "$(sync sh/current)"
    rm /mnt/cache/sh/current && link "$date" release.10 /mnt/cache/sh/current
    again
    planned "$yes" "$(sync sh/current)"
    check "the copy" "$(links_in cache)" "$(links_in user0)"
    recorded sh/current
done

# on_disk: the array as /mnt/user0 shows it on a server of one disk, whose copies go out of the share to $C
C=$COPIES_DIR
on_disk() { rmdir /mnt/user0 && mkdir -p /mnt/disk1 && ln -s disk1 /mnt/user0; }

first "the copy of a link gone from the pool goes, that of one renamed too, and what they led to stays" synchronizeCache yes "${KEEP[@]}"
on_disk
outside
link 2020-01-02 "$OUT/hop" /mnt/cache/sh/p/dir
link 2020-01-03 "$OUT/hop/in.txt" /mnt/cache/sh/old
link 2020-01-04 nowhere /mnt/cache/sh/stays
planned "$yes" "$(sync sh/p/dir sh/old sh/stays)"
rm -r /mnt/cache/sh/p && mv /mnt/cache/sh/old /mnt/cache/sh/new
again
planned "$yes" "$(unrecorded sh/new; kept sh/stays)"
array_is "$C" "$C/sh" "$C/sh/new" "$C/sh/stays" sh
recorded sh/new sh/stays
counter STALEREMOVED 2
outside_as_was

# a run holds the folder's files for the link's copy in their way, one an older version left in the share, which it then takes out
for next in sync rsync move; do
    first "the files of a folder that was a link reach the array the run after its copy goes (by $next)" synchronizeCache yes "${KEEP[@]}"
    on_disk
    outside
    link 2020-01-02 "$OUT/dir" /mnt/cache/sh/l
    link 2020-01-03 nowhere /mnt/cache/sh/stays
    planned "$yes" "$(sync sh/l sh/stays)"
    mv "/mnt/disk1/$C/sh"/* /mnt/disk1/sh/
    shown_from cache
    rm /mnt/cache/sh/l && mk cache sh/l/own.txt && touch -d 2020-01-01 /mnt/cache/sh/l/own.txt
    again
    planned "$yes" "$(unrecorded sh/l/own.txt; kept sh/stays)"
    array_is "$C" "$C/sh" "$C/sh/l" "$C/sh/stays" sh
    recorded sh/l sh/stays
    counter SYNCCONFLICTFILES 1
    counter STALESHOWN 0
    if [ $next = sync ]; then
        again
        planned "$yes" "$(unrecorded sh/l/own.txt; kept sh/stays)"
        recorded sh/l/own.txt sh/stays
        array_is "$C" "$C/sh" "$C/sh/l" "$C/sh/l/own.txt" "$C/sh/stays" sh sh/l
    else
        again movefilesTool $next "${MOVES[@]}"
        planned "$yes" "$(rows 'move from primary' cache user0 sh/l/own.txt sh/stays)"
        cache_is sh sh/l
        recorded
        array_is "$C" sh sh/l sh/l/own.txt sh/stays
    fi
    counter STALEREMOVED 1
    outside_as_was
done
first "a file newer than the last sync, in a folder that was a link, reaches the array the run after its copy goes" synchronizeCache yes "${KEEP[@]}"
on_disk
outside
link 2020-01-02 "$OUT/dir" /mnt/cache/sh/l
link 2020-01-03 nowhere /mnt/cache/sh/stays
planned "$yes" "$(sync sh/l sh/stays)"
mv "/mnt/disk1/$C/sh"/* /mnt/disk1/sh/
shown_from cache
rm /mnt/cache/sh/l && mk cache sh/l/own.txt
again
planned "$yes" "$(kept sh/stays; sync sh/l/own.txt)"
array_is "$C" "$C/sh" "$C/sh/l" "$C/sh/stays" sh
recorded sh/l sh/stays
counter SYNCCONFLICTFILES 1
counter STALESHOWN 0
again
planned "$yes" "$(kept sh/stays; sync sh/l/own.txt)"
array_is "$C" "$C/sh" "$C/sh/l" "$C/sh/l/own.txt" "$C/sh/stays" sh sh/l
recorded sh/l/own.txt sh/stays
counter SYNCCONFLICTFILES 0
counter STALEREMOVED 1
outside_as_was

# a link on the pool with no recorded copy, whose place on the array is taken: the same link there is recorded as its copy, all else stays
for leads in "$OUT/hop" nowhere; do for kind in same link file folder; do
    first "a link to ${leads##*/} to synchronize, where the array holds a $kind of its name" synchronizeCache yes "${KEEP[@]}"
    outside
    link 2020-01-02 nowhere /mnt/cache/sh/first
    planned "$yes" "$(sync sh/first)"
    link 2020-01-03 "$leads" /mnt/cache/sh/l
    taken user0 $kind
    had=$(find /mnt/user0/sh/l -printf '%P %y %l %T@ %U\n' | sort)
    again
    planned "$yes" "$(kept sh/first; unrecorded sh/l)"
    if [ $kind = same ]; then
        check "the copy" "$(links_in cache)" "$(links_in user0)"
        recorded sh/first sh/l
        counter SYNCCONFLICTFILES 0
    else
        check "what was there is as it was" "$had" "$(find /mnt/user0/sh/l -printf '%P %y %l %T@ %U\n' | sort)"
        recorded sh/first
        counter SYNCCONFLICTFILES 1
        log_has 'Not synchronized: something else is already at "/mnt/user0/sh/l"; move it aside to synchronize "/mnt/cache/sh/l"'
    fi
    outside_as_was
done; done

first "a link that arrives at a link's place as it is copied keeps that place, also when both lead to one file" synchronizeCache yes "${KEEP[@]}"
outside
link 2020-01-02 nowhere /mnt/cache/sh/first
planned "$yes" "$(sync sh/first)"
link 2020-01-03 "$OUT/hop/in.txt" /mnt/cache/sh/l
again
standin rsync "ln -s $OUT/dir/in.txt /mnt/user0/sh/l"
planned "$yes" "$(kept sh/first; unrecorded sh/l)"
array_is sh sh/first sh/l
check "the link that arrived" "$OUT/dir/in.txt" "$(readlink /mnt/user0/sh/l)"
recorded sh/first
counter SYNCCONFLICTFILES 1
outside_as_was

for tool in rsync move; do for edit in no pool array; do
    first "a synchronized link to move off the pool ($tool, given another target since: $edit)" synchronizeCache yes movefilesTool $tool "${KEEP[@]}"
    outside
    link 2020-01-02 "$OUT/hop" /mnt/cache/sh/l
    planned "$yes" "$(sync sh/l)"
    # not ln -sfn, which follows the target it is given
    [ $edit != pool ] || { rm /mnt/cache/sh/l && ln -s "$OUT/hop/in.txt" /mnt/cache/sh/l; }
    [ $edit != array ] || ln -sfn by.hand /mnt/user0/sh/l
    came=$(links_in cache)
    again "${MOVES[@]}"
    planned "$yes" "$(rows 'move from primary' cache user0 sh/l)"
    recorded
    if [ $edit = array ]; then
        check "the link on the pool" "$came" "$(links_in cache)"
        check "the link on the array" by.hand "$(readlink /mnt/user0/sh/l)"
        counter MOVECONFLICTFILES 1
    else
        cache_is sh
        check "the link on the array" "$came" "$(links_in user0)"
        counter MOVEDFILES 1
    fi
    outside_as_was
done; done

finish
