#!/bin/sh
# Install udev/hwdb quirks for HONOR FMB-P input devices and apply them now.
# Covers two phantom HID collections:
#   - FTSC1000 touchscreen: phantom KEY_MICMUTE
#   - GXT7863 touchpad: phantom KEY_BRIGHTNESSUP/DOWN
# Idempotent.
#
# Usage (as root):
#   sh setup-input.sh
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
RULE=99-honor-fmbp-input.rules
HWD_KEYBOARD=61-honor-fmbp-keyboard.hwdb
HWD_TOUCHPAD=61-honor-fmbp-touchpad.hwdb

if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run as root: sudo sh $0" >&2
    exit 1
fi

for f in "$DIR/$RULE" "$DIR/$HWD_KEYBOARD" "$DIR/$HWD_TOUCHPAD"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: missing $f" >&2
        exit 1
    fi
done

echo "==> installing udev rule"
install -m 0644 "$DIR/$RULE" "/etc/udev/rules.d/$RULE"

echo "==> installing hwdb entries"
install -m 0644 "$DIR/$HWD_KEYBOARD" "/etc/udev/hwdb.d/$HWD_KEYBOARD"
install -m 0644 "$DIR/$HWD_TOUCHPAD" "/etc/udev/hwdb.d/$HWD_TOUCHPAD"

echo "==> reloading udev and hwdb"
systemd-hwdb update
udevadm control --reload
udevadm trigger --action=change --subsystem-match=input

echo "==> inhibiting phantom HID collections for this boot"
for name in \
    "FTSC1000:00 2808:5662 UNKNOWN" \
    "GXT7863:00 27C6:01E0 UNKNOWN"
do
    found=0
    for d in /sys/class/input/input*; do
        [ -f "$d/name" ] || continue
        if [ "$(cat "$d/name")" = "$name" ]; then
            found=1
            echo 1 > "$d/inhibited"
            echo "    $(basename "$d"): inhibited=$(cat "$d/inhibited")  $name"
        fi
    done
    if [ "$found" -eq 0 ]; then
        echo "    NOTE: '$name' not present now; the hwdb/udev rule applies on next boot"
    fi
done

echo
echo "==> verify (input devices with the inhibit attribute)"
for d in /sys/class/input/input*; do
    [ -f "$d/inhibited" ] || continue
    printf '%s  inhibited=%s  %s\n' \
        "$(basename "$d")" "$(cat "$d/inhibited")" "$(cat "$d/name")"
done

echo
echo "Expected: both phantom collections show inhibited=1:"
echo "  FTSC1000:00 2808:5662 UNKNOWN  (mic mute)"
echo "  GXT7863:00 27C6:01E0 UNKNOWN   (brightness)"
echo "After reboot the hwdb keeps the Goodix brightness keys reserved even"
echo "when the collection is no longer inhibited."
echo "Then test the brightness slider and Fn+F2; Fn+F3 toggles the touchpad."
