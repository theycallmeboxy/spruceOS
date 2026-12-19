# BasedOS platforms: what they own, and why

The GKD 350H Ultra (`GKD350HUltra`, family `basedos`) is a standalone platform. Where spruce has a
config or an implementation for another platform that this one needs too, this platform carries **its
own copy** in its own files, rather than sourcing another platform's file or adding a hook (a variable or
branch) to shared or other platforms' code for convenience or a smaller codebase. Flattening the
duplicates is left to spruce's maintainers.

Why: changes for another platform can't break this one, and changes here can't reach theirs; the platform
can be reviewed on its own; and it is what spruce does itself (the E5 Plus copied `take_screenshot` into
its own file rather than hooking dArkMoss's). Decided 2026-11-19.

The copies below were taken from upstream spruce at **`faa0afebf`** (Development, 2026-11-16). To pick up
a later upstream fix in an original, diff the original at that commit against upstream and port the change
by hand.

## Files and functions this platform owns

### `GKD350HUltra.sh`: copied from `darkmoss/dArkMossCommon.sh`

The 350H Ultra (RK3576S) shares the Mali Bifrost GPU, the pad driver family and much of the board design
with the dArkMoss RK3566 units, so its board code began from dArkMoss's. No spruce platform sources
another base's Common file, and a change to dArkMoss's (a systemd base) shouldn't reach a BusyBox base, so
the parts used here are copied, with their comments, under the banner "AS ON THE dArkMoss RK3566 UNITS
(copied)". They keep their dArkMoss names (`darkmoss_exit_sleep`, `darkmoss_vibrate`, ...) so a maintainer can
match them to the originals.

Copied (38): `new_execution_loop`, `resolve_pad_node`, `node_reports_volume_keys`,
`resolve_key_event_node`, `setup_mainui_alias`, `device_get_battery_percent`,
`device_get_charging_status`, `device_headphones_connected`, `device_get_hw_epoch`,
`device_enter_sleep`, `darkmoss_exit_sleep`, `signal_emulators`,
`device_exit_sleep`, `device_hdmi_connected`, `are_headphones_plugged_in`, `apply_playback_path`,
`get_volume_level`, `volume_up`, `volume_down`, `get_current_volume`, `set_volume`,
`bt_headset_volume`, `get_backlight_level`, `apply_backlight`, `set_backlight`, `apply_volume`,
`device_backlight_down`, `device_backlight_up`, `post_pyui_exit`, `enable_or_disable_rgb`, `rgb_led`,
`setup_for_retroarch`, `device_prepare_for_ports_run`, `device_cleanup_after_ports_run`,
`darkmoss_vibrate`, `vibrate`, `take_screenshot`, `get_config_path`;
and the shell variables `WAKE_ALARM_PATH`, `BT_PCM_RATE`, `ASOUND_SPRUCE_PCMS`. Comments that described
dArkMoss's Debian base were reworded for BasedOS.

Differences from the originals:

| What | Why |
|---|---|
| `take_screenshot` adds `transpose=1` to its ffmpeg filter, and only uses spruce's ffmpeg | The KMS plane it grabs is the panel's 1440x1600 scanout, turned (BasedOS's DRM rotation library turns every frame with the RGA); turned back, the capture is the 1600x1440 picture. dArkMoss's takes the turn from `SCREENSHOT_FILTER` in the platform cfg (upstream since cec13d1de); this copy keeps its own, and the cfg sets no `SCREENSHOT_FILTER`. BasedOS has no system ffmpeg to fall back to. |
| `device_get_battery_percent` reads the kernel's gauge only | dArkMoss's reads BatteryPlus's file first, a dArkMoss image service. |
| Not copied: `send_menu_button_to_retroarch` | dArkMoss's sends through Debian's `/usr/bin/nc` because spruce's `netcat` doesn't run there. It runs on BasedOS, so `common64bit.sh`'s own applies (checked on the unit 2026-11-24: it opens and closes RetroArch's menu). |
| Not copied: `darkmoss_debug_dump`, `darkmoss_drm_holders`, `darkmoss_import_card_networks`, `darkmoss_power_action`, `darkmoss_prepare_for_poweroff`, `darkmoss_shutdown_logo`, `darkmoss_ssh_up`, `darkmoss_wifi_up`, `migrate_platform_files`, and `utils/rk817_pmic.sh` | Only dArkMoss's own `device_init`, Wi-Fi, SSH and power code reach them, and this platform replaces all of those (BasedOSCommon.sh, its own `device_init`). The RK817 PMIC isn't on this board. |
| Not copied: dArkMoss's firmware functions (`darkmoss_installed_version`, `darkmoss_unit`, the update checks) | BasedOS updates through its own updater (BasedOSCommon.sh, `basedosUpdate.sh`). |
| Replaced by this platform's own: `device_init`, `device_write_default_asound_rc`, `device_low_battery_shutdown_ok`, `set_default_ra_hotkeys`, `set_event_arg_for_idlemon` | Board differences: the ES9018K2M DAC's "Digital" control as the volume (no softvol), the bq25890 charger, this pad's RetroArch numbering, idle watch on the pad's js node. |
| Added: `device_home_button_pressed` (as the Smart Pro S's and XU20's, `tina-stock/SmartProS.sh`, `oakmoss/XU20.sh`) | The button printed "Home" (`B_HOME`): in a game, the Home button action from Button Settings (`homeAction`, listed for `GKD_350H_ULTRA` in `Saves/spruce/spruce-config.json`); without it, buttons_watchdog's call fell through to `device.sh`'s logging default. Checked on the unit 2026-11-21: Home in RetroArch saved the game and opened the Game Switcher. |
| `set_volume` calls `usb_audio_follow_volume`; added `device_usb_audio_supported` and `launch_startup_watchdogs` (as the Flip's, `tina-stock/Flip.sh`) | Turns on spruce's USB sound card support: a USB DAC or headset is played to ahead of the built-in DAC, the volume follows it, and `usb_audio_watchdog.sh` notices one plugged in or pulled out. Checked on the unit 2026-12-17 with a VECLA DEVASTATOR Plus: menu, RetroArch, volume, unplug and replug. |
| Added: `device_vulkan_env` (as the Flip's, `tina-stock/Flip.sh`) | spruce takes RetroArch's Vulkan path (`vulkan_launch.sh`, 3DS) only where the device defines it. BasedOS carries stock's Mali Vulkan driver and its ICD file where the loader looks by default, so it only checks that file and sets SDL's KMSDRM and ALSA drivers. Checked on the unit 2026-12-14: RetroArch on Vulkan (`VK_KHR_display`, turned by BasedOS's DRM rotation library) upright, mGBA at 60 fps. |

The board's own code sits above the banner; the sources it needs (`common64bit.sh`,
`utils/cpu_control_functions.sh`, `utils/watchdog_launcher.sh`, `retroarch_utils.sh`,
`utils/sleep_functions.sh`) are spruce's shared utilities, sourced as every platform does.

### `GKD350HUltra.sh`: `set_wake_alarm`, from `utils/sleep_functions.sh`

spruce's function plus one change: the alarm is rounded up to the RTC's resolution
(`WAKE_ALARM_RESOLUTION`, 60 s in the cfg). The hym8563's alarm only has minutes; it fires at the start of
the minute, possibly before `TARGET_EPOCH`, and `device_woke_via_timer` only allows `DRIFT_TOLERANCE`
early, so it could fail to recognise the timer's wake (and "Shutdown after sleeping" not happen). Defined after the platform sources
`sleep_functions.sh`, which only platform files source, so this copy is the one that runs. Was briefly a
`WAKE_ALARM_RESOLUTION` branch in the shared file; removed.

### `GKD350HUltra.cfg`: its own values

It sources `BasedOSCommon.cfg` first, then sets this board's values; nothing comes from `darkmoss/`. Some
began as `dArkMossCommon.cfg`'s (the battery, backlight and SD card paths, the GPU's governors). Left
out as dArkMoss-only (2026-11-24): `BATTERYPLUS_PERCENT_FILE` (a dArkMoss image service),
`CPU_SMART_GOVENOR` (cpu0's governor; cpu0 is parked here) and the
`SYSTEM_VOLUME_*` table (this platform's `set_volume` maps the level itself).

`SCREEN_ROTATION`, how far PyUI (its own SDL2) turns its canvas, follows `BASEDOS_PANEL_ROTATION_CCW` in
`/etc/basedos-release`: 0 where BasedOS's DRM rotation library (`libbasedos_drm_rotate.so`, loaded into every
program) turns the picture, 270 on older BasedOS, which turned it in its SDL2 only; 270 when the file or the key
is missing or the value isn't 0, 90, 180 or 270. The cfg reads it with shell builtins, as it is sourced often, so one card works on
both. `DISPLAY_ROTATION` stays 0: every other program sees 1600x1440 either way.

### `BasedOSCommon.sh`: what is BasedOS's rather than the board's

| Function | Copied from | Why its own |
|---|---|---|
| Wi-Fi power, Bluetooth stubs, sleep, power, firmware functions | the BaseOS platforms' | BasedOS has no systemd or NetworkManager: the Wi-Fi link up and down (spruce's wpa_supplicant/udhcpc defaults in `device.sh` do the rest), BasedOS's `basedos-suspend`, BusyBox `poweroff`/`reboot`, BasedOS's updater (`.based`, its own extension: the BaseOS hosts install any `.bosupd` on the card). |
| `add_spruce_system_user` | `h700/AnbernicXXCommon.sh` | The spruce login (dropbear, Samba) on a base whose `/etc/passwd` lacks it. Was briefly moved into a shared `utils/spruce_system_user.sh` used by both platforms; reverted, the H700 file is upstream's again. |
| `basedos_portmaster_orientation` | (new; replaces a hook) | PortMaster guesses a 270-degree panel (stock's `fbcon=rotate:3`, the panel's portrait mode) and would turn its GUI and ports on top of BasedOS, which already turns the picture for every program. Adds `DISPLAY_ORIENTATION="0"` to `/tmp/spruce_device_info.env`, which runtime.sh writes before `device_init` and PortMaster's `device_info.txt` reads after its own guess. Was briefly a `PORTMASTER_DISPLAY_ORIENTATION` hook in `runtimeHelper.sh`; removed. |
| `run_basedos_port` | `emu/lib/ports_functions.sh`'s `run_port`, plus the A30's script rewrite (`run_A30_port`) | PortMaster's RetroArch-core ports (Quake, ...) call `$raloc/retroarch`, which is `/usr/bin/retroarch` for a firmware their scripts don't name; BasedOS has no RetroArch of its own. A port runs from a copy of its script whose `retroarch` call is spruce's own RetroArch (`RA_BIN_64`) with this platform's config, started as `run_retroarch` starts it (with RetroArch's `.asoundrc` written for this device first, `asound-setup.sh`: the card may last have been in another device), and every port is waited for (run_port starts RetroArch ports in the background, so the menu would come back over the game). Ports on PortMaster's Weston pack (`westonwrap.sh`) also get BasedOS's udevd for their length (`basedos-udev start/stop`: libinput finds input devices only in udev's database, and BasedOS doesn't otherwise run udevd) and `CRUSTY_LIBSDL` pointing at BasedOS's SDL2 (the pack would take PortMaster's own libSDL2, which its Crusty layer can't tell from the program's calls, and recurses), `CRUSTY_LIBSDL32` at BasedOS's 32-bit one for the pack's 32-bit ports, `CRUSTY_LIBEGL` at `godot-mali-fix` (below), and Crusty's `/tmp` links to its SDL and 64-bit EGL removed before each such port (Crusty never replaces them, so one run without these would keep the wrong SDL until a reboot). After such a port, `end_weston_port_leftovers` gives what's left of its process group 3 s, kills it as spruce's menu button ends a port: quitting sends SIGTERM to westonwrap.sh along with the game, so the script cleans up while the game is still exiting, and the game could be left behind holding `/tmp/weston` (ports without the pack exit cleanly). After every port, `end_port_runtime_mounts` unmounts the squashfs runtimes its script left mounted (`/tmp/weston`, `/tmp/godot`, `/tmp/javaruntime`, ... or under `$HOME`; no `-l`, so one still in use stays), and the `python` bind (`python3.10` over `portmaster/bin/python`) is made only when not already there and unmounted after the port (`run_port` stacks one more bind on every launch and never unmounts). |

### `godot-mali-fix/`: Godot 4 on stock's Mali driver

The 350H Ultra's GL driver is stock's libmali (Mali-G52 g24p0, `rk_so_ver` 10, the newest Rockchip has
published for this GPU). With it, Godot 4's 2D renderer loses every instanced draw after the first in each
framebuffer pass, with no GL error: menus, backgrounds and pickups go missing (Cash Cow DX's mode select
showed its title and nothing else). Found and pinned down on the unit 2026-11-30. Godot's instance data and
offsets were checked item by item and are right; unsynchronised buffer maps, `glBufferSubData` uploads and a
`glFlush` after each draw don't help; a `glFinish` after each instanced draw keeps every draw. Godot 4.4 and
4.5 upload the same way, so a newer runtime wouldn't change it.

`libgodot_mali_fix.so` (source and build line in `godot_mali_fix.c`) is the EGL library PortMaster's Crusty
layer loads (`CRUSTY_LIBEGL`, set by `run_basedos_port` for Weston-pack ports). It defines only
`eglGetProcAddress`, stock's (Rockchip's `libmali-hook`) with one change: in a program named `godot*`, the
instanced draws it hands out call `glFinish` after the draw. Every other EGL function, and everything for every
other program, is stock's. Checked on the unit 2026-11-30: Cash Cow DX (whole menus and levels, 60 fps,
Godot's CPU about 2% before and 5% after) and The Brainvore (Godot 4.3) draw whole; Alex the Allegator 4
(Weston's DRM backend) and Slay the Spire (Crusty with gl4es, Java) load the library and run as before.
Godot 3 ports (FRT, e.g. Cassette Beasts) don't use Crusty and aren't touched. It's a workaround for a
closed driver: an open GL stack (Panfrost) would make it unneeded.

### Configs with this platform's name

| File | Began from | Why its own |
|---|---|---|
| `App/PyUI/main-ui/devices/gkd/gkd350hultra-system.json` | `darkmoss/json/pixel2-darkmoss-system.json` (same content) | PyUI's defaults for a fresh card (`SYSTEM_JSON_DEFAULT`); the platform used to point at the Pixel 2's file. |
| `Emu/NDS/config/drastic-GKD350HUltra.cfg` (and `.bak`) | the Miniloong's | This pad's d-pad (b12-b15), touch press on L3. |
| `Emu/PSP/default_configs/SYSTEM/ppsspp-GKD350HUltra.ini`, `controls-GKD350HUltra.ini` | the E5 Plus's config, the H700 controls layout | The positional pad map, for PPSSPP 2.0 (SDL3) and 1.20.3 alike. |
| `Emu/SATURN/pad/keymap-GKD350HUltra.json`, `es-GKD350HUltra.xml` | the Miniloong layout | The d-pad on b12-b15; written by hand from the measured pad and checked on the device (spruce's generator for that folder doesn't know this platform folder: keep them when it regenerates). |
| `Emu/N64/mupen64plus/pad/InputAutoCfg-GKD350HUltra.ini` | the Anbernic one-stick layout | This pad's raw numbers. |
| `Emu/N64/remaps/Spruce-GKD350HUltra.rmp` | `Spruce-AnbernicXX640480OneStick.rmp` (same content) | The C buttons on face buttons for RetroArch's N64 cores under "Spruce (per device)": without a file named for this platform, `load_n64_controller_profile` leaves the cores' defaults (C on a right stick this device doesn't have). |
| `Emu/DC/default_configs/flycast/pads/GKD350HUltra/` | (own) | Positional A/B/X/Y, L1/R1 as the triggers (the Dreamcast pad has no other shoulder controls), L2/R2 as Z/C. |
| `Emu/ARCADE/advmame-GKD350HUltra.rc` | `advmame-Pixel2.rc` | AdvanceMAME reads a config named for the platform (`platform_path`) and has none to fall back on: without it, its own defaults. Only the joystick numbers differ from the Pixel 2's: the d-pad on buttons 13-16 and Menu on 11 (this pad's js0 order). |
| `RetroArch/platform/retroarch-GKD350HUltra.cfg.bak`, `RetroArch/.retroarch/autoconfig/linuxraw/gkd_atom_joypad.cfg` | (own) | This pad under RetroArch's linuxraw driver (no udevd). |
| `App/ButtonReader/devices/GKD350HUltra.json` | the Miniloong's layout | Button Reader's manifest: this device's controls, as measured on the unit. |
| `App/-FirmwareUpdate-/basedosUpdate.sh` | `baseosUpdate.sh` | BasedOS installs an update only when asked (a `.based` just left on the card isn't installed), so its updater runs `basedos-update request` before the reboot. Its own copy, so the BaseOS devices' updater is upstream's; `firmwareUpdate.sh` sends BasedOS (`/etc/basedos-release`) to it with one line, before the BaseOS line. |

## Where this platform still edits shared files, and why

Only where spruce has no per-platform mechanism, each change used by this platform alone:

- **Device lists** (`Emu/*/config.json`, `App/*/config.json`): `BASEDOS` added where a system or app is
  checked on the device. This is spruce's mechanism for listing. One system gets its own
  `Emulator_BASEDOS` list instead: NDS (no trngaje DraStic, built only for other boards). Media uses the same list as other devices
  (gvu by default, with the GVU browser launcher); gvu draws to the display itself and needs BasedOS 0.0.2 or later for an upright picture. gvu's d-pad does not seek here (L1/R1 do): spruce passes gvu no d-pad keys, and this pad's d-pad
  sends the d-pad button codes (544-547), the same as most dArkMoss devices on that list. PSP uses the same list as other devices (PPSSPP 2.0 by default, 1.20.3 as the
  older build); 2.0 carries its own SDL3 and needs BasedOS 0.0.2 or later to be turned upright, and shows sideways on older BasedOS. Saturn's `Emulator_64`, shared with oakMOSS, gets
  `dependsOn` 64-bit as the Flip's list has, so the 32-bit build shows only its own list; oakMOSS isn't
  in Saturn's `raBuild`, so PyUI treats the condition as met there.
- **Per-platform branches** spruce already has for other platforms: `helperFunctions.sh` (detection by
  `/etc/basedos-release`, `device_names`), `App/PyUI/launch.sh`, `App/AccentColor/launch.sh`,
  `App/PixelReader/launch.sh`, the DraStic, Flycast, Mupen, PPSSPP, ScummVM, AdvanceMAME,
  BigPEmu and GameTank launch functions (`emu/lib/*_functions.sh`; ScummVM, AdvanceMAME, BigPEmu and
  GameTank: spruce's SDL pad map, as for the Anbernics, which BasedOS's SDL needs to see this pad as a
  game controller at all), `firstboot.sh` (the platforms whose card unpacks `advmame.7z`),
  `App/-FirmwareUpdate-/firmwareUpdate.sh` (the line that sends BasedOS to its own updater).
- **Settings lists** (`Saves/spruce/spruce-config.json`): `GKD_350H_ULTRA` added to the Home button
  action's `devices`, spruce's mechanism for which settings a device shows.
- **`App/spruceBackup/spruceBackup.sh`**: this platform's DraStic config and settings in the backup list, so an
  update keeps them.
- **`emu/standard_launch.sh`'s PORTS arm** calls `run_basedos_port` for `PLATFORM_FAMILY` basedos: spruce
  has no per-platform hook for ports (the A30 has its own Emu system, A30PORTS, instead), so this one
  dispatch line is the minimum. For the maintainers to fold in as they see fit.
- **`platform/README.md`**: the BasedOS section.

## Put back to upstream's

- `darkmoss/dArkMossCommon.sh`, `h700/AnbernicXXCommon.sh`, `utils/sleep_functions.sh`,
  `runtimeHelper.sh`, and `utils/spruce_system_user.sh` removed: see the hooks above.
- `App/-FirmwareUpdate-/baseosUpdate.sh`: upstream's again; BasedOS has its own copy (above).
- **Mupen64Plus's Rice and Glide64mk2 plugins** (`Emu/N64/mupen64plus/*.so`): spruce's binaries, used by
  every device. They ignore the `M64P_VIEWPORT_Y` the Mupen launch arm sets, so N64 games under those two plugins
  sit at the bottom of this panel until spruceUI/mupen64plus-spruce pull request 4, which adds it, is merged and
  the plugins rebuilt.
- `Emu/SATURN/pad/README.md`: the note about this platform's hand-written pad files is in this file now
  (the table above).
