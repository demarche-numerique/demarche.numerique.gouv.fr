---
name: recette-pr-a11y
description: Recette d'une PR au lecteur d'écran (VoiceOver, macOS) — s'appuie sur /recette-pr pour lancer la PR et écrire le scénario, puis filme le mode guide avec la voix de VoiceOver et ses sous-titres, et relève ce qui a été réellement prononcé. À utiliser quand la PR touche à ce qu'entend un lecteur d'écran (région aria-live, aria-describedby, annonce d'erreur ou de statut, ordre de lecture), ou quand l'utilisateur lance /recette-pr-a11y <numéro>.
---

# Recette d'une PR au lecteur d'écran

Le DOM dit ce que la page **envoie** au lecteur d'écran ; seul le lecteur d'écran dit ce qui est **prononcé**. Un nœud `aria-live` inséré avec son contenu (un `turbo_stream.replace`, par exemple) n'est souvent pas lu, et une relecture du champ peut couper une annonce : aucune vérification du DOM ne le voit. Ce skill fait jouer la recette guidée de `/recette-pr` par un humain avec VoiceOver, filme l'écran avec la voix, et l'agent lit dans la vidéo ce qui a été dit.

macOS seulement. La configuration audio se fait une fois par Mac (section 2).

## 1. Préparer avec `/recette-pr`

Suis les sections 1 à 5 de `.claude/skills/recette-pr/SKILL.md` : comprendre la PR, fiche de critères validée par l'humain, `prepare.sh` et `serve.sh`, scénario mis au point en mode `auto`. Pour une recette au lecteur d'écran :

