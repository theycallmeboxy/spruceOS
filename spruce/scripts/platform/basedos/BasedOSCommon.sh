#!/bin/sh
# BasedOS (github.com/theycallmeboxy/BasedOS), the base every basedos/ board shares: a BaseOS-style
# system on the eMMC with BusyBox init and no systemd, NetworkManager or udev, which runs spruce from
# the card. A board's .sh sources this (SSH, Wi-Fi, sleep, power, firmware, ports, the spruce
# login), then defines its own hardware; BasedOSCommon.cfg holds the matching variables.

. "/mnt/SDCARD/spruce/scripts/platform/utils/baseos_session_shield.sh"

# The spruce login (password happygaming) for spruce's dropbear and Samba, as the H700 BaseOS
# platform adds it (AnbernicXXCommon.sh): bind-mounted copies of /etc/passwd and /etc/shadow, never
# written to the base's files; a reboot drops them. Root's password is locked in the copy: it is
# BasedOS's (its basedos.conf, default root) for BasedOS's own SSH, and spruce's SSH would otherwise
# take it too, a login spruce never shows. spruce itself still runs as root.
add_spruce_system_user() {
    grep -q '^spruce:' /etc/passwd 2>/dev/null && return 0

    SP_HASH='$6$spruceos00$.nwqRlVkLe.wmkXcEHXcu127ZFxpFQ.8JDbdh4CRd.FbF5biVcIl9qeE9T6QNAbbJaFKp3MLUwlaPUN0alXcl.'
    cp /etc/passwd /tmp/spruce_passwd || return 0
    sed 's/^root:[^:]*:/root:*:/' /etc/shadow > /tmp/spruce_shadow || return 0
    echo 'spruce:x:0:0:spruce:/root:/bin/sh' >> /tmp/spruce_passwd
    echo "spruce:${SP_HASH}:19000:0:99999:7:::" >> /tmp/spruce_shadow
    chmod 644 /tmp/spruce_passwd
    chmod 600 /tmp/spruce_shadow
    mount -o bind /tmp/spruce_passwd /etc/passwd
    mount -o bind /tmp/spruce_shadow /etc/shadow
}

# For the board's device_init, as on the H700 BaseOS: the spruce login for dropbear and Samba, and
# keep BasedOS's respawned session from remounting the card while save_poweroff shuts down.
basedos_session_init() {
    add_spruce_system_user
    shield_baseos_session /sbin/frontend-session
    basedos_portmaster_orientation
}

# PortMaster guesses the panel's orientation (stock's fbcon=rotate:3 and the panel's portrait mode
# say 270) and would turn its GUI and ports on top of BasedOS, which already turns the picture for
# every program.
# Its device_info.txt reads /tmp/spruce_device_info.env after its own guess; runtime.sh writes that
# file (write_device_info) before device_init, so the orientation is added here.
basedos_portmaster_orientation() {
    [ -f /tmp/spruce_device_info.env ] || return 0
    grep -q '^DISPLAY_ORIENTATION=' /tmp/spruce_device_info.env ||
        echo 'DISPLAY_ORIENTATION="0"' >> /tmp/spruce_device_info.env
}

  #################
#####   SSH   #####
  #################

# spruce's own dropbear owns port 22: BasedOS starts no SSH for spruce (its frontend-ssh.conf), so
# spruce's "Enable SSH" is the only switch, as on spruce's other devices. A BasedOS sshd that's
# there all the same (from a frontend before spruce, this boot) is stopped as on the H700 BaseOS:
# with SSH on spruce stops it and starts its own, with SSH off it stops both (sshFunctions.sh,
# common64bit.sh's get_ssh_service_name). Nothing to define here.

  ##################
#####   WIFI   #####
  ##################

# spruce owns Wi-Fi, as on its wpa_supplicant devices: its own supplicant on the card's saved
# networks ($WPA_SUPPLICANT_FILE) and udhcpc (BasedOS's default.script sets the address, route and
# DNS). BasedOS only loads the board's Wi-Fi driver at boot (BASEDOS_WIFI_MODULE); its own
# supplicant runs only in maintenance mode. device.sh's defaults
# (wpa_supplicant networks, udhcpc) do the rest as they are.

# The driver stays loaded (BasedOS loads it at boot; this covers a boot where that failed or hasn't
# finished): on and off take the link up and down.
device_wifi_power_on() {
    if [ ! -e /sys/class/net/wlan0 ] && [ -n "$BASEDOS_WIFI_MODULE" ]; then
        modprobe "$BASEDOS_WIFI_MODULE" 2>/dev/null
        _w=0
        while [ ! -e /sys/class/net/wlan0 ] && [ "$_w" -lt 50 ]; do sleep 0.1; _w=$((_w + 1)); done
    fi
    ip link set wlan0 up 2>/dev/null
}

