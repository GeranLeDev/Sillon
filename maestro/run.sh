#!/usr/bin/env bash
# Lance le parcours Maestro depuis un état connu : efface les données d'usage de Sillon
# (playlists, likes, écoutes récentes, session de lecture) mais garde les mp3 de Documents.
# Sans ça, la session restaurée au lancement change ce que fait « Lecture » sur l'album,
# et chaque passage ajoute une playlist « Road trip » de plus.
#
# Usage : maestro/run.sh [UDID du simulateur, défaut : booted]
set -euo pipefail
DEVICE="${1:-booted}"
BUNDLE_ID="dev.geranle.sillon"
cd "$(dirname "$0")"

data="$(xcrun simctl get_app_container "$DEVICE" "$BUNDLE_ID" data)"
xcrun simctl terminate "$DEVICE" "$BUNDLE_ID" 2>/dev/null || true
rm -f "$data/Library/Application Support/Sillon/user.json"
# Passer par cfprefsd du simulateur : modifier le .plist directement ne vide pas son cache,
# et l'appli relirait l'ancienne session.
for key in session crossfade recentSearches playlistSort; do
  xcrun simctl spawn "$DEVICE" defaults delete "$data/Library/Preferences/$BUNDLE_ID" "$key" 2>/dev/null || true
done

# Paroles de test (texte original) pour « Houle » : vérifie la lecture des .lrc locaux.
cp fixtures/*.lrc "$data/Documents/"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"
args=(); [[ "$DEVICE" == "booted" ]] || args=(--device "$DEVICE")
for flow in parcours.yaml minuteur.yaml fondu.yaml radio.yaml recherche.yaml; do
  # Repartir d'une appli fermée pour chaque parcours.
  xcrun simctl terminate "$DEVICE" "$BUNDLE_ID" 2>/dev/null || true
  maestro ${args[@]+"${args[@]}"} test "$flow"
done
