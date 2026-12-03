#!/bin/bash
# shellcheck disable=SC2016 # the $ in PHP code and in the stand-ins' text is literal
# mover.php and the settings pages' helpers on a plugin config that cannot be read, is missing or holds no settings; stand-ins record what
# mover.php starts and logs. A link to /proc/self/mem is a config on a failing flash drive: it opens, its read fails (EIO)
cd "$(dirname "$0")/../.." || exit 2
PLUGIN=source/ca.mover.tuning/usr/local/emhttp/plugins/ca.mover.tuning
command -v php >/dev/null || { echo "test_unreadable_cfg.sh: php is missing" >&2; exit 2; }
[ -e /proc/self/mem ] || { echo "test_unreadable_cfg.sh: needs Linux's /proc/self/mem" >&2; exit 2; }
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
CHECKS=0 FAILS=0
result() {
    CHECKS=$((CHECKS + 1))
    if [ "$2" = "$3" ]; then
        echo "ok - $1"
    else
        FAILS=$((FAILS + 1))
        echo "not ok - $1: got [$2], wanted [$3]"
    fi
}
R=$T/root
P=$R/usr/local/emhttp/plugins/ca.mover.tuning
CFG=$R/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg
O=${CFG%/*}/shareOverrideConfig
mkdir -p "$P" "$R/usr/local/emhttp/plugins/dynamix/include" "$R/usr/local/emhttp/webGui/scripts" "$R/usr/local/sbin" \
    "$R/var/local/emhttp" "$R/var/run" "$O" "$R/boot/config/shares" "$T/bin" || exit 2
: >"$R/usr/local/emhttp/plugins/dynamix/include/Wrappers.php"
# relocated: the paths in a file, or in a page's code, under $R
relocated() { sed "s#/usr/local/#$R/usr/local/#g; s#/boot/#$R/boot/#g; s#/var/#$R/var/#g" "$@"; }
for f in mover.php cfg.php perShareMover.php logFiles.php cronSchedule.php updateCron.php; do
    relocated "$PLUGIN/$f" >"$P/$f" || exit 2
done
cp "$PLUGIN/default.cfg" "$P/default.cfg" || exit 2
# var <lines>...: var.ini as emhttp writes it, Unraid 7.4.1
var() { printf '%s\n' 'version="7.4.1"' 'md_write_method="0"' "$@" >"$R/var/local/emhttp/var.ini"; }
var
: >"$R/boot/config/shares/sh.cfg"
for s in "$P/age_mover" "$P/with_scripts" "$P/share_mover" "$R/usr/local/sbin/mover" "$R/usr/local/sbin/mdcmd"; do
    printf '#!/bin/bash\necho "%s $*" >>%q\n' "${s##*/}" "$T/ran" >"$s" && chmod +x "$s" || exit 2
done
# Unraid's notify script: one line per notification
printf '#!/bin/bash\necho "$*" >>%q\n' "$T/notified" >"$R/usr/local/emhttp/webGui/scripts/notify" &&
    chmod +x "$R/usr/local/emhttp/webGui/scripts/notify" || exit 2
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/syslog"\n' "$T" >"$T/bin/logger"
# ionice's options go, the command after them runs
printf '#!/bin/bash\nwhile [ $# -gt 0 ] && [ "$1" != nice ]; do shift; done\nexec "$@"\n' >"$T/bin/ionice"
chmod +x "$T/bin/logger" "$T/bin/ionice" || exit 2

# mover <args>...: mover.php as cron, the mover wrapper or moveShareNow.php starts it; none: the Move Now button's POST
mover() {
    rm -f "$T/ran" "$T/syslog" "$T/notified"
    if [ $# -gt 0 ]; then
        (cd "$T" && PATH=$T/bin:$PATH MOVER_SHARE=sh php "$P/mover.php" "$@" >"$T/out" 2>&1)
    else
        (cd "$T" && PATH=$T/bin:$PATH MP=$P/mover.php php -r '$_POST["cmdStartTuneMover"] = "Move"; require getenv("MP");' \
            >"$T/out" 2>&1)
    fi
    RC=$?
}
ran() { cat "$T/ran" 2>/dev/null; }
logged() { cat "$T/syslog" 2>/dev/null; }

cp "$P/default.cfg" "$CFG"
for m in 'crond start' 'watchdog start' 'bash start' '' 'force start' share; do
    # shellcheck disable=SC2086 # the words are the arguments
    mover $m
    case $m in
    'force start') want="with_scripts $R/usr/local/sbin/mover start" ;;
    share) want="with_scripts $P/share_mover sh" ;;
    *) want='age_mover start' ;;
    esac
    result "a readable config, mover.php ${m:-(Move Now button)}: started" "$(ran)" "$want"
    result "a readable config, mover.php ${m:-(Move Now button)}: exit status" "$RC" 0
