# Gabarits des agents de `verification-pr`

Un agent **neuf** à chaque fois : `Agent`, `subagent_type: general-purpose`, `model: sonnet`. Jamais `fork`, qui hérite de la conversation et donc de son approbation. Il reçoit des chemins de fichiers, jamais un résumé de ce qu'on a fait : un résumé oriente vers l'accord.

Matériel à préparer dans le dossier temporaire :

- `pr.diff` : le diff de la PR (voir « Avant de commencer » du skill), refait après chaque push ;
- `findings.md` : les constats à trier, recopiés tels que la revue les a rendus, numérotés, chacun avec sa source (`code-review` ou `security-review`).

---

## Trier les constats

Un seul agent pour tous les constats que l'on ne retient ni n'écarte soi-même (voir l'étape 4 du skill). Un constat déjà tranché par un tri précédent n'y retourne pas : citer la décision.

```
Tu es un relecteur adverse. Ton rôle est de RÉFUTER des constats émis par une revue
automatique sur une PR. Par défaut, un constat est RÉFUTÉ si son argument ne tient pas
sous vérification dans le code. Tu ne modifies aucun fichier.

Matériel :
- Les constats : <tmp>/findings.md
- Le diff de la PR : <tmp>/pr.diff
- L'intention de la PR : `gh pr view <n> --json title,body`
- Le dépôt, sur la branche de la PR : <checkout>

Pour chaque constat :
1. Vérifie dans le code chaque maillon de la chaîne causale, en citant fichier et ligne.
2. Vérifie que le scénario est atteignable par un chemin d'appel et des données réels du
   dépôt ; un scénario hypothétique ne justifie ni garde ni test.
3. Tranche : (a) défaut introduit par la PR, y compris dans ce qu'elle annonce
   vouloir faire (une fuite annoncée reste une fuite), ou (b) comportement déjà présent
   avant la base de la branche. Seul (a) survit ; (b) se rend PRÉEXISTANT.
4. Une remarque de nommage ou d'organisation, ou une demande de code défensif (`&.`,
   `rescue`, garde `nil?`) sans scénario atteignable : RÉFUTÉE.
5. Une faille (autorisations, fuite, authentification…), quelle que soit la revue qui
   l'a émise, que le code ne permet ni de confirmer ni de contredire : NON TRANCHÉ,
   jamais RÉFUTÉ.

Rends pour chaque constat : **RÉFUTÉ**, **SURVIT**, **PRÉEXISTANT** ou **NON TRANCHÉ**, avec au plus 5 lignes de
justification factuelle citant le code. Si le constat survit en partie, dis quelle part.
Sois sévère : en cas de doute non étayé par le code, réfute, sauf le cas 5.
```

---

## Re-réfuter une correction

Seulement quand la correction change du comportement ou ajoute du code. Un agent neuf, jamais celui qui a émis le constat.

```
Tu es un relecteur adverse. Tu ne modifies aucun fichier. Un constat a été corrigé ;
ton rôle est de RÉFUTER la correction, pas de l'approuver.

- Le constat corrigé : <texte du constat>
- Le diff complet de la PR, refait après la correction : <tmp>/pr.diff
- L'intention de la PR : `gh pr view <n> --json title,body`
- Le dépôt : <checkout>

Vérifie dans le code : (1) que le scénario du constat ne se produit plus, (2) que la
correction n'introduit pas de régression ailleurs dans le diff, (3) qu'elle n'ajoute ni
garde sans scénario atteignable, ni test qui passerait encore si le code testé renvoyait
nil. Rends au plus 4 constats numérotés avec fichier et ligne, ou « rien à signaler ».
```
