#!/bin/bash
# Used by age_mover, debug_mover, share_mover, with_scripts and the plg: config reads and writes, the pools, the walks past a ZFS
# .zfs, Unraid's move, the running-mover check and the stops. A key matches as the settings pages read it, spaces and a BOM aside.

# trim VAR: VAR loses its outer whitespace, the \r a CRLF line ends in too. In the C locale, so a byte that is not
# UTF-8 cannot stop the match
trim() {
    local LC_ALL=C
    [[ ${!1} =~ ^[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]] && printf -v "$1" '%s' "${BASH_REMATCH[1]}"
}

# cfg_read FILE KEY: KEY's value in FILE, without its outer quotes. The last KEY line counts, as on the settings pages.
# Prints nothing for a key not set, a value of only spaces, or a file it cannot read (cfg_state tells that apart)
cfg_read() {
    local line key val value="" bare
    [ -r "$1" ] || return 0
    # || [ -n "$line" ]: a last line without its newline counts too. Split here: IFS='=' read drops one trailing =
    while IFS= read -r line || [ -n "$line" ]; do
        key=${line%%=*}
        val=${line#"$key"} val=${val#=}
        if [ "$key" != "$2" ] && [[ $key == $'\xef\xbb\xbf'* || $key == *[[:space:]]* ]]; then
            key=${key#$'\xef\xbb\xbf'}
            trim key
        fi
        [ "$key" = "$2" ] && value=$val
    done 2>/dev/null <"$1"
    # spaces and a CRLF line's \r around the quotes go; inside them the value stays as written, as the pages read it,
    # but a \" is a quote stored escaped, as the settings pages post it (escapeQuotes) and cfg_set writes it
    trim value
    value=${value%\"}
    value=${value#\"}
    value=${value//\\\"/\"}
    # a value of only spaces reads as unset, as the unquoted reads took it
    bare=$value
    trim bare
    [ -n "$bare" ] || value=""
    echo "$value"
}

# cfg_state FILE: missing, unreadable (a failing flash), empty (no line names a setting: a crash during a write can leave
# nothing or NULs), or nothing when FILE holds settings, as cfg.php's mt_cfg_state
cfg_state() {
    local text
    # one read, NULs dropped as cfg_read's read drops them: a file already gone when it starts is missing, not empty
    if ! text=$(set -o pipefail; cat -- "$1" 2>/dev/null | tr -d '\000'); then
        if [ -e "$1" ]; then echo unreadable; else echo missing; fi
    # a name as cfg.php's MT_CFG_NAME
    elif ! LC_ALL=C grep -q "$(cfg_line '[A-Za-z0-9_]\+' '\(=\|$\)')" <<<"$text"; then
        echo empty
    fi
}

# cfg_why STATE: what an Error says of a file in that cfg_state, as cfg.php's MT_CFG_WHY
cfg_why() {
    case $1 in
    missing) echo 'does not exist' ;;
    unreadable) echo 'cannot be read' ;;
    empty) echo 'holds no settings' ;;
    esac
}

# overrideActive FILE: whether the share override FILE is turned on
overrideActive() {
    [ "$(cfg_read "$1" moverOverride)" = yes ]
}

# overrideUnusable FILE: cfg_why of a share override FILE a run leaves its share out for, which reads as off; nothing for a
# missing one, which is off
overrideUnusable() {
    local state
    state=$(cfg_state "$1")
    [ "$state" = missing ] || cfg_why "$state"
}

# cfg_line KEY [END]: the pattern, for grep and sed, of a line cfg_read takes as KEY; END, = unless given, follows the key
cfg_line() {
    printf '^\\(\xef\xbb\xbf\\)\\?[[:space:]]*%s[[:space:]]*%s' "$1" "${2-=}"
}

# cfg_has FILE KEY: whether FILE has a KEY line, blank or not
cfg_has() {
    grep -qa "$(cfg_line "$2")" "$1"
}

# Held while a plugin config file is changed (cfg_set, Defaults, the plg's edits) or applied (cfgKeys.php, cfg.php MT_CFG_LOCK)
CFG_LOCK_FILE=/var/run/ca.mover.tuning.cfg.lock

# cfg_locked CMD...: CMD in a subshell holding that lock (MT_CFG_LOCK names another); a cfg_set in CMD does not take it
# again. A lock it cannot open, or one it cannot take within 10 seconds: the reason on stderr, 1
cfg_locked() {
    local lock=${MT_CFG_LOCK:-$CFG_LOCK_FILE}
    (
        # shellcheck disable=SC2030 # only CMD, in this subshell, holds the lock
        CFG_LOCK_HELD=1
        { exec 9>>"$lock"; } 2>/dev/null || { echo "cfg_locked: the config lock $lock cannot be opened" >&2; exit 1; }
        flock -w 10 9 || { echo "cfg_locked: the config lock $lock could not be taken within 10 seconds" >&2; exit 1; }
        "$@"
    )
}

# cfg_set FILE KEY VALUE [OLD]: one KEY="VALUE" line at the end for every line cfg_read takes as KEY, by one rename under the
# config lock (a failed write changes nothing; " is stored as \"). With OLD, only while KEY reads OLD: 2 when it does not
cfg_set() {
    # shellcheck disable=SC2031 # set inside cfg_locked's subshell, where this runs again
    [ "${CFG_LOCK_HELD-}" = 1 ] || { cfg_locked cfg_set "$@"; return; }
    local tmp value=${3//\"/\\\"}
    [ $# -lt 4 ] || [ "$(cfg_read "$1" "$2")" = "$4" ] || return 2
    tmp=$(mktemp "$1.XXXXXX") || return 1
    if sed "/$(cfg_line "$2")/d" "$1" >"$tmp" && { [ -z "$(tail -c 1 "$tmp")" ] || echo; } >>"$tmp" &&
        echo "$2=\"$value\"" >>"$tmp" && chmod --reference="$1" "$tmp" && mv -f "$tmp" "$1"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}

# the pools Unraid configures, one <name>.cfg each
POOLCFG_DIR=/boot/config/pools

# poolNames: prints the name of each pool Unraid configures, one a line; nothing when there is none
poolNames() {
    local f
    for f in "$POOLCFG_DIR"/*.cfg; do
        [ -e "$f" ] || continue
        f=${f##*/}
        printf '%s\n' "${f%.cfg}"
    done
}

# storageGone STORE: true when STORE is a pool removed from the server: no folder under /mnt and no pool settings, which a
# pool that failed to mount keeps
storageGone() { [ "$1" != user0 ] && [ ! -d "/mnt/$1" ] && ! poolNames | grep -qxF -- "$1"; }

# notMounted STORE...: prints the first STORE, a pool or user0 for the array, that is not mounted; none is no storage.
# Unraid leaves no folder under /mnt for it, or one in RAM: a file moved there is lost at the next reboot
notMounted() {
    local s
    for s; do
        [ "$s" = none ] || mountpoint -q "/mnt/$s" || { printf '%s\n' "$s"; return 0; }
    done
    return 1
}

# zfsSnapdirPrunes ARRAY ROOT...: ARRAY gets find's words that skip the .zfs of each ZFS dataset mounted at or under a ROOT,
# where snapdir=visible shows the snapshots a walk would mount. They go after find's options; the walk needs an action
zfsSnapdirPrunes() {
    local -n words=$1
    local mounts fstype mp c root pat
    local -a seen
    shift
    words=()
    if ! mounts=$(findmnt -rn -o FSTYPE,TARGET 2>/dev/null); then
        [ -n "${SNAPDIR_WARNED:-}" ] || mvlogger "Warning: findmnt cannot list the mounts, so a walk may go into a ZFS dataset's .zfs and mount each snapshot snapdir=visible shows there"
        SNAPDIR_WARNED=1
        return 0
    fi
    while read -r fstype mp; do
        # -r writes a space as \x20 and a \ as \x5c. A snapshot mounted inside a .zfs is skipped with it
        printf -v mp '%b' "$mp"
        [ "$fstype" = zfs ] && [[ "$mp" != */.zfs/* ]] || continue
        # /mnt/user0 shows the array disks' folders
        seen=("$mp")
        [[ "$mp" =~ ^/mnt/disk[0-9]+(/.*)?$ ]] && seen+=("/mnt/user0${BASH_REMATCH[1]}")
        for c in "${seen[@]}"; do
            for root in "$@"; do
                [ "$c" = "$root" ] || [[ "$c" == "$root"/* ]] || continue
                # -path takes a glob: the mountpoint's own \ * ? [ are escaped
                pat=${c//\\/\\\\}
                pat=${pat//\*/\\*}
                pat=${pat//\?/\\?}
                words+=(-path "${pat//\[/\\[}/.zfs" -prune -o)
                break
            done
        done
    done <<<"$mounts"
}

# duExcludes ARRAY PRUNES: ARRAY gets du's --exclude for each .zfs the zfsSnapdirPrunes words in array PRUNES skip, and for
# what is under it: du starts below a .zfs when a skip-list line names a path inside one
duExcludes() {
    local -n out=$1 from=$2
    local i
    out=()
    for ((i = 0; i + 1 < ${#from[@]}; i++)); do
        [ "${from[i]}" != -path ] || out+=("--exclude=${from[i + 1]}" "--exclude=${from[i + 1]}/*")
    done
}

# walkDeepFirst ARRAY [-d|-f] ROOT...: find -depth under the ROOTs (-d: folders alone; -f: files, symbolic links, folders).
# With zfsSnapdirPrunes words in ARRAY, which -depth ignores: the rest, then the folders deepest first. Status: the last failure's
walkDeepFirst() {
    local -n skip=$1
    local - rc=0 sel=() other=(! -type d)
    set -o pipefail
    shift
    case $1 in
    -d) sel=(-type d); other=(); shift ;;
    -f) sel=(-type "f,l,d"); other=(-type "f,l"); shift ;;
    esac
    if [ ${#skip[@]} -eq 0 ]; then
        find "$@" -depth "${sel[@]}"
        return
    fi
    [ ${#other[@]} -eq 0 ] || find "$@" "${skip[@]}" "${other[@]}" -print || rc=$?
    # a folder's name starts each of its entries' names: the reverse sort puts it after them
    find "$@" "${skip[@]}" -type d -print | LC_ALL=C sort -r || rc=$?
    return "$rc"
}

# Unraid's move: Unraid 6.12 has it in /usr/local/bin, older versions in /usr/local/sbin
for UNRAID_MOVE in /usr/libexec/unraid/move /usr/local/bin/move /usr/local/sbin/move; do [ ! -e "$UNRAID_MOVE" ] || break; done

# moveEntry PATH ROOT...: hands Unraid's move (MOVE_CMD) PATH, or all the names under the ROOTs of its hardlinked file in one
# call, as move links only those it gets together. names (declare -A) and snap (zfsSnapdirPrunes) are the caller's
# shellcheck disable=SC2004 # names is associative
moveEntry() {
    local path=$1 key
    shift
    if ! key=$(LC_ALL=C stat -c '%d:%i:%h' -- "$path" 2>&1); then
        case $key in
        # gone since the walk read it, as a name that went with another of its file
        *": No such file or directory" | *": Not a directory") return 0 ;;
        esac
        # any other error is move's to report
        key=0
    fi
    # a folder's count is of its subfolders
    if [ "${key##*:}" -gt 1 ] && { [ -L "$path" ] || [ ! -d "$path" ]; }; then
        # not listed yet, or a link was made or removed since
        [ -n "${names[$key]+set}" ] || listHardlinks "$@"
        # its file has had its turn
        [ -n "${names[$key]}" ] || return 0
        path=${names[$key]%$'\n'}
        names[$key]=""
    fi
    printf '%s\n' "$path" | "${MOVE_CMD[@]}"
}

# for moveEntry: names gets the names of each hardlinked file under the ROOTs, a line each, by its device:inode:link count
# shellcheck disable=SC2154 # snap is the caller's
listHardlinks() {
    local entry
    names=()
    while IFS= read -r -d '' entry; do
        names[${entry%%/*}]+=/${entry#*/}$'\n'
    done < <(find "$@" "${snap[@]}" ! -type d -links +1 -printf '%D:%i:%n%p\0' 2>/dev/null)
}

# true while pid $1 is a mover: one of its arguments names one ("mover" alone is also inside every ca.mover.tuning path)
isMoverPid() { grep -qszE '^(.*/)?(age_|share_)?mover(\.old)?$' "/proc/$1/cmdline"; }

# true while process $1 runs. kill -0 also finds a zombie, one that has ended and that its parent has yet to reap: it has
# no command line. mover.php reaps the run it waits for only once nothing holds that run's output any more
livePid() { local arg=""; { read -rd '' arg <"/proc/$1/cmdline"; } 2>/dev/null; [ -n "$arg" ]; }

# a run's pid, also Unraid's own mover's
PIDFILE=/var/run/mover.pid

# the pid PIDFILE names: its first line's digits
moverPid() { head -n 1 "$PIDFILE" 2>/dev/null | tr -cd '0-9'; }

# true while the run whose pid PIDFILE holds still runs
moverRunning() { isMoverPid "$(moverPid)"; }

# with_scripts' pid, from before its first step to after its after script: between its steps PIDFILE is free, which
# Unraid's mover needs, as it refuses a PIDFILE naming any mover
SCRIPTS_PIDFILE=/var/run/mover.with_scripts.pid

# the soft stop: a Mover Tuning run reads it between its steps, with_scripts before each move
# shellcheck disable=SC2034 # read by age_mover, debug_mover and with_scripts
SOFTSTOPFILE="/var/run/moversoft.stop"
# the Pause button: the run it names holds while it exists
PAUSEFILE="/var/run/mover.pause"

# the cache watchdog's state, one file a pool (age_mover's watchdog_set), which Mover.tuning.page reads too
# shellcheck disable=SC2034 # read by age_mover and debug_mover
WATCHDOGSTAMP="/var/run/mover.watchdog"
# the cache watchdog starts no run before this file's time, which Mover.tuning.page reads too
WATCHDOGFROM="/var/run/mover.watchdog_from"

# after a stop: the watchdog starts no run for the next hour
watchdog_hold() { touch -d '1 hour' "$WATCHDOGFROM"; }

# prints the pid of the with_scripts that holds the moves, unless that is this process's parent; false otherwise
scriptsHolder() {
    local pid
    pid=$(head -n 1 "$SCRIPTS_PIDFILE" 2>/dev/null | tr -cd '0-9')
    [ -n "$pid" ] && [ "$pid" != "$PPID" ] && grep -qszE '(^|/)with_scripts$' "/proc/$pid/cmdline" && echo "$pid"
}

# true while a with_scripts that is not this process's parent holds the moves
heldByScripts() { scriptsHolder >/dev/null; }

# takeFor FILE: FILE names this process, unless a mover's pid is in PIDFILE or another with_scripts holds the moves:
# false then. The lock makes the check and the write one step: of two starting at once, the second waits, then sees
# the first
takeFor() {
    local fd="" rc=1 holder
    # a lock or a write /var/run refuses says so on stderr, and the run goes on as it did before the lock
    exec {fd}>>"$PIDFILE.lock" && flock "$fd"
    # the with_scripts whose COMMAND this runs under (MT_SCRIPTS_PID: share_mover's own forgetrecord) holds them for it
    if ! moverRunning && { ! holder=$(scriptsHolder) || [ "$holder" = "${MT_SCRIPTS_PID-}" ]; }; then
        rc=0 && echo $$ >"$1"
    fi
    [ -z "$fd" ] || exec {fd}>&-
    return "$rc"
}

takePidFile() { takeFor "$PIDFILE"; }
# dropStalePid PID: removes PIDFILE while it still names PID, no live mover, as Unraid's own stop does; under takeFor's
# lock, nothing without it. Unraid's mover writes without that lock: so the compare, and an empty file waits out a write
dropStalePid() {
    local fd=""
    [ -n "$1" ] || [ ! -e "$PIDFILE" ] || sleep 1
    exec {fd}>>"$PIDFILE.lock" && flock "$fd" && [ "$(moverPid)" = "$1" ] && ! isMoverPid "$1" && rm -f "$PIDFILE"
    [ -z "$fd" ] || exec {fd}>&-
}
takeScriptsHold() { takeFor "$SCRIPTS_PIDFILE"; }
dropScriptsHold() { [ "$(cat "$SCRIPTS_PIDFILE" 2>/dev/null)" != "$$" ] || rm -f "$SCRIPTS_PIDFILE"; }

# killtree PID: TERM to PID and every process below it, the lowest first. Each is held until all have theirs: one left running
# goes on as its child ends, or starts one that gets none
killtree() (
    # a subshell, whose end lets them go: a Ctrl-C, a KILL of the caller or a fork that fails must leave none held. No
    # locals, as a failed fork drops them before the trap
    level=("$1") tree=()
    trap '' HUP INT TERM
    trap 'kill -CONT "${tree[@]}" 2>/dev/null' EXIT
    while [ ${#level[@]} -gt 0 ]; do
        tree=("${level[@]}" "${tree[@]}")
        kill -STOP "${level[@]}" 2>/dev/null
        # but for the caller: a before script can run the stop
        mapfile -t level < <(IFS=, && pgrep --ns "$BASHPID" -P "${level[*]}" | grep -vxF $$)
    done
    kill -TERM "${tree[@]}" 2>/dev/null
    # before the trap lets them go: with a pause left holdMoves would hold them again
    rm -f "$PAUSEFILE"
)

# putTrapsBack TRAPS: the HUP, INT and TERM traps `trap -p` printed, each set straight over the one in place, so no stop
# finds none
putTrapsBack() {
    local s
    eval "$1"
    for s in HUP INT TERM; do [[ $'\n'$1$'\n' == *" SIG$s"$'\n'* ]] || trap - "$s"; done
}

# liveNames PS-ARG...: the names of the processes ps selects, but for zombies, which a PID 1 that reaps no orphan keeps; false for none
liveNames() { ps -o stat=,comm= "$@" | awk '!/^Z/ { print $2; live = 1 } END { exit !live }'; }

# runStoppable CMD [ARG...]: CMD in its own session, ended with what it started (killtree) by a HUP, INT or TERM, which
# STOPPED then names; one already there starts no CMD. STEP_RC is CMD's result, STEP_LEFT set if they outlived a minute
# shellcheck disable=SC2034 # STOPPED, STEP_RC and STEP_LEFT are the caller's
runStoppable() {
    local pid="" own sid left=60 names traps
    traps=$(trap -p HUP INT TERM)
    trap 'STOPPED=HUP; [ -z "$pid" ] || killtree "$pid"' HUP
    trap 'STOPPED=INT; [ -z "$pid" ] || killtree "$pid"' INT
    trap 'STOPPED=TERM; [ -z "$pid" ] || killtree "$pid"' TERM
    STEP_LEFT=""
    # a stop the caller's own trap noted: STEP_RC as if it had ended CMD
    if [ -n "${STOPPED-}" ]; then
        STEP_RC=$((128 + $(kill -l "$STOPPED")))
        putTrapsBack "$traps"
        return
    fi
    setsid -- "$@" &
    pid=$!
    # a stop as CMD started found no pid yet
    [ -z "$STOPPED" ] || killtree "$pid"
    wait "$pid"
    STEP_RC=$?
    if [ -n "$STOPPED" ]; then
        # a stop's trap cuts a wait short: wait out CMD, then ask bash for its own result
        while kill -0 "$pid" 2>/dev/null; do wait "$pid"; done
        wait "$pid"
        own=$?
        # -1: bash lost the result of a CMD that ended as the signal came; the first wait's stays
        [ "$own" -lt 0 ] || STEP_RC=$own
    fi
    # CMD's pid is free again: a stop from here is only noted
    sid=$pid pid=""
    # a stop, CMD's alone too (137, 143): what CMD started can outlive it, as a TERM trap cleaning up
    if [ -n "$STOPPED" ] || [ "$STEP_RC" = 137 ] || [ "$STEP_RC" = 143 ]; then
        while names=$(liveNames -s "$sid"); do
            # Unraid's move ends once the file it has in hand is done, however large
            grep -qx move <<<"$names" || [ $((left -= 1)) -ge 0 ] || { STEP_LEFT=1; break; }
            sleep 1
        done
    fi
    putTrapsBack "$traps"
}
