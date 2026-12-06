#!/bin/sh
# Install and start the v2rayA StatusNotifierItem tray indicator for the current
# desktop user. No root required. Idempotent.
#
# Usage (as the desktop user, NOT with sudo):
#   sh setup-v2raya-tray.sh
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BIN="${HOME}/.local/bin/v2raya-tray"
UNIT_DIR="${HOME}/.config/systemd/user"
UNIT="${UNIT_DIR}/v2raya-tray.service"

if [ "$(id -u)" -eq 0 ]; then
    echo "ERROR: run as the desktop user, not root: sh $0" >&2
    exit 1
fi

for f in "$DIR/v2raya-tray" "$DIR/v2raya-tray.service"; do
    if [ ! -f "$f" ]; then
        echo "ERROR: missing $f" >&2
        exit 1
    fi
done

echo "==> installing tray indicator"
install -d "$(dirname "$BIN")" "$UNIT_DIR"
install -m 0755 "$DIR/v2raya-tray" "$BIN"
install -m 0644 "$DIR/v2raya-tray.service" "$UNIT"

echo "==> enabling and starting user service"
systemctl --user daemon-reload
systemctl --user enable --now v2raya-tray.service

echo
systemctl --user --no-pager status v2raya-tray.service || true
cat <<'EOF'

If the icon is not visible, pin it in the system tray:
  right-click the tray -> Configure System Tray -> Entries -> v2rayA -> Always shown

The StatusNotifierItem id is "v2raya-tray" (also used in the Plasma config key
shownItems). Left click opens http://127.0.0.1:2017; right click opens the menu.
EOF
