#!/bin/zsh
# Configure l'invité macOS de la VM de recette : langue française, Node, Playwright, Guidepup,
# contrôle de VoiceOver par AppleScript. À lancer DANS la VM (voir vm.sh), jamais sur l'hôte.
# Idempotent : se relance sans dommage.
set -euo pipefail

if ! sysctl -n kern.hv_vmm_present 2>/dev/null | grep -q 1; then
  echo "✗ ce script modifie des réglages de sécurité : il ne tourne que dans une VM" >&2; exit 1
fi

OUTILS="$HOME/a11y"                      # dépendances Node de l'écoute, hors du dossier partagé
PARTAGE="/Volumes/My Shared Files"

echo "== langue française (VoiceOver parle la langue du système)"
defaults write -g AppleLanguages -array fr-FR
defaults write -g AppleLocale -string fr_FR

echo "== displayplacer (écran de l'invité en 1600×1000)"
command -v displayplacer >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install displayplacer

echo "== VoiceOver : pas d'écran de bienvenue au premier lancement"
defaults write com.apple.VoiceOverTraining doNotShowSplashScreen -bool true

echo "== coins actifs coupés (la souris de la recette ouvrait « Note rapide », lue par VoiceOver)"
for coin in tl tr bl br; do defaults write com.apple.dock "wvous-$coin-corner" -int 1; defaults write com.apple.dock "wvous-$coin-modifier" -int 0; done
killall Dock 2>/dev/null || true

echo "✓ invité configuré ; redémarrer la VM pour que la langue s'applique"
