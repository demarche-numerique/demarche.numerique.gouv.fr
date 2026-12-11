#!/usr/bin/env bash
# VM macOS (Tart) où tournent les passes au lecteur d'écran : rien ne se configure sur l'hôte.
# Une VM par cas : RECETTE_VM=<nom du cas> choisit le clone (défaut : « defaut »). Deux au plus à la fois.
# Usage (revue.sh s'en sert ; à la main pour installer ou retoucher l'image, voir README.md) :
#   vm.sh creer                 clone a11y-base en a11y-voiceover, règle l'écran, dépose la clé SSH
#   vm.sh retoucher             clone l'image figée en a11y-voiceover et la démarre, pour la reconfigurer
#   vm.sh configurer            joue configurer-invite.sh dans la VM de travail
#   vm.sh figer                 arrête a11y-voiceover et la clone en a11y-voiceover-pret
#   vm.sh demarrer [vm]         démarre le clone jetable du cas (a11y-run-<nom>) depuis l'image figée
#   vm.sh ssh <commande…>       exécute une commande dans la VM du cas (zsh de connexion)
#   vm.sh lecteur <cdp> <port…> session du lecteur d'écran (voix-serveur.mjs), ports de l'hôte tunnelés ; pour voix.mjs
#   vm.sh filmer <base>         filme l'écran et prend le son de la VM (filmer.sh par l'agent invité) ; pour voix.mjs
#   vm.sh rapatrier <nom> <destination>   déplace un fichier du dossier partagé de la VM vers l'hôte
#   vm.sh arreter               arrête la VM du cas et supprime son clone jetable
set -euo pipefail

BASE="${RECETTE_VM_BASE:-a11y-base}"
TRAVAIL="a11y-voiceover"
PRET="a11y-voiceover-pret"
NOM="${RECETTE_VM:-defaut}"
RUN="a11y-run-$NOM"                                  # clone jetable : chaque recette repart de l'image figée
SKILLS="$(cd "$(dirname "$0")/../.." && pwd)"
DEPOT="$(cd "$SKILLS/../.." && pwd)"                 # tmp/ du dépôt du skill : ignoré par git
PARTAGE="${RECETTE_VM_PARTAGE:-$DEPOT/tmp/vm/$NOM}"    # visible dans l'invité sous /Volumes/My Shared Files/recette
CLE="${RECETTE_VM_CLE:-$DEPOT/tmp/vm-cle/id_ed25519}"   # clé dédiée, hors du dossier partagé
ETAT="${TMPDIR:-/tmp}/recette-vm-$NOM"

en_cours() { cat "$ETAT" 2>/dev/null || { echo "✗ aucune VM démarrée par vm.sh pour « $NOM »" >&2; exit 1; }; }
actives() { tart list --format json | tr -d '\n ' | grep -o '{[^}]*}' | grep '"Running":true' | sed 's/.*"Name":"\([^"]*\)".*/\1/' || true; }
tourne() { actives | grep -qx "$1"; }
dans_vm() {  # IdentitiesOnly : sans lui l'agent SSH propose toutes ses clés et la VM coupe avant la bonne
  ssh -i "$CLE" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=no \
      -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "admin@$(tart ip "$(en_cours)")" "$@"
}
attendre() { for _ in $(seq 1 60); do dans_vm true 2>/dev/null && return 0; sleep 3; done; echo "✗ la VM ne répond pas en SSH" >&2; exit 1; }
# macOS n'autorise que deux VM macOS à la fois : pas de file d'attente ici, c'est l'agent qui orchestre.
place_libre() {
  local actives; actives="$(actives | tr '\n' ' ')"
  if [ "$(echo "$actives" | wc -w)" -ge 2 ]; then
    echo "✗ deux VM macOS tournent déjà ($actives) : macOS n'en autorise pas une troisième. Attends la fin d'une revue (vm.sh arreter), puis relance." >&2; exit 1
  fi
}
lancer() {
  place_libre; mkdir -p "$PARTAGE"; echo "$1" > "$ETAT"
  # --no-audio : la voix de VoiceOver ne sort pas sur les haut-parleurs de l'hôte (RECETTE_VM_SON=1 pour l'entendre).
  local son=(--no-audio); [ -n "${RECETTE_VM_SON:-}" ] && son=()
  nohup tart run "$1" ${son[@]+"${son[@]}"} --dir="recette:$PARTAGE" --dir="skills:$SKILLS:ro" >/dev/null 2>&1 &
  attendre
}