device_wifi_power_off() {
    ip link set wlan0 down 2>/dev/null
}

device_extra_wifi_setup() {
    :
}

  #######################
#####   BLUETOOTH   #####
  #######################

device_bluetooth_up() {
    log_message "$PLATFORM: Bluetooth is not brought up on BasedOS yet"
    return 1
}

device_bluetooth_down() {
    :
}

  ###################
#####   SLEEP   #####
  ###################

# No systemd to ask: BasedOS's basedos-suspend writes mem to /sys/power/state and then does its own
# wake fixes (a board's driver quirks, as a systemd system-sleep hook would); it returns after
# resume. A BasedOS without it gets the plain write.
trigger_device_sleep() {
    if [ -x /usr/sbin/basedos-suspend ]; then
        /usr/sbin/basedos-suspend || { log_message "$PLATFORM: the kernel refused to suspend"; return 1; }
        return 0
    fi
    sync
    if ! echo mem > /sys/power/state 2>/dev/null; then
        log_message "$PLATFORM: the kernel refused to suspend"
        return 1
    fi
}

  ###################
#####   POWER   #####
  ###################

# BusyBox init: its poweroff and reboot run BasedOS's rcK. The card itself is unmounted by
# save_poweroff's strict stage 2 first (see below), as on the H700 BaseOS.
device_run_reboot_cmd() {
    sync
    reboot
}

run_poweroff_cmd() {
    sync
    poweroff
}

device_prepare_for_poweroff() {
    :
}

# BasedOS's rcK runs before BusyBox init signals anything, so the frontend still holds the card
# then: spruce unmounts it itself (stage 2) and, being strict, also keeps its own respawned session
# from starting again. Same as the H700 BaseOS (AnbernicXXCommon.sh).
device_system_handles_sdcard_unmount() {
    return 1
}

device_needs_strict_unmount() {
    return 0
}

  ######################
#####   FIRMWARE   #####
  ######################

# As the BaseOS platforms, BasedOS installs a basedos-<target>-<version>.based from the card root at
# the next boot (its basedos-update), but only when asked: BasedOS's own updater app
# (App/-FirmwareUpdate-/basedosUpdate.sh) fetches or finds one, asks for the install (basedos-update
# request) and reboots. BasedOS names itself as FlipBase does (/etc/basedos-release, BASEDOS_ keys),
# so it has its own helpers here rather than the BaseOS ones (baseos_field, baseos_repo).
#
# The update offered is the newest full release. Pre-releases are previews, installed by hand (or
# from BasedOS's own menu, "Install from OTA (preview)"), as basedos-update latest release does.
# A release is told by its tag (v0.0.3), and the installed BasedOS by its build, git describe when
# it was built (v0.0.3, or v0.0.4-pre.1-46-ge46ad4c for one built after a preview's tag).

# basedos_field <KEY>: BASEDOS_<KEY> from /etc/basedos-release, quotes removed.
basedos_field() {
    sed -n "s/^BASEDOS_$1=//p" /etc/basedos-release 2>/dev/null | tr -d '"'
}

# basedos_repo: the GitHub project BasedOS's releases come from.
basedos_repo() {
    echo "theycallmeboxy/BasedOS"
}

# basedos_latest_release <file>: GitHub's JSON for the newest published full release (not a
# pre-release) with an update file for this model. Status 1 when GitHub can't be read or has none.
basedos_latest_release() {
    _blr_target="$(basedos_field TARGET)"
    [ -n "$_blr_target" ] || return 1
    curl -sf -m 20 "https://api.github.com/repos/$(basedos_repo)/releases?per_page=20" 2>/dev/null |
        jq -e --arg p "basedos-$_blr_target-" '[.[] | select(.draft | not) | select(.prerelease | not)
            | select(any(.assets[]?; .name | startswith($p) and endswith(".based")))] | first' > "$1" 2>/dev/null
}

# basedos_tag_older <a> <b>: true when release tag a (x.y.z or x.y.z-pre.N, no leading v) is older
# than b. A release is newer than its own pre-releases.
basedos_tag_older() {
    _bto_a=${1%%-*} _bto_b=${2%%-*}
    version_older_than "$_bto_a" "$_bto_b" && return 0
    version_older_than "$_bto_b" "$_bto_a" && return 1
    [ "$_bto_a" = "$1" ] && return 1
    [ "$_bto_b" = "$2" ] && return 0
    _bto_pa=$(printf '%s' "$1" | sed -n 's/^[0-9.]*-pre\.\([0-9][0-9]*\)$/\1/p')
    _bto_pb=$(printf '%s' "$2" | sed -n 's/^[0-9.]*-pre\.\([0-9][0-9]*\)$/\1/p')
    [ -n "$_bto_pa" ] && [ -n "$_bto_pb" ] && [ "$_bto_pa" -lt "$_bto_pb" ]
}

