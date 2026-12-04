#!/usr/bin/env bash
# Recette guidée au lecteur d'écran : filme tout l'écran avec la voix de VoiceOver
# (sortie multiple → BlackHole), pendant que le recette.mjs de /recette-pr tourne en mode guide.
# Usage, depuis ../review-pr-N :
#   voiceover.sh --check                                  vérifie la configuration du Mac
#   voiceover.sh tmp/recette/scenario.mjs [options recette.mjs]   (--base-url, --out…)
# Produit tmp/recette/recette-voiceover.mp4 et tmp/recette/parole.txt (plages où VoiceOver parle).
set -uo pipefail

RECETTE="$(cd "$(dirname "$0")/../recette-pr" && pwd)/recette.mjs"   # le runner de /recette-pr
AUDIO="${RECETTE_AUDIO_DEVICE:-BlackHole 2ch}"
ECRAN="${RECETTE_ECRAN:-Capture screen 0}"

check() {
  local ok=0
  echo "Configuration VoiceOver de la recette :"
  if system_profiler SPAudioDataType 2>/dev/null | grep -q "$AUDIO:"; then
    echo "  ✓ pilote audio « $AUDIO »"
  else
    echo "  ✗ pas de « $AUDIO » : brew install blackhole-2ch, puis redémarrer le Mac"; ok=1
  fi
  if system_profiler SPAudioDataType 2>/dev/null | grep -qiE "sortie multiple|multi-output"; then
    echo "  ✓ appareil à sorties multiples"
  else
    echo "  ✗ pas d'appareil à sorties multiples (Configuration audio et MIDI > + > casque + $AUDIO)"; ok=1
  fi
  # L'appareil peut exister mais être inutilisable : son appareil principal (un casque) débranché, il ne
  # transmet plus rien et VoiceOver parle dans le vide. On envoie un son et on écoute BlackHole.
  # `say -a` ne liste pas l'appareil à sorties multiples ; ffmpeg le voit, sans nom (UID AMS2_StackedOutput).
  local id; id="$(ffmpeg -hide_banner -f lavfi -i anullsrc -t 0.1 -f audiotoolbox -list_devices true - 2>&1 \
    | grep -iE "StackedOutput|sortie multiple|multi-output" | sed -nE 's/.*\[([0-9]+)\].*/\1/p' | head -1)"
  if [ -z "$id" ]; then
    echo "  ✗ appareil à sorties multiples indisponible : son appareil principal est sans doute débranché (Configuration audio et MIDI : cocher les haut-parleurs et en faire l'appareil principal)"; ok=1
  else
    local wav; wav="$(mktemp -t recette-son).wav"
    ffmpeg -hide_banner -loglevel error -y -f avfoundation -i ":$AUDIO" -t 4 "$wav" & local rec=$!
    sleep 1; ffmpeg -hide_banner -loglevel error -f lavfi -i "sine=f=440:d=2" -f audiotoolbox -audio_device_index "$id" - ; wait $rec
    if ffmpeg -hide_banner -i "$wav" -af volumedetect -f null - 2>&1 | LC_ALL=C awk '/max_volume/ { exit !($5 > -60) }'; then
      echo "  ✓ le son de l'appareil à sorties multiples arrive dans $AUDIO"
    else
      echo "  ✗ rien n'arrive dans $AUDIO depuis l'appareil à sorties multiples : $AUDIO doit y être coché"; ok=1
    fi
    rm -f "$wav"
  fi
  local png; png="$(mktemp -t recette-ecran).png"
  if screencapture -x "$png" 2>/dev/null; then
    echo "  ✓ enregistrement de l'écran autorisé pour ce terminal"
  else
    echo "  ✗ enregistrement de l'écran refusé : Réglages Système > Confidentialité > Enregistrement de l'écran, cocher le terminal, puis le quitter (⌘Q) et le rouvrir"; ok=1
  fi
  rm -f "$png"
  command -v ffmpeg >/dev/null && echo "  ✓ ffmpeg" || { echo "  ✗ ffmpeg absent : brew install ffmpeg"; ok=1; }
  # Sortie de VoiceOver : « Sortie par défaut » ne passe par BlackHole que si la sortie du Mac est l'appareil à sorties multiples.
  local vo; vo="$(defaults read com.apple.VoiceOver4/default SCRCategories_SCRCategorySystemWide_SCRAudioOutputSelectorDeviceName 2>/dev/null)"
  local defaut; defaut="$(system_profiler SPAudioDataType 2>/dev/null | awk '/^        [^ ].*:$/ { nom = $0 } /Default Output Device: Yes/ { print nom }')"
  if echo "$vo" | grep -qiE "StackedOutput|sortie multiple|multi-output" \
     || { [ "$vo" = "SCRAudioOutputSelectorDefaultOutput" ] && echo "$defaut" | grep -qiE "sortie multiple|multi-output"; }; then
    echo "  ✓ VoiceOver parle sur l'appareil à sorties multiples"
  elif [ "$vo" = "SCRAudioOutputSelectorDefaultOutput" ]; then
    echo "  ✗ VoiceOver parle sur la sortie par défaut ($(echo "$defaut" | sed 's/^ *//; s/:$//')) : la vidéo serait muette."
    echo "    Utilitaire VoiceOver (⌃⌥F8) > Son > Périphérique de sortie = l'appareil à sorties multiples"; ok=1
  else
    echo "  ? sortie de VoiceOver « ${vo:-inconnue} » : vérifier qu'elle est l'appareil à sorties multiples (Utilitaire VoiceOver > Son)"
  fi
  echo "  ? à vérifier à la main, Utilitaire VoiceOver : Effets visuels > panneau des sous-titres affiché"
  echo "    (le texte dit par VoiceOver apparaît dans la vidéo)"
  return $ok
}

