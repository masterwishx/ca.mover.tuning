#!/bin/bash
# shellcheck disable=SC1091,SC2016 # cfg.sh is the plugin's own; the $ in PHP code and in the cases' config text is literal
# Apply on the settings pages: Unraid's update.php save (7.4.1, tests/pages/update.sh) with the shipped cfgKeys.php as its
# #include, checked by the file it writes. Needs php, and flock for cfg_set.
cd "$(dirname "$0")/../.." || exit 2
PLUGIN=$(pwd -P)/source/ca.mover.tuning/usr/local/emhttp/plugins/ca.mover.tuning
command -v php >/dev/null || { echo "test_apply_keys.sh: php is missing" >&2; exit 2; }
. "$PLUGIN/cfg.sh" || exit 2
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
# cfg.sh's and cfg.php's config lock, in the test folder
export MT_CFG_LOCK=$T/cfg.lock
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
# the system's logger: records the plugin's syslog lines
mkdir "$T/bin" || exit 2
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/syslog"\n' "$T" >"$T/bin/logger" && chmod +x "$T/bin/logger" || exit 2
# update.php's docroot: the shipped cfgKeys.php, cfg.php with $T/c.cfg as the plugin's saved config, and Unraid's notify
# script, one line per notification
DOCROOT=$(cd "$T" && pwd -P)/emhttp
mkdir -p "$DOCROOT/plugins/ca.mover.tuning" "$DOCROOT/webGui/scripts" || exit 2
cp "$PLUGIN/cfgKeys.php" "$DOCROOT/plugins/ca.mover.tuning/" || exit 2
sed -e "s#'/boot/config/plugins/ca.mover.tuning/ca.mover.tuning.cfg'#'$T/c.cfg'#" \
    -e "s#'/usr/local/emhttp/plugins/ca.mover.tuning/default.cfg'#'$PLUGIN/default.cfg'#" "$PLUGIN/cfg.php" \
    >"$DOCROOT/plugins/ca.mover.tuning/cfg.php" || exit 2
[ "$(grep -cF -e "'$T/c.cfg'" -e "'$PLUGIN/default.cfg'" "$DOCROOT/plugins/ca.mover.tuning/cfg.php")" = 2 ] ||
    { echo "test_apply_keys.sh: cfg.php's config paths were not found" >&2; exit 2; }
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/notified"\n' "$T" >"$DOCROOT/webGui/scripts/notify" &&
    chmod +x "$DOCROOT/webGui/scripts/notify" || exit 2
# apply [KEY VALUE]...: one Apply of a settings form on $T/c.cfg, posting those keys
apply() {
    PATH="$T/bin:$PATH" bash tests/pages/update.sh "$DOCROOT" "$T/c.cfg" "$@" 2>>"$T/stderr"
}
# page_value KEY: what the settings page shows for KEY after the Apply
page_value() {
    php -r 'require $argv[1]; echo mt_cfg_file($argv[2])[$argv[3]] ?? "(unset)";' "$PLUGIN/cfg.php" "$T/c.cfg" "$1"
}
# Unraid's escapeQuotes (HeadInlineJS.php:309) and the plugin's mtEscapeQuotes: what the form posts for a typed text value
posted() {
    printf '%s' "${1//\"/\\\"}"
}

printf 'a=yes\nb="x"\nc="a\\"b"\n' >"$T/c.cfg"
apply b y
result 'a key the form does not post keeps the value age_mover reads' "$(cat "$T/c.cfg")" "$(printf 'a="yes"\nb="y"\nc="a\\"b"')"

printf 'a="1"\nk="a"b"\n[x\n#note\n\nb="2"\n' >"$T/c.cfg"
apply b 3
result "a file PHP's ini parser refuses keeps every setting, and only the settings" "$(cat "$T/c.cfg")" \
    "$(printf 'a="1"\nk="a\\"b"\nb="3"')"
printf 'a="1"\nx-y="2"\n' >"$T/c.cfg"
apply a 4
result "a line PHP's ini parser reads but no setting has that name is dropped" "$(cat "$T/c.cfg")" 'a="4"'

