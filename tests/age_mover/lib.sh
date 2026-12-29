#!/bin/bash
# shellcheck disable=SC2034 # the settings set here are read by age_mover's functions, sourced from funcs.sh
# Sourced by test_*.sh: each age_mover case runs the real processTheMoves with real rsync and the shipped default.cfg read by the real
# getMoverSettings; Unraid's move, notify, findmnt, mountpoint, zfs, mount, umount and rmdir are stand-ins. It deletes the folders in ROOTS.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN=$HERE/../../source/ca.mover.tuning/usr/local/emhttp/plugins/ca.mover.tuning
AM=${AM:-$PLUGIN/age_mover}
T=${T:-/tmp/age_mover_test} # test_folders.sh runs its plain-user half with its own T
ROOTS=(/mnt/cache /mnt/user0 /mnt/disk1 /mnt/disk2 /mnt/other /mnt/other2 /mnt/none)

# a mount at or under /mnt or /tmp (the test folders, and the sync record's) would put the host's files under the wipe,
# and one at a stand-in's path or above it the host's own under the stand-in; an unreadable mount table refuses too
no_host_mount() {
    awk '$5 ~ "^/(mnt|tmp)(/|$)" || $5 ~ "^/usr(/bin(/php)?|/libexec(/unraid(/move)?)?)?$" ||
        $5 ~ "^/usr/local(/s?bin(/move)?|/emhttp(/webGui(/scripts(/notify)?)?)?)?$" { exit 1 }' /proc/self/mountinfo
}
if [ "${AGE_MOVER_TEST:-}" != 1 ] || [ ! -e /.dockerenv ] || ! no_host_mount; then
    echo "lib.sh deletes ${ROOTS[*]} and folders in /tmp, and writes /usr/bin/php, Unraid's move and /usr/local/emhttp/webGui/scripts/notify: start" \
        "the tests with tests/age_mover/run.sh" >&2
    exit 2
fi

mkdir -p "$T/cwd" "$T/bin" "$T/tmp"
# mktemp's private folders stay inside the test folder
export TMPDIR=$T/tmp
# root installs the move stand-in; the plain-user run uses the one root installed before it
if [ "$(id -u)" = 0 ]; then
    mkdir -p /usr/libexec/unraid
    cat >/usr/libexec/unraid/move <<'EOF'
#!/bin/bash
# stand-in for Unraid's move: a name on the cache goes to the array (/mnt/user0), one on /mnt/other stays unless its share
# uses that pool, any other goes to the cache.
# A file is copied, as across disks, so names of one inode stay linked only when they come in the same run.
declare -A linked
while IFS= read -r p; do
    [ -n "$p" ] || continue
    root=${p#/mnt/} root=${root%%/*}
    rel=${p#/mnt/"$root"/} to=/mnt/cache
    [ "$root" = cache ] && to=/mnt/user0
    # a name on /mnt/other stays unless its share names that pool, as Unraid 7.4.1's move (probed 2026-12-16) leaves a
    # file on a pool its share does not use
    if [ "$root" = other ] && ! grep -qsE '^shareCachePool2?="other"' "/boot/config/shares/${rel%%/*}.cfg"; then
        echo "move: $p No such file or directory"
        continue
    fi
    # as Unraid 7.4.1's move: a file whose target exists stays, whatever the target, and the exit code is still 0. -L comes
    # first, as -d and -e follow a link
    if { [ -L "$p" ] || [ ! -d "$p" ]; } && { [ -L "$to/$rel" ] || [ -e "$to/$rel" ]; }; then
        echo "move: $p File exists"
        continue
    fi
    mkdir -p "$to/${rel%/*}"
    if [ ! -L "$p" ] && [ -d "$p" ]; then
        mkdir -p "$to/$rel" && rmdir "$p" 2>/dev/null
    else
        i=$(stat -c %i "$p")
        if [ -n "${linked[$i]}" ]; then ln -- "${linked[$i]}" "$to/$rel"; else cp -a -- "$p" "$to/$rel"; fi && rm -- "$p" && linked[$i]=$to/$rel
    fi && echo "move: $p Success"
done
# a folder that still holds a file left above stays too, and the exit code stays 0, as after File exists
exit 0
EOF
    chmod 755 /usr/libexec/unraid/move
    mkdir -p /usr/local/emhttp/webGui/scripts
    cat >/usr/local/emhttp/webGui/scripts/notify <<'EOF'
#!/bin/bash
# stand-in for Unraid's notify: each notice's importance|description, then its message's lines after a >, in $NOTIFY_LOG,
# and its link in $NOTIFY_LOG.links, after the $NOTIFY_LOG.hook a case puts there. As Unraid's, it breaks the message at \n
# (two characters; a newline shows as <newline>) and drops a notice of an event and second already sent (since $NOTIFY_LOG
# was last empty)
[ ! -f "${NOTIFY_LOG:?}.hook" ] || bash "$NOTIFY_LOG.hook"
event='Unraid Status' msg="" link=""
while getopts 'e:s:d:i:l:m:' o; do
    case $o in e) event=$OPTARG ;; d) desc=$OPTARG ;; i) imp=$OPTARG ;; m) msg=$OPTARG ;; l) link=$OPTARG ;; s) ;; *) exit 1 ;; esac
