# La VM de la revue d'accessibilité

VoiceOver tourne dans une VM macOS, jamais sur le Mac de l'hôte : rien ne s'y installe, rien ne s'y entend, et il reste utilisable pendant une revue. Cette page se lit une fois par Mac.

## Installer, une fois

L'humain pose les deux prérequis (Mac Apple Silicon) :

```bash
brew install openai/tools/tart
tart clone ghcr.io/cirruslabs/macos-tahoe-base:latest a11y-base    # 25 Go
```

Puis :

```bash
V=.claude/skills/recette-pr-a11y/vm/vm.sh
$V creer         # clone a11y-base en a11y-voiceover, dépose une clé SSH dédiée
$V configurer    # français, Node, Playwright, Guidepup, ffmpeg, sox, son virtuel, VoiceOver pilotable
```

Redémarre la VM (le périphérique son virtuel le demande), puis lance une première écoute. macOS affiche alors **dans la fenêtre de la VM** deux demandes d'autorisation : « sshd-keygen-wrapper demande l'autorisation de contrôler VoiceOver », puis l'enregistrement de l'écran. Ne les contourne pas : donne à l'humain la liste exacte des gestes (cliquer **Autoriser** sur chacune), attends, reprends.

```bash
$V figer         # arrête la VM et la fige en a11y-voiceover-pret
```

## Ce qu'il faut garder

Une seule VM : **`a11y-voiceover-pret`**. Chaque revue en tire un clone jetable (`a11y-run-<cas>`), supprimé à la fin. `a11y-voiceover` et `a11y-base` peuvent être supprimées ; `a11y-base` ne sert qu'à tout reconstruire.

Pour modifier l'image sans reperdre les autorisations : `$V retoucher` (repart de l'image figée), les changements, `$V figer`.

## Comment ça marche

| Pièce | Rôle |
|---|---|
| `vm.sh` | l'image, le clone par cas (deux VM au plus, limite de macOS), la connexion SSH et ses tunnels |
| `voix-serveur.mjs` | dans la VM : ouvre Chromium, pilote VoiceOver (Guidepup), lit en continu sa dernière phrase, assemble le film |
| `filmer.sh` | dans la VM : sox prend le son, ffmpeg filme l'écran |
| `configurer-invite.sh` | la configuration de l'invité, jouée une fois puis figée |

- **L'application reste sur l'hôte.** La VM la voit sous le même `localhost:port` par un tunnel SSH : le serveur ne quitte jamais la boucle locale.
- **La voix sort sur un périphérique virtuel de la VM** (BlackHole) : inaudible sur l'hôte, présente dans la vidéo.
- **Le film est lancé par l'agent invité de Tart**, pas par SSH : dans l'image, lui seul a le droit de capter le son.
- **ffmpeg ne prend que l'image** : il perd les deux tiers du son dans la VM. sox le prend en entier, et les deux pistes sont calées d'après leur heure de départ.
- **Les scripts de l'invité partent par SSH**, pas par le dossier partagé, qui ne montre pas toujours un fichier remplacé sur l'hôte.
- **Tout a une fin** : la session qui tombe, le runner tué ou vingt minutes écoulées arrêtent VoiceOver, le navigateur, sox et ffmpeg dans la VM.

Aucune image n'est publiée : jamais de `tart push`.