# basedos_build_state <tag>: the installed build against that release tag (no leading v): same,
# newer (built after it, or changed from it: a development build), older, or unknown.
basedos_build_state() {
    _bbs_build="$(basedos_field BUILD)"
    _bbs_build=${_bbs_build#v}
    _bbs_tag=$(printf '%s' "$_bbs_build" | sed 's/-dirty.*$//; s/-[0-9][0-9]*-g[0-9a-f]*$//')
    case "$_bbs_tag" in
        [0-9]*.[0-9]*.[0-9]*) ;;
        *) echo unknown; return ;;
    esac
    if [ "$_bbs_build" = "$1" ]; then echo same
    elif [ "$_bbs_tag" = "$1" ]; then echo newer
    elif basedos_tag_older "$_bbs_tag" "$1"; then echo older
    else echo newer
    fi
}

# The newest release from GitHub when it can be read, else the release this card's spruce expects
# (TARGET_BASEDOS_VERSION, the board's cfg), as baseos_fw_needs_update falls back to
# TARGET_BASEOS_VERSION: at boot this runs before Wi-Fi is up.
check_if_fw_needs_update() {
    _cfnu_tag=""
    if wifi_available_on_device && [ "$(jq -r '.wifi' "$SYSTEM_JSON" 2>/dev/null)" = "1" ]; then
        _cfnu_json=/tmp/basedos_release_check.json
        basedos_latest_release "$_cfnu_json" &&
            _cfnu_tag="$(jq -r '.tag_name // empty' "$_cfnu_json" | sed 's/^[vV]//')"
        rm -f "$_cfnu_json"
    fi
    [ -n "$_cfnu_tag" ] || _cfnu_tag="${TARGET_BASEDOS_VERSION:-}"
    [ -n "$_cfnu_tag" ] || { echo "false"; return; }
    [ "$(basedos_build_state "$_cfnu_tag")" = "older" ] && echo "true" || echo "false"
}

# A .based for this model put at the root of the card by hand.
local_fw_update_file() {
    _lfu_target="$(basedos_field TARGET)"
    [ -n "$_lfu_target" ] && ls /mnt/SDCARD/basedos-"$_lfu_target"-*.based 2>/dev/null | sort | tail -n 1
}

device_get_fw_version() {
    basedos_field VERSION
}

  ###################
#####   PORTS   #####
  ###################

# spruce's run_port (emu/lib/ports_functions.sh), BasedOS's own copy, so that RetroArch-core ports
# run. Their scripts call $raloc/retroarch, which is /usr/bin/retroarch for a firmware PortMaster's
# scripts don't name (spruce among them), and BasedOS has no RetroArch of its own. As spruce does
# for the A30 (run_A30_port), the port runs from a copy of its script whose retroarch call is
# spruce's own RetroArch with this platform's config, started as spruce starts it (run_retroarch).
# Every port is waited for, as run_port waits for the others, so the menu doesn't come back over
# the game. standard_launch.sh calls this for PLATFORM_FAMILY basedos.
#
# Ports on PortMaster's Weston pack (westonwrap.sh) get three things more:
# - udev's daemon while they run (BasedOS's basedos-udev): Weston won't start without input
#   devices, and libinput finds them only in udev's database. BasedOS doesn't otherwise run it, so
#   it is stopped again after the port and nothing else sees udev.
# - CRUSTY_LIBSDL, BasedOS's SDL2 for the pack's Crusty layer to draw with. westonwrap.sh would take
#   the first libSDL2 on the library path, PortMaster's own (its lib folder comes first), and
#   Crusty can't use that build: it tells its own SDL's calls from the program's by the first
#   memory range of the library, and that SDL's first range isn't its code, so Crusty fakes SDL's
#   display device for it too and recurses until it runs out of files. BasedOS's SDL2 is the one the
#   rest of the system uses. CRUSTY_LIBSDL32 likewise, for the pack's 32-bit ports (BasedOS's
#   /usr/lib32), and Crusty's /tmp links to its SDL are removed first: it never replaces them.
# - after the port, what's left of it ended (end_weston_port_leftovers). Quitting (gptokeyb's
#   Select+Start) sends SIGTERM to every process whose command line names the game, westonwrap.sh
#   among them, so the port script goes on to clean up and unmount the pack while the game is still
#   shutting down with its display gone, and PortMaster's pm_finish kills gptokeyb before it can
#   force the game. The game is left behind, sometimes for good (Alex the Allegator 4 hung in its
#   own SIGTERM handler), holding /tmp/weston. Ports without the pack exit cleanly (Celeste Classic,
#   DevilutionX checked).
is_weston_port() {
    grep -q "westonwrap\.sh" "$ROM_FILE"
}