if [ "${1:-}" = "--check" ]; then check; exit $?; fi
SCENARIO="${1:?usage: voiceover.sh --check | voiceover.sh <scenario.mjs> [options recette.mjs]}"; shift
etat="$(check)" || { echo "$etat"; exit 1; }

DIR="$(dirname "$SCENARIO")"
VIDEO="$DIR/recette-voiceover.mp4"   # hors du dossier de résultats, que recette.mjs vide au départ
PAROLE="$DIR/parole.txt"

# nv12 : avfoundation refuse yuv420p en entrée ; SIGINT à la fin pour un mp4 finalisé.
ffmpeg -hide_banner -loglevel error -y -f avfoundation -pixel_format nv12 -framerate 30 -capture_cursor 1 \
  -i "$ECRAN:$AUDIO" -c:v libx264 -preset veryfast -pix_fmt yuv420p -vf "scale=1280:-2" \
  -af "aresample=async=1:first_pts=0" -c:a aac "$VIDEO" 2> >(grep -v NSKVONotifying >&2) &
FFMPEG=$!

node "$RECETTE" "$SCENARIO" --mode guide --out "$DIR/resultats-voiceover" "$@"

kill -INT "$FFMPEG"; wait "$FFMPEG"

# Plages de parole : ce sont les instants à regarder pour lire les sous-titres de VoiceOver.
# Un silence qui court jusqu'à la fin du fichier n'est pas suivi de parole : sans la durée, une piste muette en afficherait.
DUREE="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$VIDEO")"
ffmpeg -hide_banner -i "$VIDEO" -vn -af silencedetect=n=-50dB:d=1 -f null - 2>&1 \
  | sed -nE 's/.*silence_(start|end): ([0-9.]+).*/\1 \2/p' \
  | LC_ALL=C awk -v duree="$DUREE" 'BEGIN { debut = 0; parle = 1 }
         $1 == "start" { if (parle && $2 > debut + 0.3) printf "parole %6.1f s → %6.1f s\n", debut, $2; parle = 0 }
         $1 == "end" { debut = $2; parle = 1 }
         END { if (parle && duree > debut + 0.3) printf "parole %6.1f s → fin\n", debut }' > "$PAROLE"
echo "vidéo : $VIDEO"
echo "parole : $PAROLE"
[ -s "$PAROLE" ] || echo "⚠ aucune parole détectée : VoiceOver n'a pas été activé, ou sa sortie ne passe pas par $AUDIO. Les sous-titres restent lisibles dans la vidéo."
