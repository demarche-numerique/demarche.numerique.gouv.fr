#!/usr/bin/env bash
# La revue d'accessibilité d'une PR, en deux commandes. Entre les deux, l'agent écrit le scénario.
#
#   revue.sh perimetre <PR> [--avant <ref>] [--apres <ref>]
#       Lit le diff et propose le régime. Court-circuit : écrit le compte rendu et s'arrête là.
#       Sinon : prépare le cas (worktree ../a11y-cas-<PR>, base tps_a11y_cas_<PR>) et dit où écrire le scénario.
#       Par défaut, après = la tête de la PR, avant = son point de départ sur main.
#
#   revue.sh jouer <PR> [--sans-voix] [--patch correctif.diff] [--garder]
#       Lance l'application et la VM du cas, joue le scénario avant puis après, écrit tmp/recette/revue.md
#       dans le worktree du cas, puis arrête tout. --sans-voix : sur l'hôte, sans VM (mise au point du scénario).
#       --patch : la version d'après est la version d'avant plus ce correctif non commité. --garder : laisse
#       l'application et la VM allumées pour rejouer plus vite.
#
#   revue.sh nettoyer <PR>     supprime le worktree et la base du cas
#   revue.sh vm <PR> <…>       passe une commande à la VM du cas (vm/vm.sh)
#
# Ne touche ni aux worktrees review-pr-* de /recette-pr ni à leurs bases, et n'arrête aucun autre serveur.
set -euo pipefail

CMD="${1:-}"; NOM="${2:-}"
[ -n "$CMD" ] && [ -n "$NOM" ] || { sed -n '2,18p' "$0"; exit 1; }
shift 2
SKILL="$(cd "$(dirname "$0")" && pwd)"
PRINCIPAL="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
WT="$(dirname "$PRINCIPAL")/a11y-cas-$NOM"
DB="tps_a11y_cas_${NOM//-/_}"
ETAT="$PRINCIPAL/tmp/revue-a11y/$NOM"        # périmètre et références du cas ; tmp/ est ignoré par git
export RECETTE_VM="$NOM"                      # la VM, son dossier partagé et son état sont ceux du cas

AVANT=""; APRES=""; PATCH=""; VOIX=1; GARDER=0
while [ $# -gt 0 ]; do case "$1" in
  --avant) AVANT="$2"; shift 2 ;; --apres) APRES="$2"; shift 2 ;; --patch) PATCH="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"; shift 2 ;;
  --sans-voix) VOIX=0; shift ;; --garder) GARDER=1; shift ;; *) break ;;
esac; done

references() {  # avant et après : les options, sinon celles notées par `perimetre`, sinon la PR elle-même
  if [ -z "$APRES" ] && [ -f "$ETAT/refs" ]; then . "$ETAT/refs"; fi
  if [ -z "$APRES" ]; then
    git -C "$PRINCIPAL" fetch -q origin "pull/$NOM/head" main
    APRES="$(git -C "$PRINCIPAL" rev-parse FETCH_HEAD)"
  fi
  [ -n "$AVANT" ] || AVANT="$(git -C "$PRINCIPAL" merge-base origin/main "$APRES")"
  AVANT="$(git -C "$PRINCIPAL" rev-parse "$AVANT")"; APRES="$(git -C "$PRINCIPAL" rev-parse "$APRES")"
}
poser() {  # met le worktree sur une référence, puis applique le correctif non commité éventuel
  git -C "$WT" checkout --quiet -- . && git -C "$WT" clean -fdq -- app config
  git -C "$WT" checkout --quiet --detach "$1" >/dev/null 2>&1
  [ -z "${2:-}" ] || git -C "$WT" apply "$2"
}
preparer() {
  [ -d "$WT" ] || git -C "$PRINCIPAL" worktree add --quiet --detach "$WT" "$APRES"
  for f in .env .env.development.local; do
    if [ -f "$PRINCIPAL/$f" ] && [ ! -e "$WT/$f" ]; then cp "$PRINCIPAL/$f" "$WT/$f"; fi
  done
  poser "$APRES"
  if psql -lqt 2>/dev/null | cut -d'|' -f1 | grep -qw "$DB"; then return; fi
  ( cd "$WT"
    bundle check >/dev/null || bundle install --quiet
    git checkout --quiet -- bun.lock 2>/dev/null || true
    if [ ! -e node_modules ] && cmp -s "$PRINCIPAL/bun.lock" bun.lock && [ -d "$PRINCIPAL/node_modules" ]; then ln -s "$PRINCIPAL/node_modules" node_modules
    elif [ ! -e node_modules ]; then bun install --frozen-lockfile >/dev/null; fi
    # SKIP_TEST_DATABASE : sinon db:drop viserait aussi la base de test du dépôt principal.
    DB_DATABASE="$DB" SKIP_TEST_DATABASE=1 bin/rails db:drop db:create db:schema:load db:seed >/dev/null )
}
port_libre() { for p in 3900 3940 3980 4020; do if ! lsof -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1 && ! lsof -iTCP:"$((p + 36))" -sTCP:LISTEN >/dev/null 2>&1; then echo "$p"; return; fi; done
  echo "✗ aucun port libre parmi 3900, 3940, 3980, 4020" >&2; exit 1; }
