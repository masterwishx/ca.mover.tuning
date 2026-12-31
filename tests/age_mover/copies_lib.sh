#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# Sourced by the tests of the synchronized copies out of their share, after lib.sh and record_lib.sh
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
# the moves end as a run's do, with the trap openRun sets before them; funcs.sh undoes it
# shellcheck disable=SC2329 # processTheMoves calls it
as_a_run() { force_turbo() { trap runExit EXIT; }; }
# copied <share/path>...: a kept file on the primary and its recorded copy out of the share, as a run leaves them
copied() {
    local p
    for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD" && take_out "$p"; done
}
take_out() { mkdir -p "/mnt/user0/$OUT/${1%/*}" && mv "/mnt/user0/$1" "/mnt/user0/$OUT/$1"; }
# prune [birth time]: a run of the listed rows that checks share sh for stale copies, synchronized from its folder there now, or
# from one of that time on a pool since replaced
prune() {
    grep -q '[|]user0/sh$' "$SYNC_RECORD" || printf 'cache|%s|%s|user0/sh\n' "${1:-$(stat -c %.9W /mnt/cache/sh)}" "${1:-$(stat -c %.9W /mnt/cache)}" >>"$SYNC_RECORD"
    PRUNE_SHARES='cache|user0|sh' SYNC_RECORD_OK=yes
    run_moves
}
# inside <share/path>...: a kept file and its recorded copy in the share, as a version without the folder left them
inside() { local p; for p; do mk cache "$p" && copy_of "$p" && line_of "$p" >>"$SYNC_RECORD"; done; }
# apart [folder]: share sh, or that folder, on disk1 is a file system of its own, as a ZFS dataset is, which a stand-in stat says unless
# one is mounted there; no rename or hard link leads out of it or into it
apart() {
    local at=/mnt/disk1/${1:-sh} real cross
    mkdir -p "$at"
    real=$(PATH=${PATH#"$T/bin:"} command -v stat)
    [ "$("$real" -c %d /mnt/disk1)" = "$("$real" -c %d "$at")" ] || return 0
    # shellcheck disable=SC2016 # the stand-ins expand their own
    standin stat 'case "$1 $2" in "-c %d"*)
    f=$2 rc=0; shift 3
    for p; do
        o=$('"$real"' -c "$f" -- "$p") || { rc=1; continue; }
        case $p in '"$at | $at"'/*) o=9$o ;; esac
        printf "%s\n" "$o"
    done
    exit $rc ;; esac'
    # shellcheck disable=SC2016
    cross='in=0 out=0; for p; do case $p in '"$at"'/*) in=1 ;; /mnt/disk1/'$OUT'/*) out=1 ;; esac; done
[ $in$out != 11 ] || { echo "${0##*/}: Invalid cross-device link" >&2; exit 1; }'
    standin mv "$cross"
    standin ln "$cross"
}
# together: the stand-ins of apart and a case's own go
together() { rm -f "$T"/bin/{stat,mv,ln,cp}; hash -r; }
# no_part: no temporary copy is left on any storage
no_part() { check "no temporary copy is left" "" "$(find /mnt/*/ -name '.ca.mover.tuning.*' 2>/dev/null)"; }
