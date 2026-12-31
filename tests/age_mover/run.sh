#!/bin/bash
# Runs every test_*.sh with debug logging off, then on; AGE_MOVER_PASSES=0 (off) or 2 (on) runs that pass alone. Without
# AGE_MOVER_TEST=1 it starts a container first: the tests delete folders under /mnt, so set it only inside a throwaway container.
HERE=$(cd "$(dirname "$0")" && pwd)
if [ "${AGE_MOVER_TEST:-}" != 1 ]; then
    # no --init: the tests are written for a PID 1 that reaps no orphan
    # sleep's limit ends a container run.sh did not stop (run.sh killed, or interrupted inside docker run); --rm removes it
    c=
    trap '[ -z "$c" ] || docker kill "$c" >/dev/null' EXIT
    # Docker's official image from AWS, which refuses GitHub's shared runners at times, as Docker Hub does; then from Google
    for image in ${AGE_MOVER_IMAGE:-public.ecr.aws/docker/library/debian:bookworm-slim mirror.gcr.io/library/debian:bookworm-slim}; do
        c=$(docker run -d --rm -v "$(cd "$HERE/../.." && pwd):/src:ro" "$image" sleep 7200) && break
    done || exit 2
    docker exec -e AGE_MOVER_TEST=1 -e AGE_MOVER_FILE_LIMIT -e AGE_MOVER_PASSES "$c" bash /src/tests/age_mover/run.sh
    exit
fi
# packages go in only inside a container: AGE_MOVER_TEST=1 on a host must not change its packages
[ -e /.dockerenv ] || { echo "run.sh: AGE_MOVER_TEST=1 is set outside a container" >&2; exit 2; }
for c in rsync fuser pgrep gawk runuser useradd xmllint setfattr locale-gen php; do
    command -v "$c" >/dev/null && continue
    apt-get update -qq && apt-get install -y -qq --no-install-recommends rsync gawk psmisc procps util-linux passwd libxml2-utils attr locales \
        php-cli >/dev/null || exit 2
    break
done
# test_install.sh and test_dataset_stops.sh write their own /usr/bin/php: the real one runs as MT_PHP, by its own name
MT_PHP=$(readlink -f /etc/alternatives/php)
if [ ! -x "$MT_PHP" ] || ! rm -f /usr/bin/php; then
    echo "run.sh: no php-cli at /etc/alternatives/php, or /usr/bin/php cannot go" >&2
    exit 2
fi
export MT_PHP
# test_age.sh sorts in a locale that sorts without regard to case
locale -a | grep -qx en_US.utf8 || { sed -i 's/^# *\(en_US.UTF-8 UTF-8\)/\1/' /etc/locale.gen && locale-gen >/dev/null; } || exit 2
# Unraid's awk is gawk; Debian's default mawk would test other awk behaviour
awk --version 2>/dev/null | grep -q '^GNU Awk' || { echo "awk is not GNU awk" >&2; exit 2; }
# a test file still running after LIMIT seconds ends the run, after every process and the file's open files are printed,
# so a hang shows what it waited on; the files after it would run with what it left in place
LIMIT=${AGE_MOVER_FILE_LIMIT:-225}
[[ $LIMIT =~ ^[1-9][0-9]*$ ]] || { echo "run.sh: AGE_MOVER_FILE_LIMIT is not a whole number of seconds: $LIMIT" >&2; exit 2; }
PASSES=${AGE_MOVER_PASSES:-0 2}
case $PASSES in 0 | 2 | '0 2') ;; *) echo "run.sh: AGE_MOVER_PASSES is not 0 or 2: $PASSES" >&2; exit 2 ;; esac
# tagged <tag>: the pids of the processes whose environment holds the tag, which setsid and a new parent keep; another
# user's environment is unreadable here, so its processes show only in ps
tagged() { grep -lzxF -- "AGE_MOVER_FILE_TAG=$1" /proc/[0-9]*/environ 2>/dev/null | cut -d/ -f3; }
# stopFile <test file> <tag>: the report, then KILL for the tagged processes
stopFile() {
    local q
    local -a pids
    echo "not ok - $(basename "$1"): still running after $LIMIT s; the run ends here. Every process, then each tagged one's open files:"
    # zombies whose parent is PID 1 left out: the container's PID 1 reaps none, so each finished orphan of the suite is one
    ps -eo pid,ppid,pgid,stat,wchan:24,etime,args --forest | awk 'NR == 1 || $2 != 1 || $4 !~ /^Z/'
    mapfile -t pids < <(tagged "$2")
    for q in "${pids[@]}"; do
        echo "--- $q: $({ tr '\0' ' ' <"/proc/$q/cmdline"; } 2>/dev/null | cut -c1-160)"
        find "/proc/$q/fd" -mindepth 1 -printf '    %f -> %l\n' 2>/dev/null
    done
    kill -KILL "${pids[@]}" 2>/dev/null
}
# runFile <test file>: the file, under LIMIT; returns its exit code
runFile() {
    local p s=$SECONDS tag="${1##*/}:$AGE_MOVER_DEBUG"
    # a command started with & ignores SIGINT and SIGQUIT: the file starts with the signals a foreground one gets
    (trap - INT QUIT && AGE_MOVER_FILE_TAG=$tag exec bash "$1") &
    p=$!
    while kill -0 "$p" 2>/dev/null; do
        if ((SECONDS - s >= LIMIT)); then
            stopFile "$1" "$tag"
            kill -KILL "$p" 2>/dev/null
            wait "$p"
            exit 1
        fi
        sleep 0.2
    done
    wait "$p"
}
rc=0
for debug in $PASSES; do
    for t in "$HERE"/test_*.sh; do
        echo "# $(basename "$t"), debug logging $([ "$debug" = 2 ] && echo on || echo off)"
        # lib.sh's $T, and /mnt: no file may find what the one before it left there, as a pool or disk that is not its own
        rm -rf /tmp/age_mover_test
        find /mnt -mindepth 1 -maxdepth 1 -exec rm -rf {} +
        AGE_MOVER_DEBUG=$debug runFile "$t" || rc=1
    done
done
exit $rc
