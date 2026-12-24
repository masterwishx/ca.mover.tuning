#!/bin/bash
# shellcheck disable=SC1091,SC2016 # lib.sh is sourced from this folder; the names hold shell text as it is
# The share loop, through the real planner and moves: shell text in a share name (Unraid 6.12 takes ' $ and `), an ignore-list line,
# a file type or the log folder's name is only text; the sparseness filter; a share config with no valid shareUseCache
. "$(dirname "$0")/lib.sh"
unraid_paths
cd "$T/cwd" || exit 2 # where a name's touch would leave its file

NAME='Rock '\''n'\'' Roll $HOME `touch ran` $(touch ran); touch ran & (x)'
yes='shareUseCache="yes"\nshareCachePool="cache"'
prefer='shareUseCache="prefer"\nshareCachePool="cache"'
MOVE=(movingThreshold 0 freeingThreshold 0)

# named <share cfg> <actions>: planned for share NAME with that config, beside a cache:no share sh
named() {
    mkdir -p "$T/shares" && printf '%b\n' "$1" >"$T/shares/$NAME.cfg"
    rm -f ran
    planned 'shareUseCache="no"' "$2"
    check "no command in a name ran" "" "$(ls)"
    rm -f "$T/shares/$NAME.cfg"
}
# dated <days ago> <path>: a file that old
dated() { touch -d "$1 days ago" "$2"; }

begin "a cache:yes share: an old file moves, a young one stays by the age" "${MOVE[@]}" age yes daysold 5
mk cache "$NAME/old.txt" "$NAME/new.txt"
dated 10 "/mnt/cache/$NAME/old.txt"
named "$yes" "move from primary|/mnt/cache|/mnt/user0|$NAME/old.txt"$'\n'"keep on primary|/mnt/cache|none|$NAME/new.txt"
cache_is "$NAME" "$NAME/new.txt"
array_is "$NAME" "$NAME/old.txt"

begin "a cache:prefer share: its files on two array disks come to its pool"
mkdir -p "/mnt/cache/$NAME"
mk disk1 "$NAME/a.txt"
mk disk2 "$NAME/b.txt"
dated 1 "/mnt/disk1/$NAME/a.txt"
dated 2 "/mnt/disk2/$NAME/b.txt"
named "$prefer" "move from secondary|/mnt/disk1|/mnt/cache|$NAME/a.txt"$'\n'"move from secondary|/mnt/disk2|/mnt/cache|$NAME/b.txt"
cache_is "$NAME" "$NAME/a.txt" "$NAME/b.txt"

begin "a cache:prefer share: its file on a secondary pool comes to its pool"
mkdir -p "/mnt/cache/$NAME"
mk other "$NAME/a.txt"
named "$prefer"'\nshareCachePool2="other"' "move from secondary|/mnt/other|/mnt/cache|$NAME/a.txt"
cache_is "$NAME" "$NAME/a.txt"

begin "Move misplaced files: a cache:only share's file on another pool comes to its pool" rebalanceShares yes
mkdir -p "/mnt/cache/$NAME"
mk other "$NAME/a.txt"
named 'shareUseCache="only"\nshareCachePool="cache"' "move unattended to primary|/mnt/other|/mnt/cache|$NAME/a.txt"
cache_is "$NAME" "$NAME/a.txt"

# without the check on the mode, the empty config's pool file would move to the array, and with the others find would walk this folder
for cfg in '' 'shareCachePool="cache"' 'shareUseCache="Yes"\nshareCachePool="cache"'; do
    begin "a share config with no valid shareUseCache (${cfg:-an empty one}): Move misplaced files takes no file of the share or of the run's folder" \
        "${MOVE[@]}" rebalanceShares yes
    mkdir -p one/two/three "$T/shares" && touch one/two/three/stranger.txt
    # sz: a share after it, which still moves
    mk cache sh/a.txt sz/b.txt
    printf '%b\n' "$yes" >"$T/shares/sz.cfg"
    planned "$cfg" "move from primary|/mnt/cache|/mnt/user0|sz/b.txt"
    check "the run's folder holds its file" ./one/two/three/stranger.txt "$(find . -type f)"
    cache_is sh sh/a.txt sz
    array_is sz sz/b.txt
    plan_log_has "Error: \"$T/shares/sh.cfg\" gives no valid shareUseCache setting (yes, prefer, only or no), so the share is not moved."
    notices "warning|Shares not moved, their settings unreadable, empty or invalid: sh"
    rm -rf one "$T/shares/sz.cfg"
