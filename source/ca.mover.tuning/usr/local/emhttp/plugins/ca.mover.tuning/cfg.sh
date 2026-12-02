#!/bin/bash
# The plugin config's reader and writer, sourced by age_mover, debug_mover and share_mover. A key matches as the settings
# pages read it: spaces around it, and a BOM before the first one, do not count.

# trim VAR: VAR loses its outer whitespace, the \r a CRLF line ends in too. In the C locale, so a byte that is not
# UTF-8 cannot stop the match
trim() {
    local LC_ALL=C
    [[ ${!1} =~ ^[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]] && printf -v "$1" '%s' "${BASH_REMATCH[1]}"
}

# cfg_read FILE KEY: KEY's value in FILE, without its outer quotes. The last KEY line counts, as on the settings pages.
# Prints nothing for a key not set, a value of only spaces, or a file it cannot read
cfg_read() {
    local key val value="" bare
    [ -r "$1" ] || return 0
    # || [ -n "$key" ]: a last line without its newline counts too
    while IFS='=' read -r key val || [ -n "$key" ]; do
        if [ "$key" != "$2" ] && [[ $key == $'\xef\xbb\xbf'* || $key == *[[:space:]]* ]]; then
            key=${key#$'\xef\xbb\xbf'}
            trim key
        fi
        [ "$key" = "$2" ] && value=$val
    done <"$1"
    # spaces and a CRLF line's \r around the quotes go; inside them the value stays as written, as the pages read it
    trim value
    value=${value%\"}
    value=${value#\"}
    # a value of only spaces reads as unset, as the unquoted reads took it
    bare=$value
    trim bare
    [ -n "$bare" ] || value=""
    echo "$value"
}

# cfg_set FILE KEY VALUE: one KEY="VALUE" line, at the end, replaces every line cfg_read takes as KEY, so a blank first
# value never piles up defaults. In the C locale, so the BOM matches as bytes
cfg_set() {
    LC_ALL=C sed -i "/^\(\xef\xbb\xbf\)\?[[:space:]]*$2[[:space:]]*=/d" "$1"
    [ -n "$(tail -c 1 "$1")" ] && echo >>"$1"
    echo "$2=\"$3\"" >>"$1"
}