jouer_version() {  # jouer_version <avant|apres> ; --continuer : on veut tous les critères, pas le premier échec
  local mode=(--lecteur vm); [ "$VOIX" = 1 ] || mode=(--a11y)
  # Après un changement de version, le premier rendu recompile : on l'attend ici plutôt que dans la recette.
  curl -s -o /dev/null --max-time 180 "http://localhost:$PORT/users/sign_in" || true
  ( cd "$WT" && RECETTE_DB="$DB" RECETTE_VITE_PORT="$((PORT + 36))" RECETTE_CDP_PORT="$((PORT + 5433))" node "$SKILL/../recette-pr/recette.mjs" tmp/recette/scenario.mjs \
      --mode auto --continuer "${mode[@]}" --base-url "http://localhost:$PORT" --out "tmp/recette/resultats-$1" ) || true
}

case "$CMD" in
  perimetre)
    references; mkdir -p "$ETAT"; printf 'AVANT=%s\nAPRES=%s\n' "$AVANT" "$APRES" > "$ETAT/refs"
    node "$SKILL/perimetre.mjs" "$AVANT" "$APRES" --depot "$PRINCIPAL" --pr "$NOM" --out "$ETAT/perimetre.json"
    if grep -q '"regime": "court-circuit"' "$ETAT/perimetre.json"; then
      node "$SKILL/compte-rendu.mjs" --court-circuit "$ETAT/perimetre.json"
      echo; echo "Court-circuit : relis les fichiers « à confirmer » s'il y en a. Si tu confirmes, la revue est finie."
    else
      preparer
      echo; echo "✓ cas prêt : $WT (base $DB)"
      echo "Écris le scénario dans $WT/tmp/recette/scenario.mjs, puis : revue.sh jouer $NOM"
    fi ;;
  jouer)
    references
    [ -d "$WT" ] || preparer
    [ -f "$WT/tmp/recette/scenario.mjs" ] || { echo "✗ pas de scénario : écris $WT/tmp/recette/scenario.mjs" >&2; exit 1; }
    PORT="$(port_libre)"
    arreter() {
      [ "$GARDER" = 1 ] && { echo "Laissés allumés : application sur :$PORT${VM_LANCEE:+, VM du cas}. Arrêt : kill $SERVEUR ; revue.sh vm $NOM arreter"; return; }
      kill "$SERVEUR" 2>/dev/null || true
      [ -z "${VM_LANCEE:-}" ] || "$SKILL/vm/vm.sh" arreter >/dev/null 2>&1 || true
    }
    # L'application du cas : Rails et Vite sur la boucle locale, arrêtés avec la revue.
    ( cd "$WT" && export DB_DATABASE="$DB" VITE_RUBY_PORT="$((PORT + 36))" APP_HOST="localhost:$PORT" RAILS_QUEUE_ADAPTER=async
      rm -f tmp/pids/server.pid; trap 'kill $(jobs -p) 2>/dev/null' EXIT TERM; bin/vite dev & bin/rails server -p "$PORT" & wait ) > "$WT/tmp/recette/serveur.log" 2>&1 &
    SERVEUR=$!; trap arreter EXIT
    if [ "$VOIX" = 1 ]; then "$SKILL/vm/vm.sh" demarrer; VM_LANCEE=1; fi
    echo "== avant ($(git -C "$PRINCIPAL" rev-parse --short "$AVANT"))"; poser "$AVANT"; sleep 3; jouer_version avant
    if [ -n "$PATCH" ]; then echo "== après (avant + $(basename "$PATCH"))"; poser "$AVANT" "$PATCH"
    else echo "== après ($(git -C "$PRINCIPAL" rev-parse --short "$APRES"))"; poser "$APRES"; fi
    sleep 3; jouer_version apres
    node "$SKILL/compte-rendu.mjs" "$WT/tmp/recette/scenario.mjs" --avant "$WT/tmp/recette/resultats-avant" --apres "$WT/tmp/recette/resultats-apres" ;;
  vm) exec "$SKILL/vm/vm.sh" "$@" ;;
  nettoyer)
    ( cd "$WT" && DB_DATABASE="$DB" SKIP_TEST_DATABASE=1 bin/rails db:drop >/dev/null ) || true
    git -C "$PRINCIPAL" worktree remove --force "$WT"; rm -rf "$ETAT"; echo "✓ $WT et $DB supprimés" ;;
  *) sed -n '2,18p' "$0"; exit 1 ;;
esac