# a hand edit age_mover reads oddly: the Apply keeps age_mover's reading of it, as it does for every key not posted
printf 'a="1"\nv="yes" ; note\nk="yes"\nk\n' >"$T/c.cfg"
apply a 5
result 'a note after the closing quote: age_mover reads the same after the Apply' "$(cfg_read "$T/c.cfg" v)" 'yes" ; note'
result 'a later line with no =: age_mover still reads it as unset' "$(cfg_read "$T/c.cfg" k)" ''
result 'hand edits age_mover reads oddly: the file written' "$(cat "$T/c.cfg")" "$(printf 'a="5"\nv="yes\\" ; note"\nk=""')"

printf 's="x"\n' >"$T/c.cfg"
apply s "$(posted 'a"b')"
result 'a quote typed on the page: the page shows it' "$(page_value s)" 'a"b'
apply s "$(posted "$(page_value s)")"
result 'a quote typed on the page: one Apply later, still one quote' "$(cat "$T/c.cfg")" 's="a\"b"'
result 'a quote typed on the page: age_mover reads what was typed' "$(cfg_read "$T/c.cfg" s)" 'a"b'
cp "$T/c.cfg" "$T/applied.cfg"
printf 's="x"\n' >"$T/c.cfg"
cfg_set "$T/c.cfg" s 'a"b'
result 'cfg_set stores a quote as an Apply does' "$(cat "$T/c.cfg")" "$(cat "$T/applied.cfg")"

# a page loaded before a run, Applied after the run reset its Run once: #loaded[KEY] is what the page showed
printf 'rebalanceShares="no"\nage="yes"\n' >"$T/c.cfg"
apply rebalanceShares run-once '#loaded[rebalanceShares]' run-once age no
result 'a Run once a run has reset, posted as the page showed it: the reset stays' "$(cat "$T/c.cfg")" \
    "$(printf 'rebalanceShares="no"\nage="no"')"
printf 'rebalanceShares="no"\n' >"$T/c.cfg"
apply rebalanceShares yes '#loaded[rebalanceShares]' run-once
result 'a Run once a run has reset, changed on the page: the change is saved' "$(cat "$T/c.cfg")" 'rebalanceShares="yes"'
apply rebalanceShares run-once '#loaded[rebalanceShares]' no
result 'Run once chosen on a page that showed No: saved' "$(cat "$T/c.cfg")" 'rebalanceShares="run-once"'
apply rebalanceShares run-once '#loaded[rebalanceShares]' run-once
result 'Run once posted as shown, still Run once in the file: kept' "$(cat "$T/c.cfg")" 'rebalanceShares="run-once"'
printf 'rebalanceShares="no"\n' >"$T/c.cfg"
apply rebalanceShares run-once '#loaded' run-once
result 'a #loaded that is no list: the posted value is saved' "$(cat "$T/c.cfg")" 'rebalanceShares="run-once"'
printf 'a="1"\n' >"$T/c.cfg"
apply x-y 2 '#loaded[x-y]' 2
result 'a #loaded name that is no setting name: the posted value is saved' "$(cat "$T/c.cfg")" "$(printf 'a="1"\nx-y="2"')"
# a new config, which the plg writes without the Run once settings: the page shows default.cfg's No
printf 'a="1"\n' >"$T/c.cfg"
apply rebalanceShares no '#loaded[rebalanceShares]' no
result 'a #loaded setting the file does not have: the posted value is saved' "$(cat "$T/c.cfg")" \
    "$(printf 'a="1"\nrebalanceShares="no"')"
# the settings age_mover resets after a run (RUN_ONCE_READ) against the page's #loaded inputs, each with its select's value
RESET=$(grep -oE 'RUN_ONCE_READ\+="\$[A-Za-z_]+\|[A-Za-z]+"' "$PLUGIN/age_mover" | sed 's/.*|//; s/"$//' | sort | tr '\n' ' ')
LOADED=$(grep -oE "name='#loaded\[[A-Za-z]+\]' value='<\?=htmlspecialchars\(\\\$cfg\['[A-Za-z]+'\]" "$PLUGIN/Mover.tuning.page" |
    sed -E "s/^name='#loaded\[([A-Za-z]+)\].*\['([A-Za-z]+)'\]$/\1 \2/" | awk '$1 == $2 { print $1 }' | sort | tr '\n' ' ')
