#!/bin/bash
# Kompletné odinštalovanie. Spúšťaj cez: sudo ./uninstall.sh
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "❌ Spusti cez sudo: sudo $0"; exit 1; }

USER_NAME="${SUDO_USER:-$(stat -f '%Su' /dev/console)}"
USER_HOME="$(dscl . -read "/Users/$USER_NAME" NFSHomeDirectory | awk '{print $2}')"
USER_UID="$(id -u "$USER_NAME")"
DAEMON="io.github.yeshihellocode.lidwake.watchdog"
AGENT="io.github.yeshihellocode.lidwake.menu"

/usr/bin/pmset -a disablesleep 0 2>/dev/null || true

launchctl bootout "gui/$USER_UID/$AGENT" 2>/dev/null || true
launchctl bootout system "/Library/LaunchDaemons/$DAEMON.plist" 2>/dev/null || true

rm -rf /Applications/LidWake.app
rm -f "/Library/LaunchDaemons/$DAEMON.plist" \
      "$USER_HOME/Library/LaunchAgents/$AGENT.plist" \
      /usr/local/bin/lidwake /usr/local/bin/lidwake-thermal \
      /etc/sudoers.d/lidwake \
      /var/run/lidwake.state /var/run/lidwake.thermal \
      /var/log/lidwake.log /var/log/lidwake.err.log

echo "✅ lidwake odinštalovaný, uspávanie vrátené do normálu."