done

# find -path takes a glob: a line whose [ is not escaped would match the name with b for [b], not its own
odd='it'\''s "b" $HOME `touch ran` $(touch ran) [b]\1' other=${odd/\[b]/b}
to_array="move from primary|/mnt/cache|/mnt/user0|$NAME"
stays="keep on primary|/mnt/cache|none|$NAME"
begin "an ignore list's file, folder and wildcard stay, and names like theirs move" "${MOVE[@]}" filelistf yes filelistv "$T/skip.txt"
printf '%s\n' "/mnt/user/$NAME/$odd.txt" "/mnt/cache/$NAME/dir $odd" "/mnt/user/$NAME/w $odd*" >"$T/skip.txt"
mk cache "$NAME/$odd.txt" "$NAME/dir $odd/in.txt" "$NAME/w $odd.1" "$NAME/$other.txt" "$NAME/dir $other/in.txt" "$NAME/w $other.1"
dated 3 "/mnt/cache/$NAME/$other.txt"
dated 2 "/mnt/cache/$NAME/dir $other/in.txt"
dated 1 "/mnt/cache/$NAME/w $other.1"
named "$yes" "$stays/dir $odd/*"$'\n'"$stays/$odd.txt"$'\n'"$stays/w $odd*"$'\n'"$stays/ ignored files"$'\n'"$(printf '%s\n' \
    "$to_array/$other.txt" "$to_array/dir $other/in.txt" "$to_array/w $other.1")"
array_is "$NAME" "$NAME/$other.txt" "$NAME/dir $other" "$NAME/dir $other/in.txt" "$NAME/w $other.1"

begin "an ignored file type stays" "${MOVE[@]}" filetypesf yes filetypesv "o'k\$HOME"
mk cache "$NAME/a.o'k\$HOME" "$NAME/a.ok"
named "$yes" "$stays/**/*.o'k\$HOME"$'\n'"$to_array/a.ok"
array_is "$NAME" "$NAME/a.ok"

begin "a sparseness of .5: a file with more than half of its size on disk moves, as do an empty file and an empty folder" "${MOVE[@]}" \
    sparsnessf yes sparsnessv 5
mkdir -p /mnt/cache/sh/folder
: >/mnt/cache/sh/empty
# its length first: past a file's end, XFS can take more space than is written
for kib in 0 64 96; do truncate -s 128K "/mnt/cache/sh/$kib" && head -c "${kib}K" /dev/urandom 1<>"/mnt/cache/sh/$kib"; done
dated 3 /mnt/cache/sh/folder
dated 2 /mnt/cache/sh/empty
dated 1 /mnt/cache/sh/96
planned "$yes" "$(printf 'move from primary|/mnt/cache|/mnt/user0|sh/%s\n' folder empty 96)"
cache_is sh sh/0 sh/64

begin "with the filter off, a file with none of its size on disk moves too" "${MOVE[@]}"
mkdir -p /mnt/cache/sh && truncate -s 128K /mnt/cache/sh/0
planned "$yes" "move from primary|/mnt/cache|/mnt/user0|sh/0"
array_is sh sh/0

# the list file's name starts with the log folder
LOGS="$T/it's my \$HOME (logs); x"
printf '#!/bin/bash\n:\n' >"$T/bin/logger" && chmod 755 "$T/bin/logger"
echo 'version="7.2.0"' >/etc/unraid-version
share "a whole run with such a log folder: the file moves, and its list is in the folder" yes "${MOVE[@]}" loggingFolder "$LOGS"
rm -rf "$LOGS"
mk cache sh/a.txt
MOVER_RUN_METHOD=cron bash "$AM" start >"$T/out" 2>"$T/err"
check "it exited 0 with nothing on stderr" "0|" "$?|$(cat "$T/err")"
cache_is sh
array_is sh sh/a.txt
check "the list names the file" 1 "$(cat "$LOGS"/ca.mover.tuning/Filtered_files_*.list 2>/dev/null | grep -c '|/mnt/cache/sh/a.txt$')"
rm -rf "$LOGS"

finish
