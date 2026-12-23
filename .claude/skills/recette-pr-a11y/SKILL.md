---
name: recette-pr-a11y
description: Revue d'accessibilité d'une PR, construite sur /recette-pr — lit le diff et décide de ce qu'il faut jouer (rien, les pages touchées, ou toute la fonctionnalité), joue le scénario avant et après avec VoiceOver dans une VM macOS filmée avec le son, ajoute des contrôles DOM et clavier automatiques, et rend un compte rendu court pour le relecteur (verdict, ce qui est à corriger ou à trancher, preuves repliées) adossé aux 106 critères RGAA. À utiliser quand une PR touche à ce qui est rendu ou annoncé (gabarit, composant, message, région aria-live, erreur de formulaire, titres, focus), pour prouver un défaut d'accessibilité ou son correctif, ou quand l'utilisateur lance /recette-pr-a11y <numéro>.
---

# Revue d'accessibilité d'une PR

Ce skill dit si une PR dégrade, corrige ou laisse intacte l'accessibilité de ce qu'elle touche, et le prouve. Il traite ce qu'une PR change ; l'audit de pages entières n'est pas son objet.

## En bref

```bash
R=.claude/skills/recette-pr-a11y/revue.sh
$R perimetre <PR>      # lit le diff : dit quoi jouer, et prépare le cas
#  … tu écris le scénario …
$R jouer <PR>          # joue avant et après dans la VM, écrit le compte rendu, arrête tout
```

Ce qui sort, dans `../a11y-cas-<PR>/tmp/recette/` :

| Fichier | Pour qui |
|---|---|
| `revue.md` | le relecteur et l'experte : verdict, ce qui est à corriger ou à trancher, le reste replié |
| `resultats-apres/revue-a11y-pr-<PR>.mp4` (et `resultats-avant/`) | la preuve : l'écran, les sous-titres et la voix de VoiceOver |
| `issues/` | un projet d'issue par défaut qui existait déjà avant la PR |

Avant la première revue sur un Mac, installe la VM : [`vm/README.md`](vm/README.md).

Le reste de ce document détaille les trois étapes. Le format du scénario, ses règles d'écriture et la publication sur la PR sont ceux de `/recette-pr` : lis son `SKILL.md`.

## 1. Le périmètre

`revue.sh perimetre <PR>` classe chaque fichier du diff et propose un régime :

| Régime | Quand | Ce qu'on joue |
|---|---|---|
| **court-circuit** | rien de rendu ni d'annoncé ne change | rien : le compte rendu dit pourquoi, la revue est finie |
| **marge** | un changement localisé | les pages qui le rendent, sur les critères touchés |
| **totale** | une nouvelle fonctionnalité (gabarits ajoutés, avec routes ou contrôleur) | toutes ses pages, son parcours complet |

La décision se prend sur **ce qui est rendu**, pas sur le type de fichier : un contrôleur qui change un flash, un modèle qui change un message de validation comptent. C'est une proposition, **confirme-la en lisant le diff** :

- un court-circuit qui liste des fichiers « à confirmer » (modèle, service) n'est acquis qu'après lecture ;
- la liste de critères est large : retire ceux que le diff ne touche pas vraiment, ajoute ceux que tu vois.

Pour une PR déjà fusionnée ou un correctif local, donne les références : `--avant <ref> --apres <ref>`.

## 2. Le scénario

Écris-le dans `../a11y-cas-<PR>/tmp/recette/scenario.mjs`, au format de `/recette-pr` (sa section 4) : pars des critères d'acceptation de la PR, puis ajoute ceux d'accessibilité. Ce que ce skill y ajoute :

```js
export default {
  // … comme dans /recette-pr
  a11y: { regime: 'marge', criteres: ['7.5', '11.10'] },   // repris de `perimetre`, relus
  dossier: { enBref: '…', correctif: '…', aTrancher: '…' }, // ce que seul un humain ou toi pouvez écrire
  etapes: [{
    titre, consigne, attendu, verifier,           // comme dans /recette-pr
    rgaa: '7.5',                                  // ou ['5.4', '5.6'] : les critères RGAA que cette étape prouve
    regle: 'statut-contredit-ecran',              // règle de regles.md, citée dans le compte rendu
    prononce: { texte: '« Dossier de référence » Le dossier n’existe pas', exact: true, fois: 1 },
    nonPrononce: /^Dossier N° \d+.* - déposé le/,
    action: async ({ page, data, lecteur }) => {  // `lecteur` : absent sans lecteur d'écran
      await champ.fill('12');
      if (lecteur) await lecteur.presser('Tab'); else await champ.blur();
    }
  }]
};
```

Quatre règles d'écriture, toutes apprises ici (`regles.md` donne le détail et la source) :

- **N'écris une étape que pour ce que la machine ne peut pas trancher seule.** Les contrôles ci-dessous tournent sans toi ; `grille.mjs` dit, critère par critère, lesquels suffisent.
- **Tout geste passe par une vraie touche** : `lecteur.presser('Tab')`, `lecteur.taper('…')`, `lecteur.atteindre(locator)` (amène le focus par un vrai Tab), `lecteur.commande('findNextTable')`. Un `focus()` du script ne fait pas réagir VoiceOver comme chez l'usager.
- **Une fenêtre de confirmation du navigateur se ferme aussi par une vraie touche**, après avoir laissé VoiceOver la lire. Fermée par programme, elle fait sauter le focus et coupe l'annonce suivante.
- **`a11y.criteres` décide de ce qui est mis en avant** : un critère humain hors de cette liste n'ira jamais dans « À trancher ».

