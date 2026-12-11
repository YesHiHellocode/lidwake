#!/bin/bash
# Inštalátor lidwake + LidWake.app. Spúšťaj cez: sudo ./install.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "❌ Spusti cez sudo: sudo $0"; exit 1; }

SRC="$(cd "$(dirname "$0")" && pwd)"
USER_NAME="${SUDO_USER:-$(stat -f '%Su' /dev/console)}"
USER_HOME="$(dscl . -read "/Users/$USER_NAME" NFSHomeDirectory | awk '{print $2}')"
USER_UID="$(id -u "$USER_NAME")"
DAEMON="io.github.yeshihellocode.lidwake.watchdog"
AGENT="io.github.yeshihellocode.lidwake.menu"

echo "→ Inštalujem pre používateľa: $USER_NAME"

# 1) CLI ---------------------------------------------------------------------
install -o root -g wheel -m 755 "$SRC/lidwake" /usr/local/bin/lidwake
echo "✅ /usr/local/bin/lidwake"

# 1b) teplotny helper -------------------------------------------------------
TMPD="$(mktemp -d)"
swiftc -O -swift-version 5 -o "$TMPD/lidwake-thermal" "$SRC/thermal.swift"
install -o root -g wheel -m 755 "$TMPD/lidwake-thermal" /usr/local/bin/lidwake-thermal
rm -rf "$TMPD"
echo "✅ /usr/local/bin/lidwake-thermal (teplotná ochrana)"

# 2) sudoers — aby appka aj CLI nepýtali heslo -------------------------------
SUDOERS=/etc/sudoers.d/lidwake
printf '%s ALL=(root) NOPASSWD: /usr/local/bin/lidwake\n' "$USER_NAME" > "$SUDOERS"
chown root:wheel "$SUDOERS"
chmod 440 "$SUDOERS"
if ! visudo -c -f "$SUDOERS" >/dev/null; then
  rm -f "$SUDOERS"
  echo "❌ sudoers súbor neprešiel validáciou, odstránený."
  exit 1
fi
echo "✅ $SUDOERS (bez hesla)"

# 3) watchdog LaunchDaemon ---------------------------------------------------
install -o root -g wheel -m 644 "$SRC/$DAEMON.plist" "/Library/LaunchDaemons/$DAEMON.plist"
launchctl bootout system "/Library/LaunchDaemons/$DAEMON.plist" 2>/dev/null || true
launchctl bootstrap system "/Library/LaunchDaemons/$DAEMON.plist"
echo "✅ watchdog beží (kontrola každých 30 s)"

touch /var/log/lidwake.log && chmod 644 /var/log/lidwake.log

# 4) menu bar appka ----------------------------------------------------------
if [ ! -d "$SRC/menubar/LidWake.app" ]; then
  echo "→ LidWake.app ešte nie je postavená, staviam…"
  sudo -u "$USER_NAME" "$SRC/menubar/build.sh"
fi
rm -rf /Applications/LidWake.app
cp -R "$SRC/menubar/LidWake.app" /Applications/LidWake.app
chown -R "$USER_NAME":staff /Applications/LidWake.app
echo "✅ /Applications/LidWake.app"

# 5) auto-štart po prihlásení ------------------------------------------------
AGENT_DIR="$USER_HOME/Library/LaunchAgents"
mkdir -p "$AGENT_DIR"
cat > "$AGENT_DIR/$AGENT.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$AGENT</string>
	<key>ProgramArguments</key>
	<array>
		<string>/Applications/LidWake.app/Contents/MacOS/lidwake-menu</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
</dict>
</plist>
PLIST
chown "$USER_NAME":staff "$AGENT_DIR/$AGENT.plist"
chmod 644 "$AGENT_DIR/$AGENT.plist"

# Pozor: gui/ doménu nemožno bootstrapovať priamo z root kontextu
# (launchctl vráti "Bootstrap failed: 5: Input/output error").
# Musí to prebehnúť v session používateľa — na to je `launchctl asuser`.
as_user() { launchctl asuser "$USER_UID" sudo -u "$USER_NAME" launchctl "$@"; }

as_user bootout "gui/$USER_UID/$AGENT" 2>/dev/null || true
if as_user bootstrap "gui/$USER_UID" "$AGENT_DIR/$AGENT.plist" 2>/dev/null; then
  echo "✅ ikona v menu bare beží a naštartuje sa po prihlásení"
else
  echo "⚠️  LaunchAgent sa nepodarilo zaregistrovať automaticky."
  echo "    Dokonči to jedným príkazom BEZ sudo:"
  echo "      launchctl bootstrap gui/\$(id -u) ~/Library/LaunchAgents/$AGENT.plist"
fi

echo
echo "Hotovo. Pozri hore vpravo v menu bare — má tam byť 💤"
echo
echo "Alebo z terminálu:"
echo "  lidwake 2h"
echo "  lidwake status"
echo "  lidwake off"