# end_weston_port_leftovers <port session id>: give what's left in the port's process group 3 s to
# exit, then kill it, as spruce's menu button ends a port (button_actions.sh).
end_weston_port_leftovers() {
    _i=0
    while kill -0 -"$1" 2>/dev/null && [ "$_i" -lt 30 ]; do
        sleep 0.1
        _i=$((_i + 1))
    done
    if kill -0 -"$1" 2>/dev/null; then
        log_message "Weston port: processes still running 3 s after it ended; killing them"
        kill -9 -"$1" 2>/dev/null
        sleep 0.5
    fi
}

# end_port_runtime_mounts: ports mount PortMaster's runtimes (squashfs files: the Weston pack,
# Godot, Java, Mono) on /tmp/<name> or under $HOME, and unmount them as their last step. A port
# ended with its quit combo or by the menu button never gets there, and the loop mount stayed
# (/tmp/godot after Godot ports, /tmp/weston). Unmounts what is still there, newest first so
# stacked mounts go too. Without -l: a runtime something still uses is left mounted, not pulled
# from under it.
end_port_runtime_mounts() {
    awk -v home="$HOME" '
        $3 == "squashfs" && (index($2, "/tmp/") == 1 || index($2, home "/") == 1) { m[++n] = $2 }
        END { for (i = n; i > 0; i--) print m[i] }' /proc/mounts |
    while read -r _m; do
        umount "$_m" 2>/dev/null && log_message "Port: unmounted the runtime its script left mounted at $_m"
    done
}

# basedos_port_failed <message>: undo device_prepare_for_ports_run and say why the port didn't
# start, rather than going back to the menu without a word.
basedos_port_failed() {
    log_message "$1"
    device_cleanup_after_ports_run
    start_pyui_message_writer
    log_and_display_message "$1"
    sleep 4
    stop_pyui_message_writer
    return 1
}