done
mover crond start
result 'a readable config, a scheduled run logs that it starts' "$(logged | grep -c 'Starting Mover Tuning')" 1
mover bash stop
result 'a readable config, stop: the stop reaches the mover' "$(ran)" 'age_mover stop'
result 'a readable config, stop: it logs only the command, not that a run starts' "$(logged)" \
    "-t move ionice -c 2 -n 0 nice -n 0 $P/age_mover stop"
mover bash reset
result 'a readable config, reset: it reaches the mover' "$(ran)" 'age_mover reset'
result 'a readable config, reset: it logs only the command' "$(logged)" "-t move ionice -c 2 -n 0 nice -n 0 $P/age_mover reset"
sed 's/^movenow=.*/movenow="no"/' "$P/default.cfg" >"$CFG"
mover
result "a readable config, Move Now that runs Unraid's mover: it logs only the command, not that Mover Tuning starts" \
    "$(logged)" "-t move ionice -c 2 -n 0 nice -n 0 $P/with_scripts $R/usr/local/sbin/mover start"
cp "$P/default.cfg" "$CFG"
var 'mdResync="1"'
mover crond start
result 'a readable config, a scheduled run during a parity check: the syslog lines' "$(logged)" \
    '-t move Parity Check / rebuild in progress.  Not running scheduled mover'
var

# refused <case> <why>: each way a run starts ends with the Error in syslog and a notification, whatever the settings,
# and starts nothing; a start typed in a terminal prints it, cron's would go to syslog twice
refused() {
    local m
    ERR="-t move Error: $CFG $2, so no move was started."
    for m in 'crond start' 'watchdog start' 'bash start' '' 'force start' share; do
        # shellcheck disable=SC2086 # the words are the arguments
        mover $m
        result "$1, mover.php ${m:-(Move Now button)}: nothing started" "$(ran)" ''
        result "$1, mover.php ${m:-(Move Now button)}: the syslog lines" "$(logged)" "$ERR"
        result "$1, mover.php ${m:-(Move Now button)}: the notification" "$(cat "$T/notified" 2>/dev/null)" \
            "-s Mover Tuning Notification -d Error: $CFG $2, so no move was started. -i warning -l /Settings/Scheduler"
        result "$1, mover.php ${m:-(Move Now button)}: exit status" "$RC" 1
    done
    mover crond start
    result "$1, mover.php crond start: prints nothing" "$(cat "$T/out")" ''
    mover bash start
    result "$1, mover.php bash start: the terminal reads the Error" "$(cat "$T/out")" "Error: $CFG $2, so no move was started."
}
rm "$CFG"
refused 'no config' 'does not exist'
mover bash stop
result 'no config, stop: the stop reaches the mover' "$(ran)" 'age_mover stop'
: >"$CFG"
refused 'an empty config' 'holds no settings'
head -c 4096 /dev/zero >"$CFG"
refused 'a config of NUL bytes, as a crash during a write can leave' 'holds no settings'
mover bash stop
result 'a config that holds no settings, stop: the stop reaches the mover' "$(ran)" 'age_mover stop'
rm "$CFG"

ln -s /proc/self/mem "$CFG"
refused 'a config that cannot be read' 'cannot be read'
mover bash stop
result 'a config that cannot be read, stop: the stop reaches the mover' "$(ran)" 'age_mover stop'
result 'a config that cannot be read, stop: the syslog lines' "$(logged)" "-t move ionice -c 2 -n 0 nice -n 0 $P/age_mover stop"
mover bash status
result 'a config that cannot be read, status: it reaches the mover' "$(ran)" 'age_mover status'
mover bash reset
result 'a config that cannot be read, reset: it reaches the mover' "$(ran)" 'age_mover reset'
var 'mdResync="1"'
mover crond start
result 'a config that cannot be read, a scheduled run during a parity check: the syslog lines' "$(logged)" "$ERR"
var

