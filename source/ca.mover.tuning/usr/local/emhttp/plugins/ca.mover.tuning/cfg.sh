#!/bin/bash
# The plugin config's reader and writer, for age_mover, debug_mover, share_mover and the plg's install step. A key
# matches as the settings pages read it: spaces around it, and a BOM before the first one, do not count.

# trim VAR: VAR loses its outer whitespace, the \r a CRLF line ends in too. In the C locale, so a byte that is not
# UTF-8 cannot stop the match
trim() {
    local LC_ALL=C
    [[ ${!1} =~ ^[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]] && printf -v "$1" '%s' "${BASH_REMATCH[1]}"
}

# cfg_read FILE KEY: KEY's value in FILE, without its outer quotes. The last KEY line counts, as on the settings pages.
# Prints nothing for a key not set, a value of only spaces, or a file it cannot read (cfg_unreadable tells that apart)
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

# cfg_unreadable FILE: whether FILE is there but cannot be read to its end (a failing flash), as cfg.php's mt_cfg_file
# gives false
cfg_unreadable() {
    [ -e "$1" ] && ! cat -- "$1" >/dev/null 2>&1
}

# overrideActive FILE: whether the share override FILE is turned on
overrideActive() {
    [ "$(cfg_read "$1" moverOverride)" = yes ]
}

# cfg_line KEY: the pattern, for grep and sed, of a line cfg_read takes as KEY
cfg_line() {
    printf '^\\(\xef\xbb\xbf\\)\\?[[:space:]]*%s[[:space:]]*=' "$1"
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

# cfg_set FILE KEY VALUE [OLD]: one KEY="VALUE" line at the end replaces every line cfg_read takes as KEY (no piled defaults),
# put in place by one rename: no reader sees FILE without KEY, and a failed write leaves FILE as it was. A " is stored as \".
# With OLD, only while cfg_read gives KEY as OLD: 2 when it does not. Holds the config lock (cfg_locked)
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
