#!/usr/bin/env bash
# Télécharge en mp3 chaque morceau d'une liste, puis le copie un par un dans Sillon.
#
# Une ligne par morceau dans le fichier :
#   https://www.youtube.com/watch?v=...     lien direct (vidéo ou playlist)
#   Artiste - Titre                         recherché sur YouTube (1er résultat)
#   Artistes ¦ Titre ¦ Album                export Spotify : recherché sur YouTube,
#                                           tags repris de Spotify
#   # commentaire                           ignoré, comme les lignes vides
#
# Usage :
#   scripts/yt-to-sillon.sh liste.txt                 télécharge seulement
#   scripts/yt-to-sillon.sh liste.txt --sim           + copie dans le simulateur démarré
#   scripts/yt-to-sillon.sh liste.txt --iphone NOM    + copie sur l'iPhone branché (nom ou UDID)
#   options : --out DOSSIER (défaut ~/Music/Sillon)
#             --playlist NOM    crée aussi la playlist NOM dans Sillon (fichier .m3u8)
#             --liked           ajoute les morceaux aux Titres likés de Sillon
#
# Prérequis : brew install yt-dlp ffmpeg. Pour --iphone : Sillon déjà installé
# depuis Xcode, iPhone branché (ou sur le même Wi-Fi) et déverrouillé.
set -euo pipefail

BUNDLE_ID="dev.geranle.sillon"
OUT="$HOME/Music/Sillon"
TARGET="none"
DEVICE=""
PLAYLIST=""
LIKED=0

usage() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

[[ $# -ge 1 ]] || usage 1
[[ "$1" == "-h" || "$1" == "--help" ]] && usage 0
LIST="$1"; shift
[[ -f "$LIST" ]] || { echo "Fichier introuvable : $LIST" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sim) TARGET="sim" ;;
    --iphone) TARGET="iphone"; DEVICE="${2:?nom ou UDID attendu après --iphone}"; shift ;;
    --out) OUT="${2:?dossier attendu}"; shift ;;
    --playlist) PLAYLIST="${2:?nom attendu après --playlist}"; shift ;;
    --liked) LIKED=1 ;;
    -h|--help) usage 0 ;;
    *) echo "Option inconnue : $1" >&2; usage 1 ;;
  esac
  shift
done

for tool in yt-dlp ffmpeg; do
  command -v "$tool" >/dev/null || { echo "$tool manquant : brew install $tool" >&2; exit 1; }
done
mkdir -p "$OUT"
FAILED="$OUT/echecs.txt"

SIM_DOCS=""
if [[ "$TARGET" == "sim" ]]; then
  SIM_DOCS="$(xcrun simctl get_app_container booted "$BUNDLE_ID" data 2>/dev/null)/Documents" \
    || { echo "Aucun simulateur démarré avec Sillon installé." >&2; exit 1; }
fi

copy_to_app() {
  local file="$1" name; name="$(basename "$file")"
  case "$TARGET" in
    sim) cp "$file" "$SIM_DOCS/" ;;
    iphone) xcrun devicectl device copy to --device "$DEVICE" --source "$file" \
              --destination "Documents/$name" --domain-type appDataContainer \
              --domain-identifier "$BUNDLE_ID" >/dev/null ;;
    none) return 0 ;;
  esac
  echo "   → copié dans Sillon : $name"
}

download() {
  # Écrit sur stdout le chemin de chaque mp3 créé (plusieurs pour une playlist).
  # Pochette : miniature YouTube recadrée en carré (png pour forcer la conversion,
  # YouTube la fournit parfois déjà en jpg et elle ne serait pas recadrée).
  # Une miniature 4:3 contient une vidéo 16:9 avec bandes noires : on les retire d'abord.
  yt-dlp "$1" \
    --no-playlist --quiet --no-warnings --no-simulate \
    --extract-audio --audio-format mp3 --audio-quality 0 \
    --parse-metadata "title:(?P<meta_artist>.+?) - (?P<meta_title>.+)" \
    --replace-in-metadata "meta_title,title" \
      '\s*[\(\[][^\)\]]*(official|officiel|clip|lyrics?|paroles|audio|video|vidéo|visuali[sz]er|hd|4k)[^\)\]]*[\)\]]' '' \
    --embed-metadata \
    --embed-thumbnail --convert-thumbnails png \
    --ppa "ThumbnailsConvertor+FFmpeg_o:-vf \"crop=iw:'if(lt(abs(iw/ih-4/3),0.01),iw*9/16,ih)',crop='min(iw,ih)':'min(iw,ih)'\"" \
    --download-archive "$OUT/.archive.txt" \
    --windows-filenames \
    -o "$OUT/%(meta_artist,artist,uploader)s - %(meta_title,track,title)s.%(ext)s" \
    --print after_move:filepath
}