result 'each setting a run resets has a #loaded input on the page, with its value' "$LOADED" "$RESET"
result 'the settings a run resets were found' "$RESET" 'rebalanceShares removeStaleCopies resynchronizeCache '

# the settings page shows default.cfg's settings when the saved file holds none, so Apply saves them, the marker that the
# plg's override migration ran included
DEFAULTS=$(sed 's/^moverDisabled=.*/moverDisabled="yes"/' "$PLUGIN/default.cfg")
# shape <case>: $T/c.cfg as the case has it
shape() {
    rm -f "$T/c.cfg"
    case $1 in
    *empty*) : >"$T/c.cfg" ;;
    *NUL*) head -c 4096 /dev/zero >"$T/c.cfg" ;;
    esac
}
for c in 'no settings file yet' 'an empty settings file' 'a settings file of NUL bytes'; do
    shape "$c"
    apply moverDisabled yes
    result "$c: default.cfg's settings, the posted one over them" "$(cat "$T/c.cfg")" "$DEFAULTS"
    result "$c: the override migration's marker" "$(cfg_read "$T/c.cfg" migratedOverrideNo)" yes
    # a page loaded while the file still held Run once
    shape "$c"
    apply rebalanceShares run-once '#loaded[rebalanceShares]' run-once
    result "$c: a Run once posted unchanged is saved, as the file has no value of its own" \
        "$(cfg_read "$T/c.cfg" rebalanceShares)" run-once
done
: >"$T/o.cfg"
PATH="$T/bin:$PATH" bash tests/pages/update.sh "$DOCROOT" "$T/o.cfg" a 1 2>>"$T/stderr"
result "an empty share override: only the posted settings, as default.cfg's are not the override's" "$(cat "$T/o.cfg")" 'a="1"'

# root reads a file whatever its mode, so this check needs a user without that
if [ "$(id -u)" != 0 ]; then
    printf 'a="1"\nb="2"\n' >"$T/c.cfg" && chmod 000 "$T/c.cfg"
    apply a 9
    chmod 644 "$T/c.cfg"
    result 'a settings file that cannot be read is not rewritten' "$(cat "$T/c.cfg")" "$(printf 'a="1"\nb="2"')"
    result 'a settings file that cannot be read: the syslog line' "$(cat "$T/syslog" 2>/dev/null)" \
        "-t move Error: $T/c.cfg cannot be read, so the settings were not saved."
    result 'a settings file that cannot be read: the notification' "$(cat "$T/notified" 2>/dev/null)" \
        "-s Mover Tuning Notification -d Error: $T/c.cfg cannot be read, so the settings were not saved. -i warning -l /Settings/Scheduler"
fi
result 'cfgKeys.php and cfg.php raised no PHP warning' "$(grep -E 'cfg(Keys)?\.php' "$T/stderr")" ''
result 'cfgKeys.php starts at <? (php-fpm prints anything before it)' "$(head -c 2 "$PLUGIN/cfgKeys.php")" '<?'
FORMS=$(grep -c 'action="/update.php"' "$PLUGIN"/*.page | awk -F: '{n += $2} END {print n}')
INCLUDES=$(grep -c 'name="#include" value="plugins/ca.mover.tuning/cfgKeys.php"' "$PLUGIN"/*.page | awk -F: '{n += $2} END {print n}')
result 'every settings form posts cfgKeys.php as its #include' "$INCLUDES of $FORMS" "$FORMS of $FORMS"
result 'the settings forms were found' "$([ "$FORMS" -gt 0 ] && echo found)" found
echo "# test_apply_keys.sh: $((CHECKS - FAILS)) of $CHECKS checks passed"
[ "$FAILS" = 0 ]
