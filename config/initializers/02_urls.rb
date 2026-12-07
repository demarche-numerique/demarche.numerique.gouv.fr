# frozen_string_literal: true

# rubocop:disable DS/ApplicationName
# API URLs
API_ADRESSE_URL = ENV.fetch("API_ADRESSE_URL", "https://data.geopf.fr/geocodage")
API_ENTREPRISE_URL = ENV.fetch("API_ENTREPRISE_URL", "https://entreprise.api.gouv.fr")
API_EDUCATION_URL = ENV.fetch("API_EDUCATION_URL", "https://data.education.gouv.fr/api/records/1.0")
API_GEO_URL = ENV.fetch("API_GEO_URL", "https://geo.api.gouv.fr")
API_PARTICULIER_URL = ENV.fetch("API_PARTICULIER_URL", "https://particulier.api.gouv.fr")
API_TCHAP_URL = ENV.fetch("API_TCHAP_URL", "https://matrix.agent.tchap.gouv.fr/_matrix/identity/api/v1")
TCHAP_HOMESERVER_URL = ENV["TCHAP_HOMESERVER_URL"].presence || "https://matrix.agent.externe.tchap.gouv.fr"
API_RNF_URL = ENV.fetch("API_RNF_URL", "https://sir.ines-api-m2m.interieur.gouv.fr/rnf/v1")
API_RECHERCHE_ENTREPRISE_URL = ENV.fetch("API_RECHERCHE_ENTREPRISE_URL", "https://recherche-entreprises.api.gouv.fr")
BREVO_API_URL = ENV.fetch("BREVO_API_URL", "https://in-automate.sendinblue.com/api/v2")
BREVO_API_V3_URL = ENV.fetch("BREVO_API_V3_URL", "https://api.brevo.com/v3")
UNIVERSIGN_API_URL = ENV.fetch("UNIVERSIGN_API_URL", "https://ws.universign.eu/tsa/post/")
CERTIGNA_API_URL = ENV.fetch("CERTIGNA_API_URL", "https://timestamp.dhimyotis.com/api/v1/")
FEATURE_UPVOTE_URL = ENV.fetch("FEATURE_UPVOTE_URL", "https://demarches-simplifiees.featureupvote.com")
WEASYPRINT_URL = ENV.fetch("WEASYPRINT_URL", nil)

# Internal URLs
FOG_OPENSTACK_URL = ENV.fetch("FOG_OPENSTACK_URL", "https://auth.cloud.ovh.net")
DS_PROXY_URL = ENV.fetch("DS_PROXY_URL", "")
DS_PROXY_URL_ALTERNATE = ENV.fetch("DS_PROXY_URL_ALTERNATE", "")

# External services URLs
WEBINAIRE_URL = "https://app.livestorm.co/demarches-simplifiees"
REPLAY_WEBINAIRE_URL = "https://webinaire.bbb-dinum-scalelite.visio.education.fr/playback/presentation/2.3/61e131c1d5a2ebac8e1570a43c03064a8eaaeebe-1782993030421"

