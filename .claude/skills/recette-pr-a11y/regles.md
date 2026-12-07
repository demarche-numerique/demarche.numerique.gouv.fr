# Règles d'accessibilité déjà rencontrées dans ce dépôt

Chaque règle a un identifiant, cité par les critères d'un scénario (`regle: '…'`) et repris dans le compte rendu de la revue. Une règle dit ce qui se passe, comment le vérifier au niveau le moins cher, et d'où on le sait. Quand la source est une observation, elle vaut pour VoiceOver avec Chromium : c'est une combinaison hors de l'environnement de test du RGAA, à confirmer avec Safari ou NVDA avant d'en faire un constat de conformité.

Ajoute une règle quand une recette en apprend une, avec sa source. Les arbitrages de l'experte accessibilité se notent ici, datés, avec le lien vers l'échange.

## Annonces (RGAA 7.5)

### region-live-persistante
Une région `role="status"` ou `aria-live` n'est annoncée que si elle existe dans la page **avant** de recevoir son texte. Une région insérée avec son contenu, ce que fait un `turbo_stream.replace` qui recrée le nœud, reste muette.
- Vérifier (DOM) : la région est rendue au chargement, vide, et seul son contenu change (`turbo_stream.update`, pas `replace` du nœud).
- Vérifier (voix) : l'annonce est prononcée seule, 1 à 3 secondes après l'action.
- Source : observé dans la VM le 2026-12-05 (région insérée avec son texte : rien n'est dit ; même région mise à jour : dite) ; PR #14225.

### message-identique-non-relu
Réécrire dans une région live le texte qu'elle contient déjà ne produit aucune annonce. Deux erreurs identiques de suite ne sont dites qu'une fois.
- Vérifier (voix) : rejouer l'action deux fois ; pour forcer la relecture, vider la région puis la remplir dans un second temps.
- Source : observé dans la VM le 2026-12-05 ; PR #14733.

### statut-contredit-ecran
La région persistante d'un champ ne doit jamais annoncer un statut que l'écran contredit. Si le champ est en erreur, la région porte l'erreur ; si rien n'est à annoncer, elle est vidée à chaque mise à jour, sinon l'ancien statut reste lisible.
- Vérifier (DOM) : après chaque enregistrement, le texte de la région correspond au message visible sous le champ.
- Vérifier (voix) : l'ancien statut n'est pas prononcé, l'erreur l'est.
- Source : PR #14225, rejouée dans la VM le 2026-12-05 (sur la base de la PR, VoiceOver dit « Dossier N° 2 - déposé le … » pour un champ affiché en erreur).

### une-seule-annonce
Un message porté par deux régions live (la zone visible en `aria-live="assertive"` et la région persistante) est lu deux fois.
- Vérifier (DOM) : un seul élément live contient le message.
- Vérifier (voix) : l'attendu se compte, `{ texte, exact: true, fois: 1 }`. Limite : deux phrases identiques dites à la suite ne se distinguent pas dans le relevé texte ; dans ce cas précis, écouter.
- Source : PR #14225.

### relecture-du-champ
Quand un `replace` recrée le champ qui a le focus, VoiceOver relit ce champ (libellé, description, « modifier le texte »). Une annonce polie dite juste avant peut être écourtée.
- Vérifier (voix) : regarder ce qui suit l'annonce dans le relevé, et l'écart entre les deux horodatages.
- Source : PR #14225 (« À savoir ») ; visible dans les relevés du 2026-12-05.

### alerte-reservee-aux-erreurs
`role="alert"` interrompt la lecture : il est réservé aux erreurs. Un retour d'enregistrement ou de recherche est un `role="status"`.
- Source : grille d'audit du dépôt, contrôle « Messages de statut ».

### message-flash-par-le-focus
Après un rechargement de page, un message flash est rendu avec la page : sa région `role="status"` existe déjà remplie, elle n'est donc pas annoncée comme une mise à jour. Il n'est dit que parce que le focus est déplacé sur `#flash_messages` au chargement.
- Vérifier (DOM) : après l'action, `document.activeElement` est `#flash_messages`.
- Vérifier (voix) : le message est dit après le titre de la page, et on l'entend dans la bande son.
- Source : observé dans la VM le 2026-12-07 (PR #13860, « L’appareil a été déconnecté. groupe principal », entendu dans la bande son une fois la confirmation acceptée par une vraie touche).

## Erreurs de formulaire (RGAA 11.10, 11.11)

### erreur-reliee-au-champ
Un champ en erreur porte `aria-invalid="true"` et un `aria-describedby` qui vise un id **existant** contenant le message. `aria-invalid=""` vaut faux.
- Vérifier (DOM) : les deux attributs, et l'existence de l'élément visé.
- Vérifier (voix) : au retour sur le champ, le message est lu avec le champ, et « données non valides » est dit.
- Source : PR #14783 ; issue d'audit #49 (description visée inexistante).

### description-masquee-lue
Un élément visé par `aria-describedby` est lu même s'il est masqué à l'écran.
- Vérifier (DOM) : ce que vise `aria-describedby` est bien ce qu'on veut entendre.
- Source : rejoué dans la VM le 2026-12-05 (motivation d'un refus : une fois le champ rempli, VoiceOver lisait encore « doit être rempli », l'erreur masquée restant visée).

### bulle-native
Un `required` laissé au navigateur produit une bulle native, que le lecteur d'écran restitue mal : l'erreur doit être portée par la page.
- Source : grille d'audit du dépôt ; issue d'audit #50.

## Structure et navigation

### titres-hierarchie
Un seul `h1` par page, pas de saut de niveau, et un niveau choisi pour le sens (`h2.fr-h5`, pas `h5`).
- Vérifier (DOM) : la liste des titres. Vérifier (voix) : de titre en titre, VoiceOver dit « niveau d'en-tête N, texte ».
- Source : grille d'audit du dépôt (RGAA 9.1) ; issues d'audit #53 et #55.
- En attente d'arbitrage : les libellés du menu Aide de l'en-tête, titres ou non (issue #55).

### focus-apres-action
Après une action qui modifie la page (Turbo, retour en haut, fermeture d'une modale), le focus reste sur un élément logique qui peut le recevoir.
- Vérifier (clavier) : `document.activeElement` après l'action, puis le Tab suivant.
- Source : grille d'audit du dépôt (RGAA 12.9, 7.1).
- Arbitrage de l'experte (PR #14755, 2026-11-30) : pour « retour en haut de page », le focus va sur les liens d'évitement, pas sur l'en-tête.

### bouton-menu-ou-panneau
Un bouton qui ouvre un menu d'actions se distingue d'un bouton qui ouvre un panneau (`aria-haspopup`, motif menu) ; les éléments du menu restent atteignables au clavier même désactivés.
- Source : PR #14222 (deux régressions clavier trouvées après le premier correctif).

## Méthode d'écoute

### fenetre-active
VoiceOver ne lit que l'application active. Tant que la fenêtre de la recette n'est pas la fenêtre principale du système, il ne dit que l'écho de la saisie.
- Source : observé dans la VM le 2026-12-05.

### geste-reel
Pour qu'une annonce soit dite comme chez l'usager, on sort d'un champ par une vraie touche (`lecteur.presser('Tab')`), pas par un `blur()` du script.
- Source : observé dans la VM le 2026-12-05.

### le-son-fait-foi
Le relevé texte note chaque phrase que VoiceOver commence, même coupée au bout d'un dixième de seconde par la suivante. Une annonce peut donc figurer dans le relevé sans avoir été entendue. Ce qui est entendu, c'est la bande son de la vidéo.
- Vérifier : pour une annonce qui porte le verdict, écouter la vidéo au repère du critère, ou transcrire sa bande son et y retrouver l'annonce.
- Source : PR #13860, 2026-12-07. Le relevé donnait « L’appareil a été déconnecté. » pour dit ; la bande son ne le contenait pas, l'annonce étant coupée par les suivantes.

### confirmation-par-vraie-touche
Une fenêtre de confirmation du navigateur se ferme par une vraie touche (`lecteur.presser('Enter')` ou `'Escape'`), après avoir laissé VoiceOver la lire. Fermée par programme (`dialog.accept()`), elle fait sauter le focus comme aucun usager ne le vit : VoiceOver dit « fenêtre, le contenu est vide », « aucune action disponible », et coupe l'annonce qui suit.
- Vérifier (voix) : la confirmation est lue (« localhost indique… »), puis le message de retour.
- Source : PR #13860, 2026-12-07. Avec la fermeture par programme, le message de retour était inaudible ; avec la vraie touche, il est entendu.

### commande-puis-activer
Après une commande VoiceOver (« tableau suivant », « titre suivant »), les vraies touches n'arrivent plus à la page tant que le navigateur n'est pas réactivé : un Tab ne déplace rien et rien n'est dit. `lecteur.commande` réactive donc le navigateur.
- Source : observé dans la VM le 2026-12-07 (PR #13860 : après `findNextTable`, trois critères muets ; avec la réactivation, tous dits).