done
[ -s "$NOTIFY_LOG" ] || rm -f "$NOTIFY_LOG.sent" "$NOTIFY_LOG.links"
name="$event-$(date +%s)"
! grep -qxF -- "$name" "$NOTIFY_LOG.sent" 2>/dev/null || exit 0
echo "$name" >>"$NOTIFY_LOG.sent"
printf '%s|%s\n' "$imp" "$desc" >>"$NOTIFY_LOG"
printf '%s\n' "$link" >>"$NOTIFY_LOG.links"
msg=${msg//$'\n'/<newline>}
[ -z "$msg" ] || printf '%s\n' "${msg//'\n'/$'\n'}" | sed 's/^/>/' >>"$NOTIFY_LOG"
EOF
    chmod 755 /usr/local/emhttp/webGui/scripts/notify
fi
# a path in $T/zfs is a ZFS mountpoint (a tab, then its dataset, else the path less /mnt/), one in $T/fstypes another file
# system's (a tab, then its type); zfs logs calls to $T/zfs.calls
# and fails unanswered calls and each subcommand in $T/zfs.fail, with $T/zfs.reason (else zfs.fail) then a child's name
cat >"$T/bin/findmnt" <<'EOF'
#!/bin/bash
d=${0%/bin/findmnt}
# -rn -o FSTYPE,TARGET: zfs's and zfs.private's paths as ZFS, the other paths in mounts as XFS, a space and a \ escaped as
# -r writes them; it fails while zfs.findmnt.fail is there
if [ "$*" = '-rn -o FSTYPE,TARGET' ]; then
    [ ! -e "$d/zfs.findmnt.fail" ] || exit 1
    declare -A z
    {
        while IFS=$'\t' read -r p _; do
            [ -n "${z[$p]+x}" ] || printf 'zfs\t%s\n' "$p"
            z[$p]=1
        done < <(cat "$d/zfs" "$d/zfs.private" 2>/dev/null)
        while IFS= read -r p; do [ -n "${z[$p]+x}" ] || printf 'xfs\t%s\n' "$p"; done <"$d/mounts"
    } | sed 's/\\/\\x5c/g; s/ /\\x20/g; s/\t/ /'
    exit
fi
# zfs.private's lines are mount's, at a private folder
l=$(cat "${0%/bin/findmnt}/zfs" "${0%/bin/findmnt}/zfs.private" 2>/dev/null | awk -F'\t' -v p="${*: -1}" '$1 == p {print; exit}')
[ -n "$l" ] || { [ "$2" != fstype ] || awk -F'\t' -v p="${*: -1}" '$1 == p {print $2; exit}' "${0%/bin/findmnt}/fstypes" 2>/dev/null; exit 0; }
case "$2" in
source) n=${l#*$'\t'}; [ "$n" != "$l" ] || n=${l#/mnt/}; echo "$n" ;;
*) echo zfs ;;
esac
EOF
cat >"$T/bin/zfs" <<'EOF'
#!/bin/bash
d=${0%/bin/zfs}
n=${*: -1}
echo "zfs $*" >>"$d/zfs.calls"
# $T/zfs.on_<subcommand> runs first, as a write while zfs works
[ ! -f "$d/zfs.on_$1" ] || bash "$d/zfs.on_$1"
if grep -qxF -- "$1" "$d/zfs.fail" 2>/dev/null; then
    r=$(cat "$d/zfs.reason" 2>/dev/null) || r=zfs.fail
    printf "cannot %s '%s': %s\n%s/child\n" "$1" "$n" "$r" "$n" >&2
    exit 1
fi
# the line of file $1 for dataset $n
entry() { awk -F'\t' -v n="$n" '(NF > 1 ? $2 : substr($1, 6)) == n' "$1" 2>/dev/null; }
case "$*" in
# $T/zfs.children holds the children and snapshots
"list -r -H -t filesystem,volume,snapshot -o name "*)
    echo "$n"; cat "$d/zfs.children" 2>/dev/null || :
    ;;
# a pool 10% used of 1 TB
"list -Hpo available,used "*) printf '900000000000\t100000000000\n' ;;
# create makes the dataset's folder under its parent's mountpoint, and lists it; with $T/zfs.unmounted, as under a parent
# whose canmount is off, neither
"create "*)
    p=$(awk -F'\t' -v n="${n%/*}" '(NF > 1 ? $2 : substr($1, 6)) == n { print $1; exit }' "$d/zfs" 2>/dev/null)
    [ -n "$p" ] || { echo "cannot create '$n': parent does not exist" >&2; exit 1; }
    [ ! -e "$d/zfs.unmounted" ] || exit 0
    mkdir -- "$p/${n##*/}" && printf '%s\t%s\n' "$p/${n##*/}" "$n" >>"$d/zfs"
    ;;
# unmount unlists the dataset and hides its files, keeping its folder; mount lists it and brings them back, hiding,
# as an overlay mount does, what the folder gained meanwhile, and fails while mount has it at a private folder. The
# hidden folder is the old one, moved away, so a process inside it sees, as on Linux, what the mount hides
"unmount "*)
    l=$(entry "$d/zfs")
    [ -n "$l" ] || { echo "cannot unmount '$n': not currently mounted" >&2; exit 1; }
    echo "$l" >>"$d/zfs.off"
    grep -vxF -- "$l" "$d/zfs" >"$d/zfs.new"; mv "$d/zfs.new" "$d/zfs"
    mkdir -p "$d/zfs.store/$n" && find "${l%%$'\t'*}" -mindepth 1 -maxdepth 1 -exec mv -t "$d/zfs.store/$n" {} +
    ;;
"mount "*)
    [ -z "$(awk -F'\t' -v n="$n" '$2 == n' "$d/zfs.private" 2>/dev/null)" ] ||
        { echo "cannot mount '$n': filesystem already mounted" >&2; exit 1; }
    l=$(entry "$d/zfs.off" | tail -n 1) && f=${l%%$'\t'*}
    mkdir -p "$d/zfs.hidden" && { [ ! -d "$f" ] || mv -- "$f" "$(mktemp -u "$d/zfs.hidden/XXXXXX")"; } && mkdir -- "$f"
    find "$d/zfs.store/$n" -mindepth 1 -maxdepth 1 -exec mv -t "$f" {} +
    echo "$l" >>"$d/zfs"
    ;;