# Nom de fichier sûr (sans / : * ? " < > | ni %), utilisé aussi dans le modèle yt-dlp.
safe_name() { printf '%s' "$1" | sed 's#[/\\:*?"<>|%]# #g; s/  */ /g; s/^ //; s/ $//'; }

# Remplace les tags d'un mp3 par ceux de Spotify, sans toucher au son ni à la pochette.
retag() {
  local f="$1" artists="$2" title="$3" album="$4" tmp="${1%.mp3}.retag.mp3"
  local extra=()
  [[ -n "$album" && "$album" != "?" ]] && extra=(-metadata "album=$album")
  ffmpeg -v error -y -i "$f" -map 0 -c copy -id3v2_version 3 -map_metadata -1 \
    -metadata "title=$title" -metadata "artist=$artists" -metadata "album_artist=${artists%%,*}" \
    ${extra[@]+"${extra[@]}"} "$tmp" && mv "$tmp" "$f"
}

PLAYLIST_ENTRIES=()
add_to_playlist() { PLAYLIST_ENTRIES+=("$(basename "$1")"); }

n=0; ok=0; ko=0
while IFS= read -r line || [[ -n "$line" ]]; do
  line="$(echo "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [[ -z "$line" || "$line" == \#* ]] && continue
  n=$((n + 1))
  echo "[$n] $line"

  if [[ "$line" == *" ¦ "* ]]; then
    # Ligne exportée de Spotify : artistes ¦ titre ¦ album
    artists="${line%% ¦ *}"; rest="${line#* ¦ }"; title="${rest%% ¦ *}"
    album=""; [[ "$rest" == *" ¦ "* ]] && album="${rest#* ¦ }"
    file="$OUT/$(safe_name "${artists%%,*} - $title").mp3"
    if [[ ! -f "$file" ]]; then
      if ! yt-dlp "ytsearch1:${artists%%,*} - $title audio" \
           --no-playlist --quiet --no-warnings \
           --extract-audio --audio-format mp3 --audio-quality 0 \
           --embed-thumbnail --convert-thumbnails png \
           --ppa "ThumbnailsConvertor+FFmpeg_o:-vf \"crop=iw:'if(lt(abs(iw/ih-4/3),0.01),iw*9/16,ih)',crop='min(iw,ih)':'min(iw,ih)'\"" \
           -o "${file%.mp3}.%(ext)s" </dev/null \
         || [[ ! -f "$file" ]] || ! retag "$file" "$artists" "$title" "$album"; then
        echo "   ✗ échec du téléchargement" >&2
        echo "$line" >> "$FAILED"; ko=$((ko + 1)); continue
      fi
      echo "   ✓ $(basename "$file")"
    else
      echo "   = déjà téléchargé"
    fi
    add_to_playlist "$file"
    if copy_to_app "$file"; then ok=$((ok + 1)); else
      echo "   ✗ copie impossible" >&2; echo "$line" >> "$FAILED"; ko=$((ko + 1))
    fi
    continue
  fi

  if [[ "$line" =~ ^https?:// ]]; then query="$line"; else query="ytsearch1:$line"; fi
  if ! files="$(download "$query" </dev/null)"; then
    echo "   ✗ échec du téléchargement" >&2
    echo "$line" >> "$FAILED"; ko=$((ko + 1)); continue
  fi
  if [[ -z "$files" ]]; then
    echo "   = déjà téléchargé, ignoré"; continue
  fi
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    echo "   ✓ $(basename "$f")"
    add_to_playlist "$f"
    if copy_to_app "$f"; then ok=$((ok + 1)); else
      echo "   ✗ copie impossible" >&2; echo "$line" >> "$FAILED"; ko=$((ko + 1))
    fi
  done <<< "$files"
done < "$LIST"

# Fichier de playlist lu par Sillon : liste ordonnée des mp3 (même dossier).
if [[ ( -n "$PLAYLIST" || $LIKED -eq 1 ) && ${#PLAYLIST_ENTRIES[@]} -gt 0 ]]; then
  name="${PLAYLIST:-Titres likés}"
  m3u="$OUT/$(safe_name "$name").m3u8"
  {
    echo "#EXTM3U"
    echo "#PLAYLIST:$name"
    [[ $LIKED -eq 1 ]] && echo "#SILLON-LIKED"
    printf '%s\n' "${PLAYLIST_ENTRIES[@]}"
  } > "$m3u"
  echo "Playlist « $name » : ${#PLAYLIST_ENTRIES[@]} titre(s)"
  copy_to_app "$m3u" || echo "   ✗ copie de la playlist impossible" >&2
fi

echo
echo "Terminé : $ok morceau(x) ajouté(s), $ko échec(s). Fichiers dans $OUT"
[[ $ko -eq 0 ]] || echo "Lignes en échec : $FAILED (relance le script avec ce fichier)"
[[ "$TARGET" == "none" ]] && echo "Pour les ajouter : Finder → iPhone → Fichiers → glisse-les sur Sillon, ou relance avec --sim / --iphone."
exit 0
