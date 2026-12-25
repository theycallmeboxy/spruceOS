#!/bin/sh
# BasedOS update (the GKD 350H Ultra), called by firmwareUpdate.sh: BasedOS's own copy of
# baseosUpdate.sh, so the BaseOS devices' updater stays as it is.
#
# BasedOS updates itself from a .based file at the root of the frontend card, but only when asked
# for it: this app asks (basedos-update request) right before the reboot, and BasedOS installs the
# update at the next boot and removes the file afterwards. (A .based just put on the card isn't
# installed by itself; BasedOS's maintenance menu can install one too.) So all this does is work out
# which file this model needs, fetch it from the BasedOS releases, check it, ask for the install
# and reboot.

. /mnt/SDCARD/spruce/scripts/helperFunctions.sh
. /mnt/SDCARD/spruce/scripts/runtimeHelper.sh

SD_ROOT="/mnt/SDCARD"

bail() {
    log_and_display_message "$1"
    sleep 6
    exit 1
}

# Without Wi-Fi, say how to update by hand rather than just refusing.
no_wifi_bail() {
    bail "WiFi isn't available, so the update cannot be downloaded. Put the basedos-$TARGET .based from github.com/$REPO/releases at the root of this card and run this app again.\n\nPress A to close."
}

# The build names the release it came from (v0.0.1-pre.8), which says more than the version.
INSTALLED="$(basedos_field BUILD)"
[ -n "$INSTALLED" ] || INSTALLED="$(basedos_field VERSION)"
TARGET="$(basedos_field TARGET)"
[ -n "$TARGET" ] || bail "Could not tell which BasedOS build this device runs, so there is nothing safe to download."
DONE_MSG="Your device will now reboot to install the update, then restart once finished."

# request_install: tell BasedOS to install the update at the next boot.
request_install() {
    /usr/sbin/basedos-update request ||
        bail "BasedOS couldn't be told to install the update. The file stays on the card: restart holding Select and choose Update BasedOS, then Install from SD card."
}
REPO="$(basedos_repo)"
MANUAL_HELP="Please visit github.com/$REPO to manually download the proper version for your device."

log_message "basedosUpdate.sh: installed $INSTALLED, target $TARGET"

# A .based put at the root of the card by hand only needs the reboot.
LOCAL="$(local_fw_update_file)"
if [ -n "$LOCAL" ]; then
    log_message "basedosUpdate.sh: found $LOCAL"
    log_and_display_message "$(basename "$LOCAL") is on the card (you have BasedOS $INSTALLED).\n\nPress A to install it now, or B to cancel."
    confirm || { log_message "basedosUpdate.sh: user cancelled"; exit 0; }
    if [ "$(device_get_battery_percent)" -lt 15 ] && [ "$(device_get_charging_status)" = "Discharging" ]; then
        bail "Please charge your device to at least 15%, or plug it in, then try again."
    fi
    sync
    request_install
    log_and_display_message "$DONE_MSG"
    sleep 8
    /mnt/SDCARD/spruce/scripts/save_poweroff.sh --reboot
    exit 0
fi

log_and_display_message "BasedOS $INSTALLED is installed. Checking for a newer one. Press A to continue."
acknowledge

if ! device_wifi_is_available; then
    no_wifi_bail
elif [ "$(jq -r '.wifi' "$SYSTEM_JSON" 2>/dev/null)" != "1" ]; then
    bail "WiFi is off, so the update cannot be downloaded. Please enable WiFi from spruce settings and try again."
fi
# The newest full release with an update file for this model; pre-releases are installed by hand (BasedOSCommon.sh).
if ! basedos_latest_release /tmp/basedos_release.json; then
    bail "Could not reach GitHub to look for a BasedOS update. Please try again later."
fi

