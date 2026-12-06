#!/usr/bin/env bash
# Réinstalle Sillon sur l'iPhone avant que la signature gratuite (7 jours) n'expire.
#
# Lancé plusieurs fois par jour par launchd (voir install.sh). Ne fait rien tant que
# l'expiration est à plus de RENEW_DAYS jours. Sinon : recompile la branche develop
# locale avec un profil neuf et l'installe par câble ou en Wi-Fi (même réseau que le Mac).
# Les musiques et playlists de l'appli sont conservées.
#
# Usage : scripts/auto-renew/renew.sh [--force]
# Réglages : ~/.config/sillon-renew.env (DEVICE, TEAM, REPO, RENEW_DAYS).
set -euo pipefail

CONFIG="$HOME/.config/sillon-renew.env"
STATE="$HOME/Library/Application Support/Sillon-renew"
LOG="$HOME/Library/Logs/sillon-renew.log"
BUNDLE_ID="dev.geranle.sillon"
RENEW_DAYS=2
FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

[[ -f "$CONFIG" ]] || { echo "Réglages manquants : $CONFIG (lance install.sh)" >&2; exit 1; }
# shellcheck source=/dev/null
source "$CONFIG"
: "${DEVICE:?DEVICE manquant dans $CONFIG}" "${TEAM:?TEAM manquant dans $CONFIG}" "${REPO:?REPO manquant dans $CONFIG}"

mkdir -p "$STATE" "$(dirname "$LOG")"
exec >>"$LOG" 2>&1
log() { echo "$(date '+%F %T') $*"; }
notify() { osascript -e "display notification \"$1\" with title \"Sillon\"" >/dev/null 2>&1 || true; }

# Date d'expiration du profil actuellement installé (mémorisée à chaque installation).
expiry_file="$STATE/expiry"
now=$(date +%s)
if [[ $FORCE -eq 0 && -f "$expiry_file" ]]; then
  expiry=$(cat "$expiry_file")
  if (( expiry - now > RENEW_DAYS * 86400 )); then
    exit 0   # rien à faire, pas de ligne de log
  fi
fi

log "Renouvellement : expiration $( [[ -f $expiry_file ]] && date -r "$(cat "$expiry_file")" '+%F %T' || echo inconnue)"

# L'iPhone doit être joignable (câble ou Wi-Fi). Sinon on réessaiera au prochain passage.
if ! xcrun devicectl list devices 2>/dev/null | grep -F "$DEVICE" | grep -qiE 'connected|available'; then
  log "iPhone « $DEVICE » introuvable : nouvel essai plus tard"
  if [[ -f "$expiry_file" ]] && (( $(cat "$expiry_file") - now < 86400 )); then
    notify "Sillon expire bientôt : connecte ton iPhone au même Wi-Fi que le Mac."
  fi
  exit 0
fi

# Copie de travail dédiée sur la branche develop locale : ne touche pas au dépôt en cours d'édition.
src="$STATE/src"
if [[ ! -d "$src/.git" && ! -f "$src/.git" ]]; then
  git -C "$REPO" worktree add --detach "$src" develop >/dev/null
fi
git -C "$src" checkout -q --detach develop

# Un profil gratuit vaut 7 jours : on retire celui de Sillon pour qu'Xcode en crée un neuf.
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
for p in "$profiles"/*.mobileprovision; do
  [[ -f "$p" ]] || continue
  if security cms -D -i "$p" 2>/dev/null | grep -q "$TEAM.$BUNDLE_ID"; then rm -f "$p"; fi
done

app="$STATE/build/Build/Products/Debug-iphoneos/Sillon.app"
if ! xcodebuild -project "$src/Sillon.xcodeproj" -scheme Sillon -destination "generic/platform=iOS" \
     -derivedDataPath "$STATE/build" -allowProvisioningUpdates \
     DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build -quiet; then
  log "Échec de la compilation"
  notify "Renouvellement de Sillon impossible (compilation). Voir ~/Library/Logs/sillon-renew.log"
  exit 1
fi

if ! xcrun devicectl device install app --device "$DEVICE" "$app" >/dev/null; then
  log "Échec de l'installation (iPhone verrouillé ou hors Wi-Fi ?) : nouvel essai plus tard"
  notify "Sillon n'a pas pu être réinstallé. Déverrouille ton iPhone, nouvel essai plus tard."
  exit 1
fi

new_expiry=$(security cms -D -i "$app/embedded.mobileprovision" | plutil -extract ExpirationDate raw -o - -)
date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$new_expiry" +%s > "$expiry_file"
log "Réinstallé, valable jusqu'au $new_expiry"
notify "Sillon réinstallé, valable jusqu'au $(date -r "$(cat "$expiry_file")" '+%d/%m')."
