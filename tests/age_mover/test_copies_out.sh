#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# The synchronized copies out of their share, in .mover_tuning_copies on their own disk: a run removes each there once its
# file is gone.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/record_lib.sh"
OUT=$COPIES_DIR

# out <case> [key value]...: begin, with the array as /mnt/user0 shows it on a server of one disk: what disk1 holds
out() {
    begin "$1" synchronizeCache yes "${@:2}"
    rmdir /mnt/user0 && mkdir -p /mnt/disk1 "$T/record" && ln -s disk1 /mnt/user0
}
# share_is [path]...: exactly these names in share sh on the array, which the share shows once their files are gone
share_is() { check "share sh on the array holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" "$(tree user0/sh)"; }
# copies_are [share/path]...: exactly these files and folders out of the shares
copies_are() { check "$OUT holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" "$(tree "user0/$OUT")"; }
# copied <share/path>...: a kept file on the primary and its recorded copy out of the share, as a run leaves them
copied() {
    local p
    for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD" && take_out "$p"; done
}
take_out() { mkdir -p "/mnt/user0/$OUT/${1%/*}" && mv "/mnt/user0/$1" "/mnt/user0/$OUT/$1"; }
# prune [origin]: a run of the listed rows that checks share sh for stale copies
prune() {
    grep -q '[|][|]user0/sh$' "$SYNC_RECORD" || printf 'cache|%s||user0/sh\n' "${1:-$(stat -c %.9W /mnt/cache/sh)}" >>"$SYNC_RECORD"
    PRUNE_SHARES='cache|user0|sh' SYNC_RECORD_OK=yes
    run_moves
}

out "a file deleted from the primary shows nothing at its name, and the next run removes its copy"
copied sh/keep.txt sh/d/a.txt
rm /mnt/cache/sh/d/a.txt
share_is d
: | list
prune
share_is
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt
counter STALEREMOVED 1
log_has "Removed \"/mnt/disk1/$OUT/sh/d/a.txt\", the copy of a file gone from \"/mnt/cache/sh\""

out "a deleted file's folder in the share stays while it holds anything"
copied sh/keep.txt sh/d/e/a.txt
rm -r /mnt/cache/sh/d
mk user0 sh/d/theirs.txt
: | list
prune
share_is d d/theirs.txt
copies_are sh sh/keep.txt

out "a file put in the share at a deleted file's name stays when the deleted file's copy goes"
copied sh/keep.txt sh/a.txt
rm /mnt/cache/sh/a.txt
printf 'theirs\n' >/mnt/user0/sh/a.txt
: | list
prune
share_is a.txt
content_is /mnt/user0/sh/a.txt theirs
copies_are sh sh/keep.txt
recorded user0/sh/keep.txt

out "Test Mode removes no copy" testmode yes
copied sh/keep.txt sh/gone.txt
rm /mnt/cache/sh/gone.txt
: | list
prune
share_is
copies_are sh sh/gone.txt sh/keep.txt
log_has "TEST MODE: Would remove \"/mnt/disk1/$OUT/sh/gone.txt\""

out "the copies of a pool that was replaced go back into the share as its files"
copied sh/d/a.txt sh/b.txt
rm -r /mnt/cache/sh /mnt/user0/sh/d
chown 99:100 /mnt/user0/sh && chmod 777 /mnt/user0/sh
mk cache sh/new.txt
: | list
prune 1.000000000
share_is b.txt d d/a.txt
check "the folder made again is as the share's own" "777 99:100" "$(stat -c '%a %u:%g' /mnt/user0/sh/d)"
gone "/mnt/disk1/$OUT/sh/b.txt"
gone "/mnt/disk1/$OUT/sh/d/a.txt"
recorded
counter STALEREMOVED 0

out "a copy of a replaced pool that cannot go back keeps the record, so no later run removes it"
copied sh/d/a.txt
rm -r /mnt/cache/sh /mnt/user0/sh/d
printf 'a file\n' >/mnt/user0/sh/d
mk cache sh/new.txt
: | list
prune 1.000000000
there "/mnt/disk1/$OUT/sh/d/a.txt"
recorded user0/sh/d/a.txt
origin 'cache|1.000000000'
log_has "could not put \"/mnt/disk1/$OUT/sh/d/a.txt\" back at \"/mnt/disk1/sh/d/a.txt\""

out "a warning about kept copies says where they are, not to delete them from the share"
copied sh/a.txt
rm /mnt/cache/sh/a.txt
: | list
prune
copies_are sh sh/a.txt
counter STALENOTREMOVED 1
log_has "the 1 copies on user0 of its files are kept, 1 of them out of the share, in $OUT on their disk or pool."
log_lacks 'delete them from the share too'

finish