Ce que tu n'écris pas, parce que le runner le fait :

| Contrôle | Quand | Ce qu'il relève |
|---|---|---|
| DOM | après chaque étape, sur la page dans l'état obtenu | axe-core, et les contrôles du dépôt : titres, zones, références ARIA cassées, erreur non reliée à son champ, groupe sans légende, lien ambigu, nouvelle fenêtre, tableau sans titre |
| Annonces et focus | pendant chaque action | région live **mise à jour** ou **insérée déjà remplie** (souvent muette), validation native du navigateur, focus perdu |
| Clavier | en fin de recette, sur chaque page vue | piège, boucle, focus sans style, élément focalisable invisible ou sans nom, ordre qui remonte |

Mets le scénario au point sans VM : `revue.sh jouer <PR> --sans-voix` joue tout sauf la voix, sur l'hôte.

## 3. Jouer, puis relire

`revue.sh jouer <PR>` lance l'application du cas et sa VM, joue le scénario sur la version d'avant puis celle d'après, écrit `revue.md` et arrête tout. `--garder` laisse l'application et la VM allumées pour rejouer plus vite ; `--patch correctif.diff` joue un correctif non commité.

- **Avant et après, toujours.** Sur la version d'avant, des étapes en échec sont attendues : c'est la preuve du défaut, ou la fonctionnalité qui n'existe pas encore. C'est aussi ce qui sépare un défaut que la PR introduit d'un défaut déjà là.
- **Deux revues à la fois au plus** : macOS n'autorise que deux VM. Une troisième est refusée avec un message clair ; il n'y a pas de file d'attente, enchaîne.
- Une variable d'environnement dont dépend la feature se passe devant `revue.sh jouer`.

Relis `revue.md` avant de le remettre. Il est écrit pour un humain qui relit une PR :

| En clair | Replié |
|---|---|
| le verdict, ce que la PR corrige, où est la vidéo | comment reproduire ; ce que la page envoie et ce que VoiceOver dit |
| **à corriger** : les non-conformités imputables à la PR | les critères vérifiés et leur preuve ; les règles en jeu |
| **à trancher** : la question à l'experte, et les critères touchés que la machine ne peut pas conclure | les défauts déjà là avant la PR ; les non applicables ; les non couverts |

- **Un « non conforme » se vérifie avant d'être remis** : défaut réel, ou scénario mal écrit ?
- **Pour une annonce qui porte le verdict, écoute la vidéo** au repère donné. Le relevé texte note une phrase dès que VoiceOver la commence, même coupée aussitôt : c'est la bande son qui fait foi.
- **Propose les issues des défauts préexistants, n'en crée aucune.** Ne publie rien sans l'accord de l'humain (`/recette-pr`, section 8).
- Si la revue a appris une règle, ajoute-la à `regles.md` avec sa source.

Mode humain : `recette.mjs scenario.mjs --mode guide --lecteur vm`, VM démarrée avec `RECETTE_VM_SON=1` pour entendre la voix sur l'hôte. L'humain joue et juge dans la fenêtre de la VM ; le compte rendu dit toujours qui a jugé.

## Les fichiers

| Fichier | Rôle |
|---|---|
| `revue.sh` | la commande : périmètre, jeu avant et après, nettoyage |
| `perimetre.mjs` | lit le diff, propose le régime et les critères touchés |
| `grille.mjs` | les 106 critères RGAA : comment chacun se vérifie, ce qui le rend applicable |
| `controles.mjs` | les contrôles automatiques : DOM, annonces et focus, clavier |
| `voix.mjs` | le lecteur d'écran vu de l'hôte : gestes, relevé, jugement d'une écoute |
| `compte-rendu.mjs` | statue sur les critères, écrit `revue.md` et les projets d'issue |
| `regles.md` | les règles d'accessibilité déjà rencontrées, avec leur source |
| `vm/` | la VM : `vm.sh` (image, clone par cas), `voix-serveur.mjs` (navigateur, VoiceOver), `filmer.sh` (image et son), `README.md` (installation) |

## Limites

- **VoiceOver avec Chromium n'est pas dans l'environnement de test du RGAA** (VoiceOver avec Safari, NVDA ou JAWS avec Firefox). La revue prouve un comportement, pas une conformité.
- **Un « conforme » vaut pour les pages et les états joués**, pas pour l'application.
- **Plus de la moitié de la grille est un jugement humain** (59 critères sur 106). La machine en conclut 29 seule.
- **axe-core mesure les contrastes en thème clair seulement.**
- **Deux phrases identiques dites à la suite** n'en font qu'une dans le relevé texte.
- **Le parcours clavier ne rejoue que les pages atteignables par une simple visite.**
- **Le premier jeu après le démarrage d'une VM est lent** : son navigateur charge chaque module pour la première fois.
