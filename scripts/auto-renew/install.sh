#!/usr/bin/env bash
# Installe la réinstallation automatique de Sillon (tâche launchd de l'utilisateur).
#
# Usage : scripts/auto-renew/install.sh "Nom de l'iPhone" EQUIPE
#   EQUIPE : identifiant d'équipe Apple (Xcode → Réglages → Comptes, ex. « Personal Team »).
# Désinstaller : scripts/auto-renew/install.sh --uninstall
set -euo pipefail

LABEL="dev.geranle.sillon.renew"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
CONFIG="$HOME/.config/sillon-renew.env"
STATE="$HOME/Library/Application Support/Sillon-renew"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  echo "Réinstallation automatique désactivée (réglages gardés dans $CONFIG)."
  exit 0
fi

DEVICE="${1:?nom du téléphone attendu (voir xcrun devicectl list devices)}"
TEAM="${2:?identifiant de team Apple attendu}"

mkdir -p "$(dirname "$CONFIG")" "$(dirname "$PLIST")" "$STATE"
# Copie du script hors du dépôt : changer de branche ne casse pas la tâche.
cp "$HERE/renew.sh" "$STATE/renew.sh"
cat > "$CONFIG" <<EOF
DEVICE="$DEVICE"
TEAM="$TEAM"
REPO="$REPO"
EOF

# Vérifie toutes les 3 heures (rapide quand il n'y a rien à faire) et à l'ouverture de session.
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$STATE/renew.sh</string></array>
  <key>StartInterval</key><integer>10800</integer>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Réinstallation automatique active pour « $DEVICE »."
echo "Journal : ~/Library/Logs/sillon-renew.log — test immédiat : bash \"$STATE/renew.sh\" --force"