# updateCron.php sync, which the plg's install runs at boot: settings it cannot use leave the cron files as they are, as
# default.cfg's would remove them all
sync_crons() {
    rm -f "$T/syslog"
    (cd "$T" && PATH=$T/bin:$PATH php "$P/updateCron.php" sync >"$T/out" 2>&1)
    RC=$?
}
crons() { (cd "${CFG%/*}" && grep -H '' ./*.cron 2>&1); }
rm "$CFG" && sed -E 's/^(force|watchdog)=.*/\1="yes"/; s/^cron=.*/cron="0 4 * * *"/; s/^moverTuneCron=.*/moverTuneCron="0 3 * * *"/' \
    "$P/default.cfg" >"$CFG"
sync_crons
CRONS=$(crons)
result 'updateCron.php sync, settings with schedules: the three cron files' "$(printf '%s\n' "$CRONS" | grep -c '/usr/local/')" 3
# the last case leaves the config that cannot be read, for the pages below
for c in 'no config, as when the install could not write one:does not exist' 'an empty config:holds no settings' \
    'a config of NUL bytes:holds no settings' 'a config that cannot be read:cannot be read'; do
    rm -f "$CFG"
    case ${c%%:*} in
    *empty*) : >"$CFG" ;;
    *NUL*) head -c 4096 /dev/zero >"$CFG" ;;
    *'cannot be read') ln -s /proc/self/mem "$CFG" ;;
    esac
    sync_crons
    result "updateCron.php sync, ${c%%:*}: the cron files as they were" "$(crons)" "$CRONS"
    result "updateCron.php sync, ${c%%:*}: the syslog line" "$(logged)" \
        "-t move Error: $CFG ${c#*:}, so the cron files are left as they are."
    result "updateCron.php sync, ${c%%:*}: exit status" "$RC" 1
done

# the settings pages' notice, a path the page shows as text, and their Apply button
NOTICE='require $argv[1]; echo mt_cfg_notice(mt_cfg_file($argv[2]), $argv[2], json_decode($argv[3], true));'
# notice <file> [templates, JSON]: each state's text, all three unless given
notice() {
    php -d short_open_tag=1 -r "$NOTICE" "$PLUGIN/perShareMover.php" "$1" \
        "${2:-{\"unreadable\":\"Error: %s cannot be read.\",\"missing\":\"Error: %s does not exist.\",\"empty\":\"Error: %s holds no settings.\"\}}" 2>&1
}
LOCK='require $argv[1]; echo mt_apply_lock(mt_cfg_file($argv[2]));'
lock() { php -d short_open_tag=1 -r "$LOCK" "$PLUGIN/perShareMover.php" "$1" 2>&1; }
ln -s /proc/self/mem "$T/a<b&c.cfg"
result 'notice: a settings file that cannot be read' "$(notice "$T/a<b&c.cfg")" \
    "<p class='notice'>Error: $T/a&lt;b&amp;c.cfg cannot be read.</p>"
result 'notice: a settings file that reads' "$(notice "$P/default.cfg")" ''
result 'notice: no settings file, and no text for that' "$(notice "$T/none.cfg" '{"unreadable":"x %s","empty":"y %s"}')" ''
result 'notice: no settings file, with a text for that' "$(notice "$T/none.cfg")" \
    "<p class='notice'>Error: $T/none.cfg does not exist.</p>"
: >"$T/empty.cfg"
result 'notice: an empty settings file' "$(notice "$T/empty.cfg")" "<p class='notice'>Error: $T/empty.cfg holds no settings.</p>"
result 'notice: an empty settings file, and no text for that' "$(notice "$T/empty.cfg" '{"unreadable":"x %s","missing":"y %s"}')" ''
result "Apply: a settings file that cannot be read keeps it off, locked against Unraid's change handler" \
    "$(lock "$T/a<b&c.cfg")" " class='lock' disabled"
result 'Apply: a settings file that reads' "$(lock "$P/default.cfg")" ''
result 'Apply: no settings file' "$(lock "$T/none.cfg")" ''
result 'Apply: an empty settings file, as Apply writes its settings' "$(lock "$T/empty.cfg")" ''

