#!/bin/sh
set -eu

test_dir="$(mktemp -d /tmp/spruce-panel.XXXXXX)"
trap 'find "$test_dir" ! -type d -exec rm -f -- {} +; find "$test_dir" -depth -type d -exec rmdir -- {} \;' EXIT
scripts="$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"
panel="$test_dir/panel"
mkdir "$panel"

# The functions under test, on a stand-in for the base's folder
sed -n '/^panel_refresh_dir() {/,/^# BASEOS_/p' "$scripts/helperFunctions.sh" |
    sed "s@/sys/kernel/baseos_panel@$panel@" > "$test_dir/functions.sh"
sed -n '/^setup_panel_refresh_env() {/,/^}/p' "$scripts/emu/lib/ra_functions.sh" >> "$test_dir/functions.sh"
log_message() { logged="$1"; }
get_config_value() { echo "$setting"; }
. "$test_dir/functions.sh"

check() {
    [ "$2" = "$3" ] || { echo "FAIL: $1: got '$2', wanted '$3'" >&2; exit 1; }
}
rate() { cat "$panel/refresh_mhz"; }
logged=""

# A base without the interface
setting=True
setup_panel_refresh_env
check "no folder, no variable" "${SPRUCE_PANEL_REFRESH_DIR-unset}" unset
panel_refresh_reset
check "no folder, nothing to save" "$(panel_refresh_save)" ""
panel_refresh_restore 50009
check "no folder, nothing written" "$(ls "$panel")" ""

# A base with it
echo 60010 > "$panel/stock_mhz"
echo 60010 > "$panel/refresh_mhz"
setup_panel_refresh_env
check "setting on" "$SPRUCE_PANEL_REFRESH_DIR" "$panel"
setting=False
setup_panel_refresh_env
check "setting off" "${SPRUCE_PANEL_REFRESH_DIR-unset}" unset

# Sleep at the panel's own rate, then at a game's
check "nothing to save at its own rate" "$(panel_refresh_save)" ""
panel_refresh_restore ""
check "own rate left alone" "$(rate)" 60010
echo 50009 > "$panel/refresh_mhz"
saved="$(panel_refresh_save)"
echo 60010 > "$panel/refresh_mhz"
panel_refresh_restore "$saved"
check "game's rate back after wake" "$(rate)" 50009
panel_refresh_reset
check "reset" "$(rate)" 0

# HDMI: the write is refused
rm "$panel/refresh_mhz"
ln -s /dev/full "$panel/refresh_mhz"
panel_refresh_reset
check "a refused reset says nothing" "$logged" ""
panel_refresh_restore 50009
check "a refused restore is logged" "${logged%% could*}" "Panel refresh:"

echo "panel refresh: ok"
