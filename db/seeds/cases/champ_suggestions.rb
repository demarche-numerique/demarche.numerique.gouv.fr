# frozen_string_literal: true

# Two published procedures tied by the champ matching: a usager who deposited
# a dossier on procedures.suggestions_source now starts a brouillon on
# procedures.suggestions_target. Both carry the same six champs (text,
# textarea, date, datetime, email, phone), matched one to one by confirmed
# TypeDeChampMatch rows. Load in a spec with `seed "cases/champ_suggestions"`.
#
# The :champ_matching flag and the suggestions themselves are left to the spec:
#   [procedures.suggestions_target, procedures.suggestions_source].each { Flipper.enable(:champ_matching, ProcedureFlipperActor.new(it.id)) }
#   dossiers.suggestions_brouillon.build_champ_suggestions!

ActiveRecord::Base.transaction do
  champs = {
    "text" => ["Prénom", "Marlène"],
    "textarea" => ["Actions de communication", "Affichage, notes de service,\nréunions d’information"],
    "date" => ["Date de naissance", "1985-03-12"],
    "datetime" => ["Date et heure du rendez-vous", "2025-10-10T08:35:00+02:00"],
    "email" => ["Adresse électronique", "marlene@exemple.fr"],
    "phone" => ["Téléphone", "0612345678"],
  }

  source, target = ["source", "cible"].map do |role|
    procedure = Procedure.new(
      libelle: "Démarche de démonstration (suggestions, #{role})",
      description: "Une démarche de démonstration des suggestions de valeurs.",
      cadre_juridique: "https://www.legifrance.gouv.fr/",
      lien_site_web: "https://www.exemple.fr",
      duree_conservation_dossiers_dans_ds: 3,
      max_duree_conservation_dossiers_dans_ds: Procedure::OLD_MAX_DUREE_CONSERVATION,
      for_individual: true,
      administrateurs: [administrateurs.default],
      zones: [zones.default],
      service: services.default
    )
    procedure.draft_revision = procedure.revisions.build
    procedure.save!

    champs.each do |type_champ, (libelle, _)|
      type_de_champ = procedure.draft_revision.add_type_de_champ(type_champ:, libelle:, mandatory: false)
      raise type_de_champ.errors.full_messages.to_sentence if type_de_champ.errors.any?
    end

    procedure.publish_or_reopen!(administrateurs.default, "demarche-demo-suggestions-#{role}")
    instructeurs.default.assign_to_procedure(procedure)
    procedure
  end

  procedures.label suggestions_source: source, suggestions_target: target

  new_dossier = lambda do |label, procedure|
    dossier = dossiers.create(
      label,
      user: users.usager,
      revision: procedure.active_revision,
      groupe_instructeur: procedure.defaut_groupe_instructeur,
      individual: Individual.new(gender: "Mme", nom: "Dupont", prenom: "Marlène", birthdate: Date.new(1985, 3, 12)),
      autorisation_donnees: true
    )
    dossier.build_default_values
    dossier
  end

  source_dossier = new_dossier.call(:suggestions_source, source)
  source_dossier.revision.public_root_type_de_champs.each do |type_de_champ|
    champ = source_dossier.champ_for_update(type_de_champ, updated_by: users.usager.email)
    champ.update!(value: champs.fetch(type_de_champ.type_champ).last)
  end
  source_dossier.state = Dossier.states.fetch(:en_construction)
  processed_at = DossierWithReferenceDate.assign(source_dossier, reference_date: 1.day.ago)
  source_dossier.traitements.passer_en_construction(processed_at:)
  source_dossier.submitted_revision_id = source_dossier.revision_id
  source_dossier.save!

  new_dossier.call(:suggestions_brouillon, target)

  # Stored in canonical order: the source was created first, so it sits on the left.
  overlap = ProcedureUserOverlap.create!(left_procedure: source, right_procedure: target, common_users_count: 30, champs_computed_at: Time.current)
  source.published_revision.public_root_type_de_champs.zip(target.published_revision.public_root_type_de_champs).each do |left, right|
    overlap.type_de_champ_matches.create!(left_stable_id: left.stable_id, right_stable_id: right.stable_id, common_users_count: 30, matching_users_count: 30)
  end
end
