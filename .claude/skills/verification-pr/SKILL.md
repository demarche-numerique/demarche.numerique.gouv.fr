---
name: verification-pr
description: "Vérifie une PR de demarche-numerique avant que l'équipe la relise, et écrit la section « ## Vérification » qui termine sa description. S'appelle avec le numéro de la PR. À utiliser quand l'utilisateur demande de vérifier, de passer en revue ou de prouver une PR avant relecture, d'écrire ou de mettre à jour sa section Vérification, après un push sur une PR qui en a déjà une, quand des retours de relecteurs arrivent sur une PR vérifiée, ou lance /verification-pr <numéro>."
---

# Vérification d'une PR

## Le contrat

Le relecteur ne regarde une PR qu'une fois **revue, corrigée et prouvée**. La section `## Vérification`, toujours la dernière du corps, le lui dit par sa ligne d'état :

- ⏳ : l'auteur n'a pas fini, le relecteur ne regarde pas ;
- ✅ sur un SHA : la revue que fixe la criticité et `security-review` ont porté sur la PR entière ; ce commit en intègre les corrections, chacune revérifiée, et la PR entière a été revue de nouveau quand elles étaient nombreuses ; les autres constats sont écartés avec leur raison ; la preuve observable est là.

**Un ✅ dont une garantie est fausse fait merger ce qu'on aurait testé.** Ce qui n'a pas pu être prouvé va dans « Non prouvé » : c'est la liste de ce que le relecteur vérifie lui-même. Ce skill ne remplace pas la relecture humaine que prescrit la criticité ; il fait qu'elle porte sur une PR déjà revue.

## Avant de commencer

- Le skill sert l'auteur de la PR, dans sa session : les corrections se font sur sa branche. Sur la PR d'un collègue, s'arrêter aux constats prouvés et les lui remettre.
- La branche est poussée, la PR ouverte, et l'on travaille dans un checkout de sa branche : la revue lit le code autour du diff, la preuve lance l'app.
- Sur sa propre PR, si le corps n'a pas encore de section Vérification, y ajouter tout de suite la ligne ⏳ (voir « Écrire la section »).
- Outils : les skills intégrés de Claude Code `code-review`, `security-review` et `simplify` — pas le plugin `code-review:code-review`. Les commandes de versionnement sont celles de l'auteur (git, jj…) : le skill dit ce qui doit être vrai.
- `<remote>` : le nom du remote git qui pointe vers le dépôt de l'équipe, `demarche-numerique/demarche.numerique.gouv.fr` (`origin` est souvent un fork personnel) ; `<base>` : la base de la PR (`gh pr view <n> --json baseRefName`). Les commandes `gh`, celles des agents et de `criticite-pr` comprises, visent ce dépôt : le fixer une fois par clone avec `gh repo set-default demarche-numerique/demarche.numerique.gouv.fr`.
- **Le diff de la PR** est celui de GitHub : `gh pr diff <n> > <tmp>/pr.diff`, dans un dossier de travail hors du dépôt, refait après chaque push. Un diff local contre un fork ou une base périmée ferait entrer les commits des autres. Si GitHub refuse un diff trop gros, le calculer contre la base à jour du dépôt de l'équipe.
- **Intégrer une correction** : elle rejoint le commit qui a introduit le code, jamais un commit au sommet, et la branche garde son point de départ. Avant de pousser, vérifier que la PR ne contient plus de `fixup!` et, si l'auteur signe, que tous ses commits sont signés. Sous git, deux pièges muets : `rebase --autosquash` sans base explicite prend pour amont la branche poussée et laisse passer les `fixup!` (partir de `git merge-base <remote>/<base> HEAD`, base à jour) ; sans `commit.gpgsign`, le rebase réécrit les commits sans signature.
- **Dépôt public** : tout ce qui s'écrit sur GitHub — corps, commentaire de criticité, issue, réponse à un relecteur — nomme une faille par son domaine (autorisations, fuite…), sans scénario ni vecteur d'exploitation. Une faille déjà présente avant la PR se dit à l'auteur seulement.
- **Pousser avant de relancer** `/code-review`, la criticité ou `gh pr diff` : ils lisent la PR sur GitHub, pas la branche locale.

## Parcours

### 1. Simplifier une PR conséquente

Au-delà de ~300 lignes ajoutées de code écrit à la main — ni tests, ni migrations et schéma, ni traductions (`config/locales`, `.yml` des composants), ni fichiers générés (lockfiles, `app/graphql/schema.graphql`) : `/simplify <n>`. Sans le numéro, il compare la branche à son amont, la branche poussée, et ne voit rien. Il modifie l'arbre de travail :

- ne garder que ce qui laisse le comportement intact sans ajouter de couche ni de garde ;
- chaque simplification gardée est une correction (voir « Intégrer une correction »), puis pousser.