case "${1:-}" in
  creer)
    mkdir -p "$(dirname "$CLE")"; [ -f "$CLE" ] || ssh-keygen -q -t ed25519 -N '' -C recette-vm -f "$CLE"
    place_libre
    tart clone "$BASE" "$TRAVAIL"
    tart set "$TRAVAIL" --cpu 4 --memory 8192 --display 1600x1000
    mkdir -p "$PARTAGE"; echo "$TRAVAIL" > "$ETAT"
    nohup tart run "$TRAVAIL" --no-audio --dir="recette:$PARTAGE" --dir="skills:$SKILLS:ro" >/dev/null 2>&1 &
    # Premier contact par l'agent invité de Tart, le temps de déposer la clé ; tout le reste passe par SSH,
    # seul client auquel Guidepup donne le droit de piloter VoiceOver.
    for _ in $(seq 1 60); do tart exec "$TRAVAIL" true 2>/dev/null && break; sleep 3; done
    tart exec "$TRAVAIL" /bin/zsh -c "mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '$(cat "$CLE.pub")' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && sync"
    attendre; echo "✓ $TRAVAIL démarrée ; suite : vm.sh configurer" ;;
  retoucher)
    # Repart de l'image figée : les autorisations déjà accordées dans la VM sont conservées.
    tart delete "$TRAVAIL" 2>/dev/null || true; tart clone "$PRET" "$TRAVAIL"
    lancer "$TRAVAIL"; echo "✓ $TRAVAIL démarrée depuis $PRET ; suite : vm.sh configurer, puis vm.sh figer" ;;
  demarrer)
    if [ -n "${2:-}" ]; then lancer "$2"
    elif [ -f "$ETAT" ] && tourne "$(cat "$ETAT")"; then echo "✓ $(en_cours) tourne déjà"; exit 0
    else
      place_libre
      tart delete "$RUN" 2>/dev/null || true; tart clone "$PRET" "$RUN"
      # Sans --no-display-refit, l'écran de l'invité se cale sur la fenêtre de Tart (1024×768) et rogne le panneau.
      tart set "$RUN" --display 1600x1000 --no-display-refit
      lancer "$RUN"
    fi
    echo "✓ $(en_cours) démarrée ($(tart ip "$(en_cours)"))" ;;
  configurer)
    dans_vm 'zsh -lc "\"/Volumes/My Shared Files/skills/recette-pr-a11y/vm/configurer-invite.sh\""' ;;
  figer)
    # Extinction propre : un `tart stop` sec a déjà perdu des écritures récentes de l'invité.
    echo "$TRAVAIL" > "$ETAT"
    dans_vm 'osascript -e "tell application \"VoiceOver\" to quit" 2>/dev/null; pkill -f "Chrome for Testing" 2>/dev/null; sync; sudo shutdown -h now' || true
    for _ in $(seq 1 40); do tourne "$TRAVAIL" || break; sleep 3; done
    tart stop "$TRAVAIL" 2>/dev/null || true; rm -f "$ETAT"
    tart delete "$PRET" 2>/dev/null || true
    tart clone "$TRAVAIL" "$PRET"; echo "✓ $PRET figée" ;;
  lecteur)
    shift; cdp="${1:?usage: vm.sh lecteur <port cdp> <ports applicatifs…>}"; shift
    # -R : l'application de l'hôte apparaît dans la VM sous le même localhost:port, sans quitter la boucle locale.
    tunnels=(-L "$cdp:127.0.0.1:$cdp"); for p in "$@"; do tunnels+=(-R "$p:localhost:$p"); done
    # Les scripts de l'invité partent par SSH : le dossier partagé ne montre pas toujours un fichier remplacé sur l'hôte.
    dans_vm 'mkdir -p ~/a11y/vm' </dev/null   # sans quoi il avalerait la première commande destinée au serveur
    for f in voix-serveur.mjs filmer.sh; do dans_vm "cat > ~/a11y/vm/$f" < "$(dirname "$0")/$f"; done
    exec ssh -i "$CLE" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o LogLevel=ERROR -o ExitOnForwardFailure=yes "${tunnels[@]}" "admin@$(tart ip "$(en_cours)")" \
      'zsh -lc "cd ~/a11y && exec node vm/voix-serveur.mjs"' ;;
  ssh) shift; dans_vm "zsh -lc $(printf '%q' "$*")" ;;
  filmer)
    # Par l'agent invité de Tart, pas par SSH : dans l'image, lui seul a le droit de capter le son.
    # Le script est celui que `vm.sh lecteur` a déposé dans la VM.
    exec tart exec "$(en_cours)" /bin/zsh /Users/admin/a11y/vm/filmer.sh "${2:?usage: vm.sh filmer <base dans la VM>}" ;;
  rapatrier)
    mv "$PARTAGE/${2:?usage: vm.sh rapatrier <nom> <destination>}" "${3:?}" ;;
  arreter)
    vm="$(en_cours)"; tart stop "$vm" 2>/dev/null || true; rm -f "$ETAT"
    [ "$vm" = "$RUN" ] && tart delete "$RUN" 2>/dev/null || true
    echo "✓ $vm arrêtée" ;;
  *) sed -n '2,15p' "$0"; exit 1 ;;
esac