DOC_URL = ENV.fetch("DOC_URL", "https://doc.demarche.numerique.gouv.fr")
DOC_NOUVEAUTES_URL = [DOC_URL, "nouveautes"].join("/")
USAGER_TUTORIAL_URL = [DOC_URL, "tutoriels", "tutoriel-usager"].join("/")
EXPERT_TUTORIAL_URL = [DOC_URL, "tutoriels", "tutoriel-expert-invite"].join("/")
DEMO_VIDEO_URL = [DOC_URL, "#consultez-notre-demonstration-en-ligne-pour-decouvrir-notre-outil-en-cliquant-ici"].join("/")
ADMINISTRATEUR_TUTORIAL_URL = [DOC_URL, "tutoriels", "tutoriel-administrateur"].join("/")
EMAILS_AUTOMATIQUES_DOC_URL = "#{ADMINISTRATEUR_TUTORIAL_URL}#les-e-mails-automatiques"
INSTRUCTEUR_TUTORIAL_URL = [DOC_URL, "tutoriels", "tutoriel-instructeur"].join("/")
CADRE_JURIDIQUE_URL = [DOC_URL, "tutoriels/video-le-cadre-juridique"].join("/")
LISTE_DES_DEMARCHES_URL = [DOC_URL, "listes-des-demarches"].join("/")
CGU_URL = ENV.fetch("CGU_URL", [DOC_URL, "cgu"].join("/"))
MENTIONS_LEGALES_URL = ENV.fetch("MENTIONS_LEGALES_URL", "/mentions-legales")
ACCESSIBILITE_URL = ENV.fetch("ACCESSIBILITE_URL", "/declaration-accessibilite")
ROUTAGE_URL = ENV.fetch("ROUTAGE_URL", [DOC_URL, "pour-aller-plus-loin", "routage"].join("/"))
ELIGIBILITE_URL = ENV.fetch("ELIGIBILITE_URL", [DOC_URL, "pour-aller-plus-loin", "eligibilite-des-dossiers"].join("/"))
API_DOC_URL = [DOC_URL, "api-graphql"].join("/")
API_TOKENS_DOC_URL = [API_DOC_URL, "jeton-dauthentification", "gerer-les-jetons"].join("/")
API_GRAPHQL_CLIENT_DOC_URL = [API_DOC_URL, "premiers-pas-client-graphql"].join("/")
WEBHOOK_DOC_URL = [DOC_URL, "api-graphql", "webhooks"].join("/")
WEBHOOK_ALTERNATIVE_DOC_URL = [DOC_URL, "api-graphql", "cas-dusages-exemple-dimplementation", "synchroniser-les-dossiers-modifies-sur-ma-demarche"].join("/")
ARCHIVAGE_DOC_URL = [DOC_URL, "pour-aller-plus-loin", "archivage-longue-duree-des-demarches"].join("/")
DOC_INTEGRATION_MONAVIS_URL = [DOC_URL, "tutoriels", "integration-du-bouton-mon-avis"].join("/")
DOC_PROCEDURE_EXPIRES_URL = [DOC_URL, "expiration-et-suppression-des-dossiers"].join("/")
DOC_EXPORT_TEMPLATE_URL = [DOC_URL, "tutoriels/tutoriel-instructeur#c.-personnaliser-les-exports"].join("/")
DOC_REFERENTIEL_URL = [DOC_URL, "tutoriels", "champ-referentiel-avance-a-configurer"].join("/")
DOC_PREFILL_URL = [DOC_URL, "pour-aller-plus-loin", "api-de-preremplissage"].join("/")
DOC_CARTOGRAPHIE_URL = [DOC_URL, "pour-aller-plus-loin", "cartographie"].join("/")
DOC_PRISE_DE_RDV_URL = [DOC_URL, "pour-aller-plus-loin", "prise-de-rdv"].join("/")
DOC_INSTRUCTEUR_RDV_URL = "#{INSTRUCTEUR_TUTORIAL_URL}#la-prise-de-rendez-vous"
DOC_AVIS_EXPERTS_URL = "#{ADMINISTRATEUR_TUTORIAL_URL}#id-12.-la-gestion-des-avis-experts-invites-de-votre-demarche"
DOC_ESTIMATION_DUREE_URL = "#{ADMINISTRATEUR_TUTORIAL_URL}#h.-estimation-de-la-duree-de-remplissage"

STATUS_PAGE_URL = ENV.fetch("STATUS_PAGE_URL", "https://status.demarche.numerique.gouv.fr")
DEMANDE_INSCRIPTION_ADMIN_PAGE_URL = ENV.fetch("DEMANDE_INSCRIPTION_ADMIN_PAGE_URL", "https://demarche.numerique.gouv.fr/commencer/demande-d-inscription-a-demarches-simplifiees")
MATOMO_IFRAME_URL = ENV.fetch("MATOMO_IFRAME_URL", "https://#{ENV.fetch('MATOMO_HOST', 'stats.data.gouv.fr')}/index.php?module=CoreAdminHome&action=optOut&language=fr&&fontColor=333333&fontSize=16px&fontFamily=Muli")
# rubocop:enable DS/ApplicationName
