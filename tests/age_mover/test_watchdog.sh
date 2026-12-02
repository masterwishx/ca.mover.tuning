#!/bin/bash
. "$(dirname "$0")/lib.sh"

begin "watchdog early retry level"
check "after 50% it waits for 55%" 55 "$(watchdog_early_level 50)"
check "after 94% it waits for 99%" 99 "$(watchdog_early_level 94)"
check "after 97% it waits for 99%, not 102%" 99 "$(watchdog_early_level 97)"
check "after 98% it waits for 99%" 99 "$(watchdog_early_level 98)"
check "after 99% there is no early retry" "" "$(watchdog_early_level 99)"
check "after 100% there is no early retry" "" "$(watchdog_early_level 100)"
watchdog_early_level 100
check "after 100% it returns 1, so the early branch is skipped" 1 "$?"

finish