# mounted: $T/zfs's paths; not mounted: zfs.off's that zfs lacks, and $T/zfs.container's (canmount=off)
"list -H -o mounted,mountpoint -t filesystem")
    declare -A on=()
    while IFS=$'\t' read -r p _; do [ -z "$p" ] || { on[$p]=1; printf 'yes\t%s\n' "$p"; }; done < <(cat "$d/zfs" 2>/dev/null)
    while IFS=$'\t' read -r p _; do
        [ -z "$p" ] || [ -n "${on[$p]:-}" ] || { on[$p]=1; printf 'no\t%s\n' "$p"; }
    done < <(cat "$d/zfs.off" 2>/dev/null)
    while IFS= read -r p; do printf 'no\t%s\n' "$p"; done < <(cat "$d/zfs.container" 2>/dev/null)
    ;;
# the dataset's files go with it; OpenZFS removes its folder only when nothing is in it
"destroy "*) rmdir -- "$(entry "$d/zfs.off" | tail -n 1 | cut -f1)" 2>/dev/null; rm -rf -- "$d/zfs.store/$n" ;;
*) echo "zfs stand-in has no answer for: zfs $*" >&2; exit 1 ;;
esac
EOF
# mount -t zfs -o ro,zfsutil DATASET DIR moves an unmounted dataset's files into an empty DIR outside /mnt, umount back. Both log
# to zfs.calls (a mktemp DIR as PRIVATE), run zfs.on_mount.zfs or zfs.on_umount, fail on mount.zfs (zfs.reason: all it says) or umount;
# mount.zfs.late mounts, then fails, as mount.zfs does when it cannot update /etc/mtab; umount.late, as umount does
cat >"$T/bin/mount" <<'EOF'
#!/bin/bash
d=${0%/bin/mount}
p=${*: -1}
[[ $p == "${TMPDIR:-/tmp}"/ca.mover.tuning.?????? ]] && shown=PRIVATE || shown=$p
echo "mount ${*:1:$#-1} $shown" >>"$d/zfs.calls"
[ ! -f "$d/zfs.on_mount.zfs" ] || bash "$d/zfs.on_mount.zfs"
[ $# = 6 ] && [ "$1 $2 $3 $4" = "-t zfs -o ro,zfsutil" ] || { echo "mount stand-in has no answer for: mount $*" >&2; exit 1; }
n=$5
if grep -qxF mount.zfs "$d/zfs.fail" 2>/dev/null; then
    cat "$d/zfs.reason" >&2 2>/dev/null || echo "filesystem '$n' cannot be mounted, zfs.fail" >&2
    exit 1
fi
case $p in /mnt | /mnt/*) echo "mount stand-in: $p is under /mnt" >&2; exit 1 ;; esac
[ -d "$p" ] && [ -z "$(find "$p" -mindepth 1 -print -quit)" ] || { echo "mount stand-in: $p is not an empty folder" >&2; exit 1; }
if [ ! -d "$d/zfs.store/$n" ] || [ -n "$(awk -F'\t' -v n="$n" '$2 == n' "$d/zfs.private" 2>/dev/null)" ] ||
    [ -n "$(awk -F'\t' -v n="$n" '(NF > 1 ? $2 : substr($1, 6)) == n' "$d/zfs" 2>/dev/null)" ]; then
    echo "filesystem '$n' is already mounted" >&2
    exit 1
fi
find "$d/zfs.store/$n" -mindepth 1 -maxdepth 1 -exec mv -t "$p" {} +
printf '%s\t%s\n' "$p" "$n" >>"$d/zfs.private"
if grep -qxF mount.zfs.late "$d/zfs.fail" 2>/dev/null; then
    echo "filesystem '$n' was mounted, but /etc/mtab could not be updated" >&2
    exit 1
fi
EOF
cat >"$T/bin/umount" <<'EOF'
#!/bin/bash
d=${0%/bin/umount}
p=$1
l=$(awk -F'\t' -v p="$p" '$1 == p' "$d/zfs.private" 2>/dev/null)
[ -n "$l" ] && shown=PRIVATE || shown=$p
echo "umount $shown" >>"$d/zfs.calls"
[ ! -f "$d/zfs.on_umount" ] || bash "$d/zfs.on_umount"
[ $# = 1 ] || { echo "umount stand-in has no answer for: umount $*" >&2; exit 1; }
if grep -qxF umount "$d/zfs.fail" 2>/dev/null; then
    r=$(cat "$d/zfs.reason" 2>/dev/null) || r=zfs.fail
    echo "umount: $p: $r" >&2
    exit 32
fi
[ -n "$l" ] || { echo "umount: $p: not mounted." >&2; exit 32; }
find "$p" -mindepth 1 -maxdepth 1 -exec mv -t "$d/zfs.store/${l#*$'\t'}" {} +
grep -vxF -- "$l" "$d/zfs.private" >"$d/zfs.new"
mv "$d/zfs.new" "$d/zfs.private"
if grep -qxF umount.late "$d/zfs.fail" 2>/dev/null; then
    echo "umount: $p: filesystem was unmounted, but failed to update userspace mount table" >&2
    exit 16
fi
EOF
# as Linux does, rmdir refuses a folder something is mounted on
cat >"$T/bin/rmdir" <<'EOF'
#!/bin/bash
if [ -n "$(cat "${0%/bin/rmdir}/zfs" "${0%/bin/rmdir}/zfs.private" 2>/dev/null | awk -F'\t' -v p="${*: -1}" '$1 == p')" ]; then
    echo "rmdir: failed to remove '${*: -1}': Device or resource busy" >&2
    exit 1
fi
exec /bin/rmdir "$@"
EOF
# a path in $T/mounts is mounted: the pools' and, as with the array started, the array's, listed at load and again by
# begin and share
cat >"$T/bin/mountpoint" <<'EOF'
#!/bin/bash
grep -qsxF -- "${*: -1}" "${0%/bin/mountpoint}/mounts"
EOF
pools_mounted() { printf '%s\n' /mnt/cache /mnt/other /mnt/other2 /mnt/user0 >"$T/mounts"; }
# unmounted <path>...: these are not mounted, until begin or share
unmounted() { local p; for p; do grep -vxF -- "$p" "$T/mounts" >"$T/mounts.new"; mv "$T/mounts.new" "$T/mounts"; done; }
pools_mounted
chmod 755 "$T/bin/findmnt" "$T/bin/mountpoint" "$T/bin/zfs" "$T/bin/mount" "$T/bin/umount" "$T/bin/rmdir"
PATH=$T/bin:$PATH
export NOTIFY_LOG=$T/notify

# for the Clean ZFS datasets cases: a destroy's calls are list, unmount, the check at a private read-only mount, destroy
LS='list -r -H -t filesystem,volume,snapshot -o name'
DESTROYED=$(printf '%s\n' "zfs $LS cache/sh" 'zfs unmount cache/sh' 'mount -t zfs -o ro,zfsutil cache/sh PRIVATE' 'umount PRIVATE' \
    'zfs destroy cache/sh')
notice_for() { echo "warning|Clean empty ZFS datasets did not finish: $1"; }
NOTICE=$(notice_for '[cache/sh]')
# the notice of a cache/sh left out of view: why, and how to mount it back
BACK='move anything in /mnt/cache/sh aside, zfs mount cache/sh, then move it back into /mnt/cache/sh without replacing a file already there: keep both copies and compare them'
NOT_MOUNTED=$(notice_for "[cache/sh] (not mounted: stop writes to the share, $BACK)")
HIDDEN=$(notice_for "[cache/sh] (a file is hidden under it: stop writes to the share, zfs unmount cache/sh, $BACK)")
read_only_notice() { notice_for "[cache/sh] (mounted read-only at $1: stop writes to the share, umount $1, $BACK)"; }
no_private() { check "no private mount folder left" "" "$(find "$TMPDIR" -maxdepth 1 -name 'ca.mover.tuning.*')"; }
notices() { check "notices" "$1" "$(cat "$NOTIFY_LOG" 2>/dev/null)"; }
# notice_text <importance> <description> [message line]...: a notice as the notify stand-in records it
notice_text() { printf '%s|%s\n' "$1" "$2"; (($# < 3)) || printf '>%s\n' "${@:3}"; }
DETAILS='The mover log has the details.'

# age_mover runs its command on load, so only its functions and its top-level start values are taken
awk '/^[A-Za-z_][A-Za-z0-9_]*\(\) \{/,/^\}/' "$AM" >"$T/funcs.sh"
. "$PLUGIN/cfg.sh"
. "$T/funcs.sh"
# -g: fresh sources them inside a function
{ grep -E '^[A-Z_]+=(-?[0-9]+|"")$' "$AM"; sed -En 's/^declare -A ([A-Z_]+=\(\))$/declare -gA \1/p' "$AM"; } >"$T/globals.sh"
if ! declare -F processTheMoves getMoverSettings >/dev/null; then
    echo "lib.sh: processTheMoves or getMoverSettings did not load from $AM" >&2
    exit 2
fi
LOGFOLDER=$T MOVER_LOG=$T/log MOVER_DEBUG_LOG=$T/dlog
MOVER_STATUS=$T/mover.ini STATS_FILE=$T/stats MOVER_ACTIONLIST=$T/actions SOFTSTOPFILE=$T/softstop SOFTSTOP_ACK=false
PAUSEFILE=$T/pause MOVINGFILE=$T/moving PIDFILE=$T/pid MOVERTUNINGCFGFILE=$T/cfg MOVERTUNING_OVERRIDE_CFGFOLDER=$T/shareOverrideConfig
MOVERTUNING_DEFAULT_CFGFILE=$PLUGIN/default.cfg FILES_IN_USE_HELPER=$PLUGIN/files_in_use NOW=2026-01-02T030405 UNRAID_VERSION=7.2.0
SYNC_RECORD=$T/record/sync.record SYNC_RECORD_FLASH=$T/boot/ca.mover.tuning/sync.record.gz POOLCFG_DIR=$T/pools
SYNC_RECORD_UNTRUSTED=$T/untrusted RESYNC_KEPT=$T/resync.kept SCRIPTS_PIDFILE=$T/scripts.pid WATCHDOGFROM=$T/wd_from
eval "$(grep -E '^(SYNC_RECORD_KEY|RESTORED_KEY|COPIES_DIR)=' "$AM")"
export TZ=UTC # NOW turns into the sync date in local time
export MT_CFG_LOCK=$T/cfg.lock # cfg.sh's config lock, in the test folder
DEBUGLOGGING=no
[ "${AGE_MOVER_DEBUG:-0}" != 2 ] || DEBUGLOGGING=fileOnly
HDR='PRIMARYSTORAGENAME|SHARENAME|SHAREUSECACHE|MODIFYTIME|FILESIZE|POOLSUM|THRESHOLD|PROJECTED|NBLINKS|INODE|ACTION|FROM|TO|FILETYPE|FILEPATH'
FAILS=0 CHECKS=0

# setting [key value]...: the shipped defaults with these keys changed, as getMoverSettings reads them; its stderr in $T/setting.err
setting() {
    cp "$PLUGIN/default.cfg" "$T/cfg"
    while [ $# -ge 2 ]; do
        grep -q "^$1=" "$T/cfg" || { echo "setting: $1 is not in default.cfg" >&2; exit 2; }
        sed -i "s|^$1=.*|$1=\"$2\"|" "$T/cfg"
        shift 2
    done
    getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err" || { echo "setting: getMoverSettings failed on $T/cfg" >&2; exit 2; }
    MOVER_PROGRESS=yes
}

# age_mover's top-level associative arrays, which globals.sh leaves out: global and empty, as at a run's start
arrays() {
    local a
    while IFS= read -r a; do unset "$a" && declare -gA "$a"; done < <(sed -n 's/^declare -A \([A-Z_][A-Z0-9_]*\)=()$/\1/p' "$AM")
}

# fresh [key value]...: age_mover's start values and the case's settings, on the folders as they are
fresh() {
    . "$T/globals.sh"
    arrays
    IS_CRON=1 # after the start values: as under cron, nothing goes to syslog
    SHARE_SYNC_SETTINGS="" # set by the share loop, which planned() runs
    setting debuglogging "$DEBUGLOGGING" "$@"
}

# begin <case> [key value]...: empty pools and disks, then fresh
begin() {
    CASE=$1
    shift
    rm -rf "${ROOTS[@]}" "$SOFTSTOPFILE" "$PAUSEFILE" "$T/row_error" "$T/zfs" "$T/zfs".* "$T/after_rsync" "$T/bin/rsync" /boot/config/shares \
        "$MOVER_LOG" "$NOTIFY_LOG" "$NOTIFY_LOG.hook" "$NOTIFY_LOG.links" "$T/pid.kept" "$TMPDIR"/ca.mover.tuning.* "$T/record" "${T:?}/boot" \
        "$SYNC_RECORD_UNTRUSTED" "$T/fstypes" "$RESYNC_KEPT" "$RESYNC_KEPT.new"
    # as on Unraid, the flash drive is there; the copy's folder in it is not
    mkdir -p /mnt/cache /mnt/user0 "$T/boot"
    # shown_from's link; a test's own folder there stays
    [ ! -L /mnt/user ] || rm /mnt/user
    pools_mounted
    fresh "$@"
}

# after_first_rsync <command>: runs the command once, right after the case's first rsync ends; its errors go to the stderr
# run_moves checks. The wrapper renames its process, or copyPids would take it for the copy
after_first_rsync() {
    local h=$T/after_rsync e=$T/row_error
    printf '%s\n' "$1" >"$h"
    # shellcheck disable=SC2016 # the wrapper expands its own $$, $@ and $?
    printf '#!/bin/bash\nprintf hook >/proc/$$/comm\n%q "$@"\nrc=$?\n[ -e %q ] && { bash %q 2>>%q || echo "after_first_rsync: the command failed" >>%q; rm -f %q; }\nexit $rc\n' \
        "$(PATH=${PATH#"$T/bin:"} command -v rsync)" "$h" "$h" "$e" "$e" "$h" >"$T/bin/rsync"
    chmod 755 "$T/bin/rsync"
}

# standin <command> <code>: the command runs the code, then the real command; begin removes an rsync one. The run is a
# subshell of the test script, so it would keep a command the script found before
standin() {
    printf '#!/bin/bash\n%s\nexec %q "$@"\n' "$2" "$(PATH=${PATH#"$T/bin:"} command -v "$1")" >"$T/bin/$1"
    chmod 755 "$T/bin/$1"
    hash -r
}

# move_hook <command>: Unraid's move runs the command first, until move_unhook; the real one keeps the name a stopped run waits for
move_hook() {
    mkdir -p "$T/real" && mv /usr/libexec/unraid/move "$T/real/move"
    cat >/usr/libexec/unraid/move <<EOF
#!/bin/bash
$1
exec "$T/real/move" "\$@"
EOF
    chmod 755 /usr/libexec/unraid/move
}
move_unhook() { mv "$T/real/move" /usr/libexec/unraid/move; }

# a hook, run once, that stops the mover: one stop signals the run alone, as a kill of its pid does; the plugin's is
# age_mover stop, run outside the run, which signals every process of it. The hook waits until that stop says it waits
# for the run or has ended, and notes whether the run's pid file is still there. $2: what the run's hook does first ($p: the run)
stop_hook() {
    cat <<EOF
rm -f "\$0"
p=\$PPID
while [ "\$(cut -d' ' -f4 /proc/\$p/stat)" != $$ ]; do p=\$(cut -d' ' -f4 /proc/\$p/stat); done
EOF
    # shellcheck disable=SC2016 # the hook expands its own $p
    if [ "$1" = run ]; then printf '%s\n' "${2:-:}" 'kill -TERM "$p"'; return; fi
    cat <<EOF
echo "\$p" >"$T/pid"
# the run is this test's subshell, named as the test: the stop takes it, and it alone, for a mover
( setsid bash -c '. "$PLUGIN/cfg.sh"; . "$T/funcs.sh"; RUN=\$0; isMoverPid() { [ "\$1" = "\$RUN" ]; }; PIDFILE="$T/pid" SCRIPTS_PIDFILE="$T/scripts.pid" MOVER_STATUS="$T/mover.ini" PAUSEFILE="$T/pause" MOVINGFILE="$T/moving" WATCHDOGFROM="$T/wd_from"; stop' "\$p" \\
    </dev/null >"$T/stop.out" 2>&1 & )
for _ in \$(seq 100); do grep -qs -e 'mover: stopped' -e 'mover: waiting' "$T/stop.out" && break; sleep 0.1; done
[ ! -f "$T/pid" ] || echo kept >"$T/pid.kept"
EOF
}
# unraid_stop: as Unraid 7.4's mover stop: a TERM to the pid in Unraid's pid file, and to it alone, a KILL if it still runs
# 2 s later, then the pid file goes
unraid_stop() {
    local pid
    pid=$(cat /var/run/mover.pid)
    kill -TERM "$pid"
    for _ in {1..20}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
    kill -KILL "$pid" 2>/dev/null
    rm -f /var/run/mover.pid
}
# a stand-in's words that keep it until let_go, a minute at most
UNTIL_LET_GO="for _ in {1..600}; do [ ! -e $T/let_go ] || break; sleep 0.1; done"
# let_go: the stand-ins kept until now go on, after a second in which what must wait for them would show that it does not
let_go() { sleep 1; touch "$T/let_go"; }

# mk <root> <share/path>...: a 2-byte file at /mnt/<root>/<path>
mk() {
    local r=$1 p
    shift
    for p; do
        mkdir -p "/mnt/$r/${p%/*}" && printf 'x\n' >"/mnt/$r/$p"
    done
}

# shown_from <storage>: /mnt/user, which shows what <storage> holds, as the shares do for the storage they read first
shown_from() { ln -sT "$1" /mnt/user; }

# row <action> <type> <share/path> [links inode mtime]: the planner's row for the name, stat'd where it is now; the
# planner reads the array by disk, so a row from the secondary comes from /mnt/disk1 or /mnt/disk2. ROW_FROM/ROW_TO: other storages
row() {
    local from to p m i n s
    case "$1" in
    "keep on primary") from=/mnt/cache to=none ;;
    *"from primary") from=/mnt/cache to=/mnt/user0 ;;
    *"from secondary") from=/mnt/disk1 to=/mnt/cache; [ -e "/mnt/disk2/$3" ] && from=/mnt/disk2 ;;
    "move unattended to primary") from=/mnt/other to=/mnt/cache ;;
    *) from=/mnt/other to=/mnt/user0 ;;
    esac
    from=${ROW_FROM:-$from} to=${ROW_TO:-$to}
    for p in "$from/$3" "/mnt/other/$3" ""; do [ -e "$p" ] || [ -L "$p" ] && break; done
    [ -n "$p" ] || { echo "row: no $3 under $from or /mnt/other" | tee -a "$T/row_error" >&2; return 1; }
    read -r m i n s < <(stat -c '%Y %d:%i %h %s' "$p")
    printf 'cache|%s|yes|%s|%s|0|0|0|%s|%s|%s|%s|%s|%s|%s\n' "${3%%/*}" "${6:-$m}" "$s" "${4:-$n}" "${5:-$i}" "$1" "$from" "$to" "$2" "$3"
}

# list: the rows on stdin as the action list; as in the planner, a hardlink group's size counts on its first name only
list() {
    { echo "$HDR"; awk -F'|' -v OFS='|' '$9 > 1 && seen[$12 "|" $9 "|" $10 "|" $4]++ { $5 = 0 } 1'; } >"$MOVER_ACTIONLIST" ||
        echo "list: awk or the write of the action list failed" >>"$T/row_error"
}

# run_moves [stderr]: processTheMoves after the totals the planner counts per direction; stderr must be exactly the given
# text, nothing by default. START_AT dates the run's start; RUN_RC is the run's exit status
run_moves() {
    read -r TOTALPRIMARYFILES TOTALPRIMARYFOLDERS TOTALPRIMARYSIZE TOTALSECONDARYFILES TOTALSECONDARYFOLDERS TOTALSECONDARYSIZE \
        TOTALUNATTENDEDFILES TOTALUNATTENDEDFOLDERS TOTALUNATTENDEDSIZE < <(awk -F'|' '
        NR == 1 { next }
        { d = "" }
        $11 == "move from primary" || $11 == "sync from primary" || $11 == "sync unrecorded from primary" { d = "p" }
        $11 == "move from secondary" { d = "s" }
        $11 ~ /unattended/ { d = "u" }
        d != "" { n[d ($14 == "d" ? "d" : "f")]++; sz[d] += $5 }
        END { print n["pf"] + 0, n["pd"] + 0, sz["p"] + 0, n["sf"] + 0, n["sd"] + 0, sz["s"] + 0, n["uf"] + 0, n["ud"] + 0, sz["u"] + 0 }
    ' "$MOVER_ACTIONLIST")
    TOTALFILES=$((TOTALPRIMARYFILES + TOTALSECONDARYFILES + TOTALUNATTENDEDFILES))
    TOTALFOLDERS=$((TOTALPRIMARYFOLDERS + TOTALSECONDARYFOLDERS + TOTALUNATTENDEDFOLDERS))
    START_TIME=${START_AT:-$EPOCHSECONDS}
    : >"$MOVER_LOG"
    : >"$MOVER_DEBUG_LOG"
    rm -f "$T/counters"
    (
        cd "$T/cwd" || exit
        processTheMoves
        while IFS='=' read -r v _; do [[ $v == declare* ]] || printf '%s=%q\n' "$v" "${!v}"; done <"$T/globals.sh" >"$T/counters"
    ) >"$T/out" 2>"$T/err"
    RUN_RC=$?
    check "the rows were built and processTheMoves returned with $([ -n "${1:-}" ] && echo the expected text || echo nothing) on stderr" "${1:-}" \
        "$(cat "$T/row_error" "$T/err" 2>/dev/null; [ -f "$T/counters" ] || echo "processTheMoves did not return")"
    [ ! -f "$T/counters" ] || . "$T/counters"
}

# planned <share cfg lines> <actions>: the real share loop, holds and planner on share sh (others in $T/shares; pools cache and
# other), then the moves with the record, sync settings, shares to prune, SYNCFAILED and a run's notice lines they left;
# SYNCFAILED in $T/syncfailed
planned() {
    rm -rf "$POOLCFG_DIR" "$T/filtered" "$MOVER_ACTIONLIST" "$T/planned.vars"
    mkdir -p "$T/shares" "$POOLCFG_DIR" && printf '%b\n' "$1" >"$T/shares/sh.cfg"
    touch "$POOLCFG_DIR/cache.cfg" "$POOLCFG_DIR/other.cfg"
    : >"$T/held"
    : >"$MOVER_DEBUG_LOG"
    (
        # shellcheck disable=SC2034 # read by createFilteredFilelist and decideMoveActions
        CFGPATH=$T/shares FILTERED_FILELIST=$T/filtered HELD_FILELIST=$T/held overrideFlag=0
        # the planning steps of start(), in its order
        createFilteredFilelist || exit
        [ "$MOVE_IN_USE" = "yes" ] || holdOpenFiles
        holdPartialHardlinks
        decideMoveActions
        echo "$SYNCFAILED" >"$T/syncfailed"
        printf '%s=%q\n' SYNC_RECORD_OK "$SYNC_RECORD_OK" SHARE_SYNC_SETTINGS "$SHARE_SYNC_SETTINGS" SYNCFAILED "$SYNCFAILED" \
            PRUNE_SHARES "$PRUNE_SHARES" NOTICE_LINES "$NOTICE_LINES" >"$T/planned.vars"
        # the record view start() leaves for processTheMoves, global as in a run
        declare -p VIEW_DROPPED TEST_SYNCED TEST_ORIGIN | sed 's/^declare -A /declare -gA /' >>"$T/planned.vars"
    ) >/dev/null 2>"$T/plan.err"
    cp "$MOVER_LOG" "$T/plan.log" 2>/dev/null || : >"$T/plan.log"
    cp "$MOVER_DEBUG_LOG" "$T/plan.dlog"
    check "the share loop and planner wrote nothing on stderr" "" "$(cat "$T/plan.err")"
    check "the planner's actions" "$2" "$(awk -F'|' 'NR > 1 { print $11 "|" $12 "|" $13 "|" $15 }' "$MOVER_ACTIONLIST" 2>/dev/null)"
    # shellcheck disable=SC1091 # written by the subshell above
    [ ! -f "$T/planned.vars" ] || . "$T/planned.vars"
    run_moves
    check "nothing is written to /mnt/none" no "$([ -e /mnt/none ] && echo yes || echo no)"
    rm -rf "$POOLCFG_DIR"
}
# again [key value]...: the next run on the same config file, which keeps the lastCacheSync the last run set
# shellcheck disable=SC1091,SC2034 # globals.sh is written at run time; age_mover's functions read these settings
again() {
    . "$T/globals.sh"
    IS_CRON=1
    while [ $# -ge 2 ]; do cfg_set "$T/cfg" "$1" "$2"; shift 2; done
    getMoverSettings "$T/cfg" >/dev/null 2>"$T/setting.err" || { echo "again: getMoverSettings failed on $T/cfg" >&2; exit 2; }
    MOVER_PROGRESS=yes SYNC_RECORD_OK=yes
}
# first <case> [key value]...: begin, with the record usable as start() finds it
# shellcheck disable=SC2034 # read by the planner and processTheMoves
first() { begin "$@" && SYNC_RECORD_OK=yes; }

# a share override makes getMoverSettings read Unraid's /boot/config/ident.cfg: a mount at /boot (the flash drive) refuses
ident_cfg() {
    if ! awk '$5 ~ "^/boot(/|$)" { exit 1 }' /proc/self/mountinfo; then
        echo "${0##*/} writes /boot/config and /boot is a mount here: start it with tests/age_mover/run.sh" >&2
        exit 2
    fi
    mkdir -p /boot/config
    printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg
}

