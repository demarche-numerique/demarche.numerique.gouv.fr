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

echo "== dépendances Node dans $OUTILS"
mkdir -p "$OUTILS"
cp "$PARTAGE/skills/recette-pr-a11y/vm/package.json" "$OUTILS/package.json"
(cd "$OUTILS" && npm install --no-audit --no-fund --loglevel=error)
(cd "$OUTILS" && npx playwright install chromium)

echo "== ffmpeg (vidéo de l'écran de la VM) et displayplacer (écran en 1600×1000)"
command -v ffmpeg >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install ffmpeg
command -v displayplacer >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install displayplacer

echo "== son de la VM capté sans sortir sur l'hôte : périphérique virtuel BlackHole (redémarrage requis)"
command -v SwitchAudioSource >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install switchaudio-osx
command -v sox >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install sox
brew list --cask blackhole-2ch >/dev/null 2>&1 || HOMEBREW_NO_AUTO_UPDATE=1 brew install --cask blackhole-2ch

echo "== VoiceOver pilotable par AppleScript, autorisations (SIP est désactivé dans l'image : tout s'écrit sans dialogue)"
# Sans --ci : cette option ajoute un « Ne pas déranger » par clics dans l'interface, qui échoue hors de l'anglais.
# Le fichier d'activation appartient à root : Guidepup ne peut pas l'écrire lui-même.
sudo mkdir -p /private/var/db/Accessibility
printf a | sudo tee /private/var/db/Accessibility/.VoiceOverAppleScriptEnabled >/dev/null
sudo chmod 644 /private/var/db/Accessibility/.VoiceOverAppleScriptEnabled
(cd "$OUTILS" && npx guidepup setup)

echo "== VoiceOver : pas d'écran de bienvenue au premier lancement"
defaults write com.apple.VoiceOverTraining doNotShowSplashScreen -bool true

echo "== coins actifs coupés (la souris de la recette ouvrait « Note rapide », lue par VoiceOver)"
for coin in tl tr bl br; do defaults write com.apple.dock "wvous-$coin-corner" -int 1; defaults write com.apple.dock "wvous-$coin-modifier" -int 0; done
killall Dock 2>/dev/null || true

echo "== ressources VoiceOver de Guidepup"
(cd "$OUTILS" && npx guidepup install)

echo "✓ invité configuré ; redémarrer la VM pour que la langue s'applique"