- **Chaque attendu dit ce qui doit être prononcé**, mot pour mot, et combien de fois (« une seule fois » compte : une erreur portée par deux régions live est lue deux fois).
- **Les consignes passent par le clavier** : saisir, puis **Tab** pour quitter le champ (l'enregistrement automatique part à la sortie du champ), puis écouter. Les verdicts se donnent à la souris.
- **VoiceOver doit être entré dans la page** : chaque consigne commence par un clic dans le contenu (ou ⌃⌥⇧↓). Sinon son curseur reste sur la fenêtre (« Liste du contenu ») et ⌃⌥⌘H répond « En-tête introuvable », ce qui ressemble à un défaut de la page.
- **Titres** : VoiceOver dit « niveau d'en-tête 2, <texte> ». Écris l'attendu sous cette forme, et fais passer de titre en titre avec ⌃⌥⌘H depuis le haut de la page.
- **Rends visible ce qui est envoyé** avec un `script` (règle « Ce qui ne se voit pas à l'écran » de `/recette-pr`) : un bandeau qui recopie la région live. La vidéo montre alors côte à côte ce qui est envoyé (bandeau) et ce qui est dit (sous-titres de VoiceOver).

## 2. Configuration du Mac, une fois

`voiceover.sh --check` vérifie tout ce qui se vérifie en ligne de commande et dit quoi faire pour le reste.

1. **Pilote de bouclage audio** : `brew install blackhole-2ch` (redémarrage du Mac demandé).
2. **Appareil à sorties multiples** : Configuration audio et MIDI > **+** > « Créer un appareil à sorties multiples » ; cocher le casque ou les haut-parleurs (appareil principal) **et** BlackHole 2ch, « Correction de la dérive » sur BlackHole. On entend, et BlackHole reçoit la même chose.
3. **Sortie de VoiceOver** : Utilitaire VoiceOver > **Son** > Périphérique de sortie = l'appareil à sorties multiples. Seule la voix de VoiceOver part dans l'enregistrement, pas les notifications ; la sortie du Mac ne change pas. La barre latérale de l'Utilitaire est masquée quand la fenêtre est étroite : l'élargir ou ⌃⌘S.
4. **Sous-titres** : Utilitaire VoiceOver > **Effets visuels** > afficher le panneau des sous-titres. Le texte de chaque phrase apparaît à l'écran : c'est ce que l'agent lit dans la vidéo.
5. **Enregistrement de l'écran** : Réglages Système > Confidentialité et sécurité > Enregistrement de l'écran et audio du système > cocher le terminal, puis le **quitter (⌘Q) et le rouvrir**. La session Claude Code s'arrête : donner à l'humain la commande `claude --resume <id de session>`, l'id est dans le chemin du scratchpad ; les serveurs lancés en arrière-plan (`serve.sh`) sont à relancer.

`--check` lit aussi la sortie de VoiceOver dans ses préférences : « Sortie par défaut » ne vaut que si la sortie du Mac est l'appareil à sorties multiples, sinon la vidéo est muette.

Pièges : `say -a` ne liste pas l'appareil à sorties multiples (ffmpeg le voit sans nom, UID `AMS2_StackedOutput`) ; `screencapture` qui échoue avec « could not create image from display » = autorisation manquante ; ffmpeg avfoundation refuse `yuv420p` en entrée (`-pixel_format nv12`) et perd des échantillons de BlackHole (`aresample=async=1`, sinon la voix dérive de l'image) ; la locale française fait lire « 113.7 » comme 113 à `awk` (`LC_ALL=C`) ; un casque débranché rend l'appareil à sorties multiples muet, `--check` le détecte.

## 3. Jouer la recette

```bash
cd ../review-pr-N && <repo>/.claude/skills/recette-pr-a11y/voiceover.sh tmp/recette/scenario.mjs --base-url http://localhost:3100
```

Lance-le en arrière-plan. Dis à l'humain : activer **Ne pas déranger** (VoiceOver lit les notifications, et elles sont filmées) ; ⌘F5 pour activer VoiceOver ; pour chaque critère, faire l'action au clavier et écouter ; verdicts à la souris ; tout faire dans la fenêtre Chromium (tout l'écran est filmé) ; **fermer la fenêtre de recette** à la fin, ce qui arrête et finalise la vidéo ; puis ⌘F5 pour couper VoiceOver, qui lit sinon le terminal. Sortie : `tmp/recette/recette-voiceover.mp4`, `tmp/recette/parole.txt` (plages où VoiceOver parle), verdicts dans `tmp/recette/resultats-voiceover/`.

## 4. Lire ce que VoiceOver a dit

Les sous-titres sont dans la vidéo : l'agent les lit, l'humain n'a rien à retranscrire.

1. `parole.txt` donne les plages à regarder ; aucune parole = VoiceOver jamais activé, ou sa sortie ne passe pas par BlackHole. Les sous-titres sont filmés quand même : lis-les sur toute la vidéo.
2. Une planche toutes les 3 s pour suivre les critères : `ffmpeg -ss <début> -i recette-voiceover.mp4 -t <durée> -vf "fps=1/3,scale=640:-1,tile=3x6" -frames:v 1 planche.png`.
3. Puis le panneau des sous-titres seul, 2 images par seconde, sur la plage d'un critère : repère sa position sur une image, puis `-vf "fps=2,crop=<l>:<h>:<x>:<y>,tile=4x10"`. Une annonce polie ne dure qu'une ou deux secondes : une planche à 1/3 s la rate.
4. Compare à l'attendu, mot pour mot, et regarde **ce qui la suit** : une relecture du champ juste après l'annonce (le champ focalisé recréé par un `replace`) peut la couper.
5. Vérifie que l'humain a joué l'action décrite (le bon champ, la bonne valeur) : un ✅ sur une étape jouée ailleurs ne prouve rien, signale-le.

Restitue un tableau par critère : ce qui est saisi, ce qui est affiché, ce qui est prononcé, et le verdict de l'humain.

## 5. Publier

Coupe ce qui précède l'ouverture de Chromium (`ffmpeg -ss <début> -i … -c:v libx264 -crf 26 -c:a aac -b:a 96k -movflags +faststart court.mp4`, `-an` si la piste est muette). Tout l'écran est filmé : terminal, autres fenêtres, notifications. Recadre sur la fenêtre Chromium et le panneau des sous-titres (`crop`), et masque ce qui dépasse derrière (`drawbox=…:color=white:t=fill`) ; vérifie 3 ou 4 images, puis **fais relire la vidéo à l'humain avant de la publier**. GitHub n'a pas d'API pour joindre une vidéo : l'humain la glisse dans le commentaire de recette, avec le tableau de la section 4. À défaut, un gist **secret** (comme `publier.sh` : `gh gist create` d'un README, clone, ajout du mp4, push) ; il sert la vidéo en téléchargement, pas en lecture.

Pour nettoyer, `.claude/skills/recette-pr/cleanup.sh N`.