# unraid_paths: for the cases that write under /boot, /var/local and /usr/local, /var/run's mover files and
# /etc/unraid-version; a mount at one (Unraid's flash drive) refuses
unraid_paths() {
    if ! awk '$5 ~ "^/(boot|var/local|usr/local)(/|$)" ||
        $5 ~ "^/(var|usr|(var/)?run(/mover\\.(with_scripts\\.)?pid)?|etc(/unraid-version)?)$" { exit 1 }' /proc/self/mountinfo; then
        echo "${0##*/} writes Unraid's paths and one is a mount here: start it with tests/age_mover/run.sh" >&2
        exit 2
    fi
}
CFG=/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
# share <case> <shareUseCache> [key value]...: share sh on pool cache, two pools, and the shipped plugin defaults with these keys
# changed; the value - removes the key
share() {
    CASE=$1
    local use=$2
    shift 2
    rm -rf "${ROOTS[@]}" /boot/config /var/local/emhttp /var/run/mover.pid /var/run/mover.with_scripts.pid "$T/mdcmd.calls"
    pools_mounted
    mkdir -p /mnt/cache /mnt/user0 /mnt/disk1 /boot/config/plugins/ca.mover.tuning /boot/config/shares /boot/config/pools /var/local/emhttp \
        /usr/local/emhttp/state
    printf '%s\n' 'shareCacheEnabled="yes"' 'shareMoverLogging="yes"' >/boot/config/share.cfg
    printf '%s\n' 'NAME="Tower"' 'timeZone="UTC"' >/boot/config/ident.cfg
    printf '%s\n' "shareUseCache=\"$use\"" 'shareCachePool="cache"' >/boot/config/shares/sh.cfg
    : >/boot/config/pools/cache.cfg
    : >/boot/config/pools/fast.cfg
    printf '%s\n' 'md_write_method="auto"' >/var/local/emhttp/var.ini
    cp "$PLUGIN/default.cfg" "$CFG"
    while [ $# -ge 2 ]; do
        grep -q "^$1=" "$CFG" || { echo "share: $1 is not in default.cfg" >&2; exit 2; }
        if [ "$2" = - ]; then sed -i "/^$1=/d" "$CFG"; else sed -i "s|^$1=.*|$1=\"$2\"|" "$CFG"; fi
        shift 2
    done
}

check() { # check <what> <expected> <got>
    CHECKS=$((CHECKS + 1))
    if [ "$2" = "$3" ]; then
        echo "ok - $CASE: $1"
    else
        FAILS=$((FAILS + 1))
        echo "not ok - $CASE: $1"
        printf '%s\n' "  expected:" "${2:-(nothing)}" "  got:" "${3:-(nothing)}" | sed 's/^/    /'
    fi
}
tree() { (cd "/mnt/$1" 2>/dev/null && find . -mindepth 1 | sed 's|^\./||' | LC_ALL=C sort); }
# holds <root> [path]...: exactly these names under /mnt/<root>, nothing else
holds() { local r=$1; shift; check "$r holds exactly${*:+ $*}" "$( (($#)) && printf '%s\n' "$@" | LC_ALL=C sort)" "$(tree "$r")"; }
cache_is() { holds cache "$@"; }
array_is() { holds user0 "$@"; }
links() { check "$2 on the array has $1 links" "$1" "$(stat -c %h "/mnt/user0/$2" 2>&1)"; }
# one_file <path> <path>: the two names are one file and it has no other link
one_file() { check "$1 and $2 are one file of 2 links" "2 2 yes" "$(stat -c %h -- "$1" "$2" 2>&1 | paste -sd' ') $([ "$1" -ef "$2" ] && echo yes || echo no)"; }
# content_is <path> <line>...: a regular file, not a link, whose bytes are exactly these lines
content_is() {
    local f=$1 got="not a regular file"
    shift
    if [ -f "$f" ] && [ ! -L "$f" ]; then got=$(printf '%s\n' "$@" | cmp - "$f" 2>&1) && got=same; fi
    check "$f holds: $*" same "$got"
}
counter() { check "$1 is $2" "$2" "${!1}"; }
there() { check "$1 is there" yes "$([ -e "$1" ] && echo yes || echo no)"; }
gone() { check "$1 is gone" no "$([ -e "$1" ] && echo yes || echo no)"; }
# keys <what> <file> [key]...: the record (or its copy on the flash drive, a .gz) holds exactly these keys of files
keys() {
    check "$1 holds ${*:3}" "$(printf '%s\n' "${@:3}")" \
        "$( { if [[ "$2" == *.gz ]]; then gzip -dc -- "$2"; else cat -- "$2"; fi; } 2>&1 | sed -E 's/^([^|]*[|]){3}//' | grep '/.*/' | LC_ALL=C sort)"
}
syslog_is() { check "syslog: ${*:-nothing}" "$( (($#)) && printf '%s\n' "$@")" "$(cat "$T/syslog" 2>/dev/null)"; }

# bg <argv0> <command>...: the command in the background under that name, once it has replaced the forked test script, whose
# path holds "mover" too
bg() {
    local a0
    (exec -a "$1" "${@:2}") &
    for _ in {1..100}; do
        read -r -d '' a0 <"/proc/$!/cmdline"
        [ "$a0" = "$1" ] && return
        sleep 0.05
    done
    echo "bg: $1 did not start" >&2
    exit 2
}

log() { sed -E 's/^[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3} //' "$MOVER_LOG"; }
log_has() { check "log has: $1" 1 "$(log | grep -cF -- "$1" | sed 's/^[1-9][0-9]*$/1/')"; }
log_lacks() { check "log lacks: $1" 0 "$(log | grep -cF -- "$1")"; }
# plan_log_has / plan_log_lacks <text>: the log of planned's share loop and planner, which run_moves starts over
plan_log_has() { check "the planning log has: $1" 1 "$(grep -cF -- "$1" "$T/plan.log" | sed 's/^[1-9][0-9]*$/1/')"; }
plan_log_lacks() { check "the planning log lacks: $1" 0 "$(grep -cF -- "$1" "$T/plan.log")"; }
# plan_dlog_has / plan_dlog_lacks <text>: the debug log of planned's share loop and planner
plan_dlog_has() { check "the planning debug log has: $1" 1 "$(grep -cF -- "$1" "$T/plan.dlog" | sed 's/^[1-9][0-9]*$/1/')"; }
plan_dlog_lacks() { check "the planning debug log lacks: $1" 0 "$(grep -cF -- "$1" "$T/plan.dlog")"; }
log_count() { check "log has $1 lines with: $2" "$1" "$(log | grep -cF -- "$2")"; }
dlog_has() { check "debug log has: $1" 1 "$(grep -cF -- "$1" "$MOVER_DEBUG_LOG" | sed 's/^[1-9][0-9]*$/1/')"; }
dlog_lacks() { check "debug log lacks: $1" 0 "$(grep -cF -- "$1" "$MOVER_DEBUG_LOG")"; }

finish() {
    echo "# $(basename "$0"): $((CHECKS - FAILS)) of $CHECKS checks passed"
    [ "$FAILS" = 0 ]
}
