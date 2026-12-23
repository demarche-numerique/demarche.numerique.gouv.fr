#!/bin/zsh
# Tourne DANS la VM, lancé par l'agent invité de Tart (vm.sh filmer) : lui seul a le droit de capter le son.
# Filme l'écran avec ffmpeg et prend le son avec sox : ffmpeg perd les deux tiers des échantillons audio
# de la VM. Chaque piste note son heure de départ ; voix-serveur.mjs les assemble à l'arrêt (finFilm).
# Usage : filmer.sh <base>   →   <base>.mkv, <base>.wav, <base>.son-debut, <base>.image-debut
set -u
base="${1:?usage: filmer.sh <base>}"
PATH="/opt/homebrew/bin:$PATH"
MAX=1500   # même oublié, un film s'arrête de lui-même
heure() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
rm -f "$base.mkv" "$base.wav" "$base.son-debut" "$base.image-debut"
heure > "$base.son-debut"
sox -q -t coreaudio "BlackHole 2ch" -c 1 -r 48000 "$base.wav" trim 0 "$MAX" &
son=$!
# ffmpeg met environ une seconde à ouvrir l'écran : l'image commence quand il annonce sa sortie.
ffmpeg -hide_banner -nostats -nostdin -y -f avfoundation -capture_cursor 1 -framerate 15 -i "0:none" \
  -t "$MAX" -c:v libx264 -preset veryfast -crf 30 -pix_fmt yuv420p "$base.mkv" 2>&1 | while IFS= read -r ligne; do
    case "$ligne" in Output\ \#0*) heure > "$base.image-debut" ;; esac
    print -u2 -- "$ligne"
  done
kill -INT $son 2>/dev/null; wait $son