run_basedos_port() {
    log_message "Running port on $PLATFORM w/ ($PLATFORM_ARCHITECTURE)"

    PORTS_DIR=/mnt/SDCARD/Roms/ports
    export PORTS_DIR

    device_prepare_for_ports_run

    # Setup variables
    export HOME="/mnt/SDCARD/Saves/flip/home"
    # No empty entries: one would make the loader search the current directory.
    export LD_LIBRARY_PATH="${PORTS_LD_LIBRARY_PATH:+$PORTS_LD_LIBRARY_PATH${LD_LIBRARY_PATH:+:}}$LD_LIBRARY_PATH"
    export LC_ALL=C

    export XDG_DATA_HOME="/mnt/SDCARD/Persistent/portmaster/"
    PM_DIR="/mnt/SDCARD/Persistent/portmaster/PortMaster"
    export PATH="/mnt/SDCARD/spruce/flip/bin/:$PATH"

    set_port_abxy_scheme
    launch_script="$ROM_FILE"
    tmp_launch_script=""
    python_bound=""
    if is_retroarch_port; then
        . /mnt/SDCARD/spruce/scripts/emu/lib/ra_functions.sh
        prepare_ra_config 2>/dev/null
        # RetroArch runs with HOME=/mnt/SDCARD/RetroArch/ and opens ALSA's default from its
        # .asoundrc there: written for this device first, as run_retroarch does (the card may have
        # been in another device last, whose sound card isn't here).
        /mnt/SDCARD/spruce/scripts/asound-setup.sh /mnt/SDCARD/RetroArch
        _ra="/mnt/SDCARD/RetroArch/${RA_BIN_64:-ra64.universal}"
        # The rewrite takes a line's retroarch command at its start or after ; & | (an exec
        # first, a path before it). Every RetroArch port in PortMaster's catalogue (seven, checked
        # 2026-11-21) calls it so: $raloc/retroarch $raconf -L <core> <content>. A line that
        # passes its own -c/--config is left as it is.
        tmp_launch_script=$(mktemp "${ROM_FILE}.basedos.XXXXXX") || {
            basedos_port_failed "Couldn't start $(basename "$ROM_FILE"): its launch script couldn't be written to the card."
            return 1
        }
        if ! sed -E '
            /^[[:space:]]*#/! {
                /[[:space:]](-c|--config)(=|[[:space:]])/! s#(^[[:space:]]*|[;&|][[:space:]]*)(exec[[:space:]]+)?([^[:space:];|&]*/)?retroarch([[:space:]]|$)#\1\2env HOME=/mnt/SDCARD/RetroArch/ '"$_ra"' --config '"$PLATFORM_CFG"'\4#
            }
        ' "$ROM_FILE" > "$tmp_launch_script"; then
            rm -f "$tmp_launch_script"
            basedos_port_failed "Couldn't start $(basename "$ROM_FILE"): its RetroArch call couldn't be set up."
            return 1
        fi
        chmod 755 "$tmp_launch_script"
        launch_script="$tmp_launch_script"
        log_message "Launching RA port $ROM_FILE with $_ra --config $PLATFORM_CFG"
        cd /mnt/SDCARD/RetroArch/
    else
        # Bound only if it isn't already, and unmounted after the port: run_port binds every launch
        # and never unmounts, which left 16 binds stacked on the path after a test session. Checking
        # first also covers a launcher that was killed before it could unmount.
        if ! grep -q " /mnt/SDCARD/Persistent/portmaster/bin/python " /proc/mounts; then
            mount -o bind \
                /mnt/SDCARD/Persistent/portmaster/bin/python3.10 \
                /mnt/SDCARD/Persistent/portmaster/bin/python && python_bound=1
        fi

        log_message "PORTS_DIR: $PORTS_DIR, HOME=$HOME, LD_LIBRARY_PATH=$LD_LIBRARY_PATH, PATH=$PATH"
    fi

    weston_port="" weston_udev=""
    if is_weston_port; then
        weston_port=1
        export CRUSTY_LIBSDL=/usr/lib/libSDL2-2.0.so.0
        # 32-bit ports: the pack's own 32-bit lookup, which would find PortMaster's or another SDL
        # first just the same.
        [ -e /usr/lib32/libSDL2-2.0.so.0 ] && export CRUSTY_LIBSDL32=/usr/lib32/libSDL2-2.0.so.0
        # Crusty links its SDL into /tmp once and never replaces the link, so a run without these
        # (an older BasedOSCommon, a port started some other way) would keep the wrong SDL until
        # a reboot.
        # (/tmp/CRUSTY_LIBSDL64.so from the 64-bit Crusty, /tmp/CRUSTY_LIBSDL.so from the 32-bit one.)
        rm -f /tmp/CRUSTY_LIBSDL64.so /tmp/CRUSTY_LIBSDL.so
        # CRUSTY_LIBEGL: stock's EGL behind godot-mali-fix, which keeps Godot 4's 2D drawing whole on
        # this Mali driver (see godot-mali-fix/godot_mali_fix.c; other programs get stock's EGL as it is).
        # Crusty keeps its EGL in a /tmp link the same way. 64-bit only: Godot 4 has no 32-bit runtime.
        rm -f /tmp/CRUSTY_LIBEGL64.so
        godot_mali_fix=/mnt/SDCARD/spruce/scripts/platform/basedos/godot-mali-fix/libgodot_mali_fix.so
        if [ -e "$godot_mali_fix" ] && [ -e /usr/lib/libEGL.so.1 ]; then
            export CRUSTY_LIBEGL="$godot_mali_fix"
        else
            unset CRUSTY_LIBEGL
        fi
        if command -v basedos-udev >/dev/null 2>&1 && basedos-udev start; then
            weston_udev=1
            log_message "Weston port: CRUSTY_LIBSDL=$CRUSTY_LIBSDL, CRUSTY_LIBEGL=${CRUSTY_LIBEGL:-the pack's choice}, udevd started"
        else
            log_message "Weston port: CRUSTY_LIBSDL=$CRUSTY_LIBSDL, CRUSTY_LIBEGL=${CRUSTY_LIBEGL:-the pack's choice}, no udevd (BasedOS older than basedos-udev?)"
        fi
    fi

    setsid "$launch_script" > /mnt/SDCARD/Saves/spruce/port.log 2>&1 &
    SID=$!
    echo "$SID" > /tmp/last_port_sid
    wait "$SID"
    rm -f /tmp/last_port_sid
    [ -n "$tmp_launch_script" ] && rm -f "$tmp_launch_script"
    if [ -n "$weston_port" ]; then
        end_weston_port_leftovers "$SID"
        [ -n "$weston_udev" ] && basedos-udev stop
    fi
    end_port_runtime_mounts
    [ -n "$python_bound" ] && umount /mnt/SDCARD/Persistent/portmaster/bin/python 2>/dev/null

    device_cleanup_after_ports_run
}
