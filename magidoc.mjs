export default {
  introspection: {
    type: 'sdl',
    paths: ['app/graphql/schema.graphql']
  },
  website: {
    template: 'carbon-multi-page',
    output: './public/graphql/schema',
    options: {
      appTitle: "Schema de l’API GraphQL de demarche.numerique.gouv.fr",
      appLogo: 'https://demarche.numerique.gouv.fr/logo-icon.png',
      siteRoot: '/graphql/schema',
      queryGenerationFactories: {
        ISO8601DateTime: new Date().toISOString(),
        ISO8601Date: new Date().toISOString(),
        BigInt: BigInt(Number.MAX_SAFE_INTEGER).toString()
      },
      externalLinks: [
        {
          href: 'https://demarche.numerique.gouv.fr',
          label: 'demarche.numerique.gouv.fr',
          position: 'header'
        },
        {
          href: 'https://github.com/demarche-numerique/demarche.numerique.gouv.fr',
          label: 'GitHub',
          position: 'header',
          kind: 'Github'
        }
      ],
      pages: [
        {
          title: 'Introduction',
          content: [
            {
              title: 'Welcome',
              content: `# Schema de l’API GraphQL de demarche.numerique.gouv.fr

L'API v2 suit le paradigme GraphQL. Si GraphQL est un lointain sujet pour vous, nous vous recommandons de prendre le temps de consulter les liens suivants :

* [Introduction aux concepts et raisons d’être de GraphQL](https://blog.octo.com/graphql-et-pourquoi-faire/) (en français)
* [Documentation officielle de la spécification GraphQL](https://graphql.org/) (en anglais)

## Point d’entrée et Schema GraphQL

* https://demarche.numerique.gouv.fr/api/v2/graphql
* [Schema GraphQL](https://github.com/demarche-numerique/demarche.numerique.gouv.fr/blob/main/app/graphql/schema.graphql)

Cette documentation de référence décrit le schéma et les règles de l’API. Les guides pas à pas (premiers appels, cas d’usage, synchronisation des dossiers) se trouvent dans la [documentation de l’API](https://doc.demarche.numerique.gouv.fr/api-graphql).
`
            },
            {
              title: 'Authentification',
              content: `# Authentification

Chaque requête porte un jeton d’API dans l’en-tête \`Authorization\` :

\`\`\`
Authorization: Bearer <jeton>
\`\`\`

## Jetons

Un administrateur crée ses jetons depuis son compte, dans la rubrique des jetons d’API. Un jeton :

* donne accès à toutes les démarches de l’administrateur, ou à une sélection d’entre elles ;
* est en **lecture seule**, ou en **lecture et écriture** : les mutations demandent un jeton en écriture ;
* n’est accepté que depuis les réseaux autorisés (adresses IPv4 ou IPv6, ou plages). Sans réseau renseigné, l’adresse du premier appel devient le réseau autorisé ;
* expire au plus tard un an après sa création.

## Refus

| Cas | Statut HTTP | \`extensions.code\` |
|---|---|---|
| Jeton expiré | 401 | \`unauthorized\` |
| Appel depuis un réseau non autorisé | 403 | \`forbidden\` |
| Jeton absent ou invalide (hors exceptions ci-dessous) | 403 | \`forbidden\` |

## Sans jeton

Sont accessibles sans jeton :

* l’introspection du schéma ;
* les requêtes \`getDemarcheDescriptor\` et \`getDemarcheDescriptors\` de la requête stockée \`ds-query-v2\` (paramètres \`queryId\` et \`operationName\`), qui renvoient les métadonnées des démarches publiques.
`
            },
            {
              title: 'Limites',
              content: `# Limites

| Limite | Valeur | En cas de dépassement |
|---|---|---|
| Requêtes par jeton | 400 par minute | HTTP 429, avec les en-têtes \`Retry-After\` et \`RateLimit-Reset\` |
| Éléments par page (\`first\`, \`last\`) | 100 par défaut et au plus | La page est tronquée à 100 éléments |
| Complexité d’une requête | 60 000 | Erreur, la requête n’est pas exécutée |
| Profondeur d’une requête | 15 niveaux | Erreur, la requête n’est pas exécutée |
| Taille d’une requête | 20 000 jetons lexicaux | Erreur, la requête n’est pas exécutée |
| Durée d’exécution | 30 secondes | Erreur \`timeout\` sur les champs non résolus |

La complexité d’une liste paginée est multipliée par la taille de page demandée. Une page complète de dossiers avec tous leurs champs reste sous la limite ; plusieurs pages complètes réunies dans une même requête (par alias) la dépassent.
`
            },
            {
              title: 'Erreurs',
              content: `# Erreurs

Les erreurs sont renvoyées dans le tableau \`errors\` de la réponse, chacune avec un \`message\` et un code dans \`extensions.code\` :

| \`extensions.code\` | Signification |
|---|---|
| \`unauthorized\` | Jeton expiré, ou objet hors de la portée du jeton |
| \`forbidden\` | Réseau non autorisé, ou jeton absent ou invalide |
| \`not_found\` | Objet introuvable (démarche, dossier, groupe instructeur…) |
| \`timeout\` | Durée d’exécution dépassée |
| \`graphql_parse_failed\` | Requête GraphQL ou JSON invalide |
| \`bad_request\` | Requête mal formée (variables, requête stockée inconnue…) |
| \`internal_server_error\` | Erreur interne, identifiée par \`extensions.exception_id\` à communiquer au support |

Les mutations renvoient leurs erreurs de validation dans le champ \`errors\` de leur résultat, et non dans le tableau \`errors\` de la réponse.
`
            }
          ]
        },
        {
          title: 'Webhooks',
          content: [
            {
              title: 'Livraisons',
              content: `# Livraisons

Un webhook est configuré sur une démarche avec la mutation \`webhookCreer\`, une fois la fonctionnalité activée sur la démarche (50 webhooks au plus par démarche). Il reçoit les évènements des types auxquels il est abonné (\`WebhookEventTypeEnum\`).

Les évènements sont livrés par lots de 100 au plus, dans leur ordre d’émission, quelques secondes après celle-ci, par une requête \`POST\` :

\`\`\`json
{
  "webhook_id": "V2ViaG9vay0x",
  "procedure_number": 1234,
  "events": [
    {
      "sequence": 98765,
      "type": "application_submitted",
      "application_number": 456789,
      "timestamp": "2026-12-01T10:15:00+01:00"
    }
  ]
}
\`\`\`

Les clés et les types d’évènements sont en anglais. \`procedure_number\` est le numéro de la démarche (\`Demarche.number\`) et \`application_number\` celui du dossier (\`Dossier.number\`). \`sequence\` croît d’un évènement à l’autre. Les évènements ne portent pas les données des dossiers : lisez-les avec l’API à partir de \`application_number\`.

* Une réponse 2xx valide la livraison ; tout autre statut, ou l’absence de réponse au bout de 15 secondes, est un échec.
* Les redirections ne sont pas suivies, et les adresses privées sont refusées.
* Un type d’évènement ajouté avec \`webhookModifier\` ne reçoit que les évènements émis à partir de la modification.
`
            },
            {
              title: 'Signatures',
              content: `# Signatures

Les livraisons suivent la spécification [Standard Webhooks](https://www.standardwebhooks.com). Chaque requête porte trois en-têtes :

| En-tête | Contenu |
|---|---|
| \`webhook-id\` | Identifiant de la livraison, identique d’une tentative à l’autre : il permet d’ignorer un lot déjà reçu |
| \`webhook-timestamp\` | Date de l’envoi, en secondes depuis l’epoch Unix |
| \`webhook-signature\` | Une ou plusieurs signatures \`v1,<signature>\`, séparées par des espaces |

La signature est le HMAC-SHA256, encodé en base64, du contenu \`<webhook-id>.<webhook-timestamp>.<corps de la requête>\`. La clé est le secret du webhook sans son préfixe \`whsec_\`, décodé depuis le base64.

Acceptez la livraison si l’une des signatures correspond, et rejetez un horodatage trop ancien pour vous prémunir contre le rejeu (la spécification recommande une tolérance de 5 minutes). Les bibliothèques Standard Webhooks font ces vérifications.

Le secret n’est renvoyé que par les mutations \`webhookCreer\` et \`webhookRenouvelerSecret\` : conservez-le.
`
            },
            {
              title: 'Relances',
              content: `# Relances et désactivation

Après un échec, le même lot est renvoyé, avec le même \`webhook-id\`, selon le calendrier suivant (à ±10 % près) : 5 secondes, 5 minutes, 30 minutes, 2 heures, 5 heures, 10 heures, 14 heures, 20 heures, puis 24 heures. Un en-tête \`Retry-After\` plus long dans la réponse est respecté, dans la limite de 24 heures. Les évènements suivants attendent : l’ordre de livraison est préservé.

Le webhook est désactivé automatiquement :

* après 10 tentatives consécutives en échec ;
* dès une réponse \`410 Gone\`.

Les administrateurs de la démarche sont alors prévenus par email, et le champ \`autoDisabledAt\` du webhook est renseigné. Les évènements continuent d’être enregistrés : \`webhookActiver\` reprend les livraisons là où elles s’étaient arrêtées, dans l’ordre. \`webhookDesactiver\` suspend les livraisons de la même façon.

Changer l’URL du webhook remet le calendrier des tentatives à zéro.
`
            },
            {
              title: 'Renouvellement du secret',
              content: `# Renouvellement du secret

La mutation \`webhookRenouvelerSecret\` génère un nouveau secret et le renvoie. L’argument \`delaiExpirationAncienSecret\` fixe en heures la période pendant laquelle l’ancien secret reste valide : 24 par défaut, 168 (7 jours) au plus, 0 pour l’invalider immédiatement.

Pendant cette période, chaque livraison porte deux signatures, l’une avec le nouveau secret, l’autre avec l’ancien. Déployez le nouveau secret avant la fin de la période, indiquée par le champ \`previousSecretExpiresAt\` du webhook.
`
            }
          ]
        }
      ]
    }
  }
};