# render <page> <PHP blocks of its head> <PHP before them>: the head as shipped, then the Apply buttons, paths under $R, under
# Unraid 7.4.1's error_reporting and evalContent.php handler (no error_log); stand-ins in the PHP before; no blank lines
render() {
    {
        printf '<?php if (function_exists("_") === false) { function _($s) { return $s; } } error_reporting(22517);
set_error_handler(function ($severity, $message, $file, $line) {
    if (!(error_reporting() & $severity)) {
        return true;
    }
    if ($severity & (E_ERROR | E_PARSE | E_CORE_ERROR | E_COMPILE_ERROR | E_USER_ERROR | E_RECOVERABLE_ERROR)) {
        throw new ErrorException($message, 0, $severity, $file, $line);
    }
    return false;
}); %s ?>\n' "$3"
        awk -v n="$2" '/^<\?PHP$/ { on = 1 } on { print } /^\?>$/ && on && ++ends == n { exit }' "$PLUGIN/$1" | relocated
        echo
        grep 'name="#apply"' "$PLUGIN/$1"
    } >"$T/page.php"
    php -d short_open_tag=1 "$T/page.php" 2>"$T/page.err" | grep -v '^[[:space:]]*$'
    cat "$T/page.err"
}
mover_page() { render Mover.tuning.page 1 '$var = ["shareCacheEnabled" => "yes", "shareUser" => "e"];'; }
share_page() { render Share.tuning.page 2 "\$_GET['name'] = 'sh'; \$docroot = '$R/usr/local/emhttp';"; }
APPLY=$'    <input type="submit" name="#apply" value="_(Apply)_" id=\'Apply\'>'
LOCKED=$'    <input type="submit" name="#apply" value="_(Apply)_" id=\'Apply\' class=\'lock\' disabled>'
result 'Mover.tuning.page, a config that cannot be read: the notice, and Apply off' "$(mover_page)" \
    "<p class='notice'>Error: $CFG cannot be read, so Mover Tuning moves nothing, and Apply cannot save these settings, which show the defaults.</p>"$'\n'"$LOCKED"
rm "$CFG"
result 'Mover.tuning.page, no config: the notice, and Apply on, as it writes one' "$(mover_page)" \
    "<p class='notice'>Error: $CFG does not exist, so Mover Tuning moves nothing until Apply saves these settings, which show the defaults.</p>"$'\n'"$APPLY"
result 'Share.tuning.page, no config: the notice, and Apply on' "$(share_page)" \
    "<p class='notice'>Error: $CFG does not exist, so Mover Tuning moves nothing.</p>"$'\n'"$APPLY"$'\n'"$APPLY"
ln -s /proc/self/mem "$CFG"
result 'Share.tuning.page, a config that cannot be read: the notice, and Apply on for the share override' "$(share_page)" \
    "<p class='notice'>Error: $CFG cannot be read, so Mover Tuning moves nothing.</p>"$'\n'"$APPLY"$'\n'"$APPLY"
rm "$CFG" && head -c 4096 /dev/zero >"$CFG"
result 'Mover.tuning.page, a config of NUL bytes: the notice, and Apply on, as it writes the settings' "$(mover_page)" \
    "<p class='notice'>Error: $CFG holds no settings, so Mover Tuning moves nothing until Apply saves these settings, which show the defaults.</p>"$'\n'"$APPLY"
result 'Share.tuning.page, a config of NUL bytes: the notice, and Apply on' "$(share_page)" \
    "<p class='notice'>Error: $CFG holds no settings, so Mover Tuning moves nothing.</p>"$'\n'"$APPLY"$'\n'"$APPLY"
rm "$CFG" && cp "$P/default.cfg" "$CFG"
result 'Mover.tuning.page, a config that reads: Apply alone' "$(mover_page)" "$APPLY"
result 'Share.tuning.page, a config that reads and no share override: Apply alone' "$(share_page)" "$APPLY"$'\n'"$APPLY"
ln -s /proc/self/mem "$O/sh.cfg"
result "Share.tuning.page, a share override that cannot be read: its notice, and both Apply buttons off" "$(share_page)" \
    "<p class='notice'>Error: $O/sh.cfg cannot be read, so runs that follow the plug-in filters leave this share out, and Apply cannot save these settings, which show the override as off.</p>"$'\n'"$LOCKED"$'\n'"$LOCKED"
rm "$O/sh.cfg" && : >"$O/sh.cfg"
result "Share.tuning.page, an empty share override: its notice, and Apply on" "$(share_page)" \
    "<p class='notice'>Error: $O/sh.cfg holds no settings, so runs that follow the plug-in filters leave this share out until Apply saves these settings, which show the override as off.</p>"$'\n'"$APPLY"$'\n'"$APPLY"
rm "$O/sh.cfg"

echo "# test_unreadable_cfg.sh: $((CHECKS - FAILS)) of $CHECKS checks passed"
[ "$FAILS" = 0 ]