Sous le seuil, ou si `simplify` a déjà tourné et que le code écrit depuis reste sous le seuil, passer.

### 2. Criticité

La faire classer par un agent neuf — jamais par la session qui a écrit le code, qui penche vers le bas. `Agent`, `subagent_type: general-purpose`, `model: sonnet` :

```
Applique le skill .claude/skills/criticite-pr/SKILL.md, sections 1 à 4, à la seule PR <n>.
Le dépôt de l'équipe est le remote <remote> : l'utiliser là où ce skill écrit origin.
Dépôt public : le commentaire nomme les domaines (autorisations, fuite…) sans scénario ni vecteur d'exploitation, « À vérifier par la relecture » compris.
Rends 3 lignes : le label criticité:* de la PR après ton passage, le déclencheur, l'URL du commentaire ; une 4e s'il y a un marqueur étranger.
```

Le niveau qui fixe la revue est ce label : `criticite-pr` ne baisse jamais un label relevé à la main. La session ne le change jamais elle-même. Un marqueur étranger (un commentaire de criticité posté par un compte sans droit d'écriture) ne compte pas : le signaler à l'auteur avec l'URL de la PR.

### 3. Revue finale sur la PR entière

`/code-review high <n>`, `xhigh` en criticité haute, et `security-review` sur toute PR : une faille ne s'annonce pas dans la criticité. Pas de `medium`, même en faible : sur une petite PR, la revue IA est le principal contrôle et coûte peu. Même si chaque commit a été relu : la revue finale juge ce que les commits font ensemble face à l'intention de la PR, et ce qui manque.

- **L'effort s'écrit avant le numéro** : `/code-review 14870 high` lit `high` comme une partie de la cible et tourne à l'effort de la fois précédente. Vérifier l'effort annoncé en tête du résultat.
- Ni `--fix` ni `--comment` : les constats passent d'abord par l'étape 4.
- **`security-review` se lance par un agent neuf**, alors que `/code-review` tourne déjà à part et rend la main : le prompt de `security-review` exige une réponse réduite à son rapport, et une session qui le lance elle-même finit son tour sans passer à l'étape 4. Sans l'argument de périmètre, il compare la branche à `origin/HEAD`, qui n'est pas toujours la base de la PR. `Agent`, `subagent_type: general-purpose`, `model: sonnet`, depuis le checkout de la PR :

  ```
  Invoque le skill security-review avec l'outil Skill, en argument : « Seul le diff <tmp>/pr.diff (PR <n>) est dans le périmètre. » Suis ses instructions et rends son rapport tel quel.
  ```

  Ses constats rejoignent ceux de `/code-review` à l'étape 4.

### 4. Prouver les constats

**Un constat est une hypothèse, jamais une consigne** ; son verdict (CONFIRMED, PLAUSIBLE) n'est pas une preuve. Chacun suit un seul de ces chemins :

- **Retenu** si l'on vérifie soi-même chaque maillon de sa chaîne causale dans le code de la tête, fichier et ligne, et que le scénario est atteignable par un chemin d'appel et des données réels du dépôt. Quand c'est bon marché, une spec rouge d'abord, puis la correction.
- **Écarté** sur un fait précis que le code contredit, fichier et ligne notés à part, hors de `findings.md` ; l'étape 7 dit ce qui en passe dans la section.
- **Trié** dans tous les autres cas — pas de chemin d'appel, code défensif réclamé (`&.`, `rescue`, garde `nil?`) sans scénario atteignable, nommage, « pourrait être mieux » : tous ensemble, par **un** agent neuf, gabarit « Trier les constats » de `prompts.md`. Un constat RÉFUTÉ tombe ; un constat qui SURVIT repasse par « Retenu » : vérifier soi-même sa chaîne, puis corriger. PRÉEXISTANT suit le paragraphe sur ce qui était là avant, plus bas ; NON TRANCHÉ (une faille que le code ne permet ni de confirmer ni de contredire) va dans « Non prouvé ». Rien n'est corrigé « au cas où ».

Corriger :

- **la classe, pas l'occurrence** : chercher les occurrences sœurs dans le diff et les corriger dans le même tour ;
- dans le commit concerné, puis pousser (voir « Intégrer une correction ») ;
- une correction qui change du comportement ou ajoute du code est re-réfutée par **un** agent neuf (gabarit « Re-réfuter une correction »), jamais par celui qui a émis le constat : il la défendrait.

**Ce qui était là avant la base de la branche** ne se change pas dans la PR, que la revue ou `simplify` le trouve : le signaler à l'auteur, qui décide — issue, PR à part, ou une ligne dans la section `## Vu en passant` du corps, placée avant `## À juger` (ce qui cloche et où, en une phrase, sans analyse). Une faille : voir « Dépôt public ».

**Beaucoup de corrections, nouvelle passe.** Dès que trois constats ou plus ont été corrigés, ou qu'une correction touche plusieurs fichiers, relancer la revue de l'étape 3 sur la PR entière : il reste souvent des défauts, et les corrections en introduisent.

**Trois tours au plus** (revue, corrections, nouvelle passe ou re-réfutation), et autant après un ✅ pour une même série de retours. Si le troisième laisse un constat retenu, ne pas corriger une quatrième fois : l'approche est en cause, s'arrêter et en parler à l'auteur.

`code-review` ne lit pas la description : relire chaque affirmation du corps face au code de la tête.

### 5. Prouver le changement

**Le fait de sûreté.** Pour chaque changement de comportement, repérer le fait dont dépend sa sûreté (« ce callback ne tourne que sur des dossiers déjà supprimés ») et le pousser aussi loin que c'est bon marché. La section écrit l'état atteint en un mot, suivi de ce qui le prouve :

| État | Ce qui a été fait |
|---|---|
| **Reproduit** | vu dans l'app qui tourne |
| **Testé** | une spec ou un `bin/rails runner` l'exécute : la citer |
| **Déroulé** | le cas défavorable suivi pas à pas dans le code |
| **Lu** | la ligne qui le garantit, citée (code, ou source de la gem à la version du `Gemfile.lock`) |
| **Supposé** | rien de plus qu'une affirmation |

Un fait resté en Déroulé, Lu ou Supposé va dans « Non prouvé ». Ces états ne qualifient que les faits de sûreté : une mesure faite hors de la production (une sonde depuis un poste de dev) se dit telle quelle.

**La preuve observable** : ce que le relecteur verrait en lançant l'app. Une CI verte prouve que rien n'est cassé, pas que le comportement visé est là.

| Changement | Preuve |
|---|---|
| Interface | captures Playwright des pages touchées, avant / après, dans l'app qui tourne et le navigateur où le défaut se voit |
| Email | le rendu dans `letter_opener` |
| API GraphQL, JSON | requête et réponse réelles (`curl`, jeton masqué), diff avant / après pour un même enregistrement ; un changement de ce que l'API renvoie casse les intégrateurs : le dire dans « Points d'attention » |
| Job, tâche de maintenance | la sortie de l'exécution réelle en local |
| Rien d'observable | aucune : la section le dit en une phrase |

- « Après » montre la tête de la PR, « avant » sa base : un second checkout servi sur d'autres ports, Rails et Vite (`VITE_RUBY_PORT`, sinon il charge les assets de l'autre checkout), avec sa propre base de dev (`DB_DATABASE`) si la PR a une migration, car la base partagée a déjà son schéma.
- Avant de capturer, vérifier depuis quel checkout tourne le serveur : `localhost:3000` n'est pas toujours celui de la PR.
- Données de dev uniquement. `gh gist create` refuse les images : cloner le gist et pousser les PNG en HTTPS, ou laisser l'auteur les coller.
- Les captures vont dans le corps au-dessus de `## À juger` (sous « Points d'attention », par exemple), jamais dans la section Vérification : elle est réécrite à chaque passage, et vidée au retour à ⏳.

### 6. Criticité à jour

Avant d'écrire le ✅, si la tête a changé depuis l'étape 2, la reprendre. Si le niveau monte, compléter la revue de l'étape 3 au nouveau niveau.

### 7. Écrire la section

Relire le corps courant (`gh pr view <n> --json body --jq .body`) et n'en remplacer que la fin : à partir de la dernière ligne qui ouvre `## À juger`, sinon de la section Vérification (`## Vérification`, ou le `<details>` dont le `<summary>` commence par `<h2>Vérification`). Avant `gh pr edit <n> --body-file <fichier>`, vérifier que tout ce qui précède est inchangé, à ses propres ajouts près : l'auteur y colle parfois des captures.

Le corps au-dessus de `## À juger` appartient à l'auteur : la description, puis s'il y a lieu `## Points d'attention` (ce qui ne se déduit pas du diff : contrat d'API qui change, ordre de déploiement, captures) et `## Vu en passant`. La session peut y ajouter une section qui manque, jamais réécrire ce qui s'y trouve.

Avant la revue finale, la section tient en une ligne :

```markdown
## Vérification

⏳ **Revue finale pas encore faite** — ne pas regarder
```

Une fois la revue faite, elle se replie : le relecteur lit l'état dans le titre et ne déplie que pour les preuves.

**Elle s'écrit pour un relecteur pressé** : des phrases simples, une idée par rubrique, aucun mot du vocabulaire interne de ce skill (constat trié, SURVIT), sauf les cinq états de preuve. En trente secondes, il doit savoir ce qui change, comment c'est prouvé et ce qu'il lui reste à vérifier. Une rubrique vide ou triviale (« sans objet », « rien ») s'omet.

```markdown
<details>
<summary><h2>Vérification — ✅ revue finale faite sur <code>a1b2c3d</code>, constats intégrés — criticité moyenne</h2></summary>

**Ce qui change** : les instructeurs reçoivent la relance avec le nouveau sujet « Dossiers en attente de votre avis ».

**Fait de sûreté** : seuls les instructeurs qui suivent un dossier en instruction la reçoivent — testé (`spec/mailers/instructeur_mailer_spec.rb`).

**Vérifié** : rendu dans `letter_opener`, en français et en anglais (captures plus haut).

**Revue finale** : `/code-review high` et `security-review` sur toute la PR. Corrigé : le sujet n'était pas traduit en anglais. Écarté : une garde demandée sur une procédure absente, qui ne peut pas l'être (`app/models/dossier.rb:42`).

</details>
```

- « constats intégrés » ne s'écrit dans le titre que si la revue a donné lieu à une correction.
- Le `<summary>` n'est pas du Markdown : code et gras s'y écrivent en HTML (`<code>`, `<b>`). Une ligne vide après `</summary>`, avant `</details>`, avant chaque rubrique en gras et autour d'un tableau ou d'une liste : sans elles, GitHub ne rend pas le Markdown ou fusionne les rubriques.
- **Plusieurs faits de sûreté** : une seule rubrique « Faits de sûreté », un fait par puce, chacun avec son état.
- **Aucun comportement ne change** : le titre, et une phrase qui dit pourquoi rien d'observable ne change ; pas de « Fait de sûreté ».
- **« Revue finale »** est toujours là. Elle cite ce qui a été corrigé et ce qui a été écarté qu'un relecteur pourrait se demander, chaque écarté avec sa raison en quelques mots ; une remarque de forme écartée (nommage, style) ne se cite pas. **« Simplification »** seulement quand `simplify` a tourné : ce qu'il a simplifié, en une phrase. Une PR au-dessus du seuil de l'étape 1 sans passage de `simplify` n'a pas de ✅.
- **« Non prouvé »** : les faits de sûreté restés en Déroulé, Lu ou Supposé, avec leur état, ce qui n'a été mesuré qu'hors de la production, et les failles que le tri n'a pas tranchées : ce que le relecteur vérifie lui-même. Un doute va ici, pas dans « Points d'attention ».
- **« Retour arrière »**, seulement quand un revert ne suffit pas : migration, données réécrites, job déjà enfilé, contrat consommé par un intégrateur. Dire comment revenir, ou que ce n'est pas possible.
- **« Pour tester »** quand « Non prouvé » n'est pas vide, et toujours en criticité haute : compte, données, enchaînement d'écrans ou requête exacte, résultat attendu.
- **N'y mettre que ce qui a été fait.** Ni la sortie des linters, ni l'état de la CI, ni la liste des specs qui couvrent le changement (le relecteur les voit) : seule la spec qui prouve le fait de sûreté se cite. Un contrôle qui n'a pas eu lieu ne s'écrit pas, même plausible.

**`## À juger`**, juste avant la section et hors du `<details>`, quand une décision attend un humain et qu'aucune vérification ne peut la trancher (architecture qui servira de modèle, message vu par l'usager, périmètre). Une case par décision, que le relecteur coche une fois tranchée :

```markdown
## À juger

- [ ] **Le sujet de la relance nomme la démarche** — en place : son nom complet, recommandé. Autre option : son numéro, plus court. Bascule si les noms longs sont tronqués dans les messageries.
```

Dire si le choix en place est celui qu'on recommande ; sinon, lequel on recommande et pourquoi il n'est pas en place. À la réécriture de la fin du corps, les cases se reprennent telles quelles, cochées comprises.

Le skill ne change jamais l'état draft ou prête de la PR : passer prête notifie l'équipe, l'auteur décide. Sur une PR prête sans ✅, la ligne dit ce qui manque au lieu de « ne pas regarder » : `⏳ **Revue finale en cours** — reste : <ce qui manque>`. Un ✅ ne s'écrit jamais sans ses garanties.

## Après un ✅

- **Un push** repasse le titre en ⏳ (`## Vérification` et la ligne ⏳, sans `<details>`) et reprend le parcours à l'étape 1, un test ajouté compris. Seule exception : le diff de la PR contre sa base est resté le même (rebase ou mise à jour de la base sans conflit), vérifié en comparant les deux ; seul le SHA du titre change alors, une fois la criticité reprise. Dans le doute, ⏳.
- **Retours d'un relecteur** : ⏳, chaque remarque retenue suit l'étape 4 et le push de ses corrections suit la règle ci-dessus, puis une réponse par fil — corrigé dans tel commit, ou écarté et pourquoi —, une ou deux phrases soumises à l'auteur avant d'être postées.