LATEST="$(jq -r '.tag_name // empty' /tmp/basedos_release.json | sed 's/^v//')"
ASSET_NAME="$(jq -r --arg t "basedos-${TARGET}-" '.assets[]? | select(.name | startswith($t) and endswith(".based")) | .name' /tmp/basedos_release.json | head -n 1)"
ASSET_URL="$(jq -r --arg n "$ASSET_NAME" '.assets[]? | select(.name == $n) | .browser_download_url' /tmp/basedos_release.json | head -n 1)"
ASSET_SIZE="$(jq -r --arg n "$ASSET_NAME" '.assets[]? | select(.name == $n) | .size' /tmp/basedos_release.json | head -n 1)"
SUMS_URL="$(jq -r '.assets[]? | select(.name == "SHA256SUMS") | .browser_download_url' /tmp/basedos_release.json | head -n 1)"
# GitHub's own sha256 of the asset, for releases without a SHA256SUMS (baseos-my355 before 1.2.0).
ASSET_DIGEST="$(jq -r --arg n "$ASSET_NAME" '.assets[]? | select(.name == $n) | .digest // empty' /tmp/basedos_release.json | head -n 1 | sed -n 's/^sha256://p')"

if [ -z "$ASSET_NAME" ] || [ -z "$ASSET_URL" ]; then
    bail "BasedOS ${LATEST:-latest} has no update file for this model ($TARGET), so it has to be installed by hand.\n\n$MANUAL_HELP"
fi

# The installed build against that release (BasedOSCommon.sh): only an older one, or one whose
# build can't be read, is offered the update.
case "$(basedos_build_state "$LATEST")" in
    same)
        hide_fw_app
        log_and_display_message "Your installed BasedOS $INSTALLED is already the latest version. Press A to close."
        acknowledge
        exit 0 ;;
    newer)
        hide_fw_app
        log_and_display_message "Your installed BasedOS $INSTALLED is newer than the latest release ($LATEST). Press A to close."
        acknowledge
        exit 0 ;;
esac

FREE_MB="$(df -m "$SD_ROOT" | awk 'END {print $4}')"
NEED_MB=$(( (${ASSET_SIZE:-0} / 1048576) + 50 ))
if [ "${FREE_MB:-0}" -lt "$NEED_MB" ]; then
    bail "Not enough free space for the BasedOS update: ${NEED_MB} MiB needed, ${FREE_MB} MiB free."
fi

if [ "$(device_get_battery_percent)" -lt 15 ] && [ "$(device_get_charging_status)" = "Discharging" ]; then
    bail "Please charge your device to at least 15%, or plug it in, then try again."
fi

log_and_display_message "BasedOS $LATEST is available (you have $INSTALLED).\n\nPress A to download and install it now, or B to cancel."
confirm || { log_message "basedosUpdate.sh: user cancelled"; exit 0; }

if ! download_and_display_progress "$ASSET_URL" "$SD_ROOT/$ASSET_NAME" "$ASSET_NAME" "$ASSET_SIZE"; then
    rm -f "$SD_ROOT/$ASSET_NAME"
    bail "The BasedOS update could not be downloaded. Please try again later."
fi

# A truncated or corrupt update file is worse than none: BasedOS would try to
# apply it at boot. Check it against the release's SHA256SUMS entry, else GitHub's
# digest of the asset, and skip the check only when neither is there.
WANT=""
WANT_FROM=""
# download_url_to_file follows GitHub's redirect for release files (a bare curl -sf saved it empty).
if [ -n "$SUMS_URL" ] && download_url_to_file "$SUMS_URL" /tmp/basedos_sums; then
    WANT="$(awk -v n="$ASSET_NAME" '$2 == n || $2 == "*"n {print $1}' /tmp/basedos_sums | head -n 1)"
    WANT_FROM="SHA256SUMS"
fi
if [ -z "$WANT" ] && [ -n "$ASSET_DIGEST" ]; then
    WANT="$ASSET_DIGEST"
    WANT_FROM="GitHub asset digest"
fi
if [ -n "$WANT" ]; then
    if [ "$(sha256sum "$SD_ROOT/$ASSET_NAME" | cut -d' ' -f1)" != "$WANT" ]; then
        rm -f "$SD_ROOT/$ASSET_NAME"
        bail "The downloaded BasedOS update was damaged in transit and has been deleted. Please try again."
    fi
    log_message "basedosUpdate.sh: checksum ok for $ASSET_NAME ($WANT_FROM, sha256 $WANT)"
else
    log_message "basedosUpdate.sh: WARNING no SHA256SUMS entry and no asset digest, skipping the checksum check"
fi

sync
request_install

log_and_display_message "BasedOS $LATEST is ready to install. $DONE_MSG"
sleep 8
/mnt/SDCARD/spruce/scripts/save_poweroff.sh --reboot
