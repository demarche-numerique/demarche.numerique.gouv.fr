# frozen_string_literal: true

module DossierExportConcern
  extend ActiveSupport::Concern

  def spreadsheet_columns_csv(type_de_champs:, export_template: nil, inline_repetitions: {})
    spreadsheet_columns(with_etablissement: true, type_de_champs:, export_template:, format: :csv, inline_repetitions:)
  end

  def spreadsheet_columns_xlsx(type_de_champs:, export_template: nil, inline_repetitions: {})
    spreadsheet_columns(type_de_champs:, export_template:, format: :xlsx, inline_repetitions:)
  end

  def spreadsheet_columns_ods(type_de_champs:, export_template: nil, inline_repetitions: {})
    spreadsheet_columns(type_de_champs:, export_template:, format: :ods, inline_repetitions:)
  end

  def champ_values_for_export(type_de_champs, row_id: nil, export_template: nil, format:, inline_repetitions: {})
    type_de_champs.flat_map do |type_de_champ|
      inline_repetition = inline_repetitions[type_de_champ.stable_id]
      next inline_repetition_values_for_export(type_de_champ, inline_repetition, format:) if inline_repetition

      champ = champ_for_export(type_de_champ, row_id:)
      if export_template.present?
        export_template
          .columns_for_stable_id(type_de_champ.stable_id)
          .map { |exported_column| exported_column.libelle_with_value(champ, format:) }
      else
        type_de_champ.libelles_for_export.map do |(libelle, path)|
          [libelle, type_de_champ.champ_value_for_export(champ, path)]
        end
      end
    end
  end

  def spreadsheet_columns(type_de_champs:, with_etablissement: false, export_template: nil, format: nil, inline_repetitions: {})
    Sentry.set_tags(dossier: id)
    dossier_values_for_export(with_etablissement:, export_template:, format:) + champ_values_for_export(type_de_champs, export_template:, format:, inline_repetitions:)
  end

  private

  # The champ data of a type de champ of any revision, nil when blank or
  # hidden. Data the layout does not lay out is outside the revision, with no
  # condition left to hide it.
  def champ_for_export(type_de_champ, row_id: nil)
    public_id = type_de_champ.public_id(row_id)
    data = champ_layout.stored_champ_data(public_id)
    return nil if type_de_champ.champ_blank?(data)

    champ = champ_layout.champ(public_id)
    data if champ.nil? || champ.visible?
  end

  def inline_repetition_values_for_export(type_de_champ, inline_repetition, format:)
    row_ids = ProcedureExportService::RepetitionRow.row_ids(self, type_de_champ)

    (1..inline_repetition.max_rows).flat_map do |index|
      row_id = row_ids[index - 1]
      inline_repetition.columns_by_child.flat_map do |child, exported_columns|
        champ = row_id ? champ_for_export(child, row_id:) : nil
        exported_columns.map do |exported_column|
          libelle, value, type = exported_column.libelle_with_value(champ, format:)
          ["#{libelle} [#{index}]", value, type]
        end
      end
    end
  end

  def dossier_values_for_export(with_etablissement: false, export_template: nil, format:)
    if export_template.present?
      return export_template.dossier_exported_columns.map { _1.libelle_with_value(self, format:) }
    end

    columns = [
      ['ID', id.to_s],
      ['Email', user_email_for(:display)],
      ['FranceConnect ?', user_from_france_connect?],
    ]

    if procedure.for_individual?
      columns += [
        ['Civilité', individual&.gender],
        ['Nom', individual&.nom],
        ['Prénom', individual&.prenom],
        ['Dépôt pour un tiers', :for_tiers],
        ['Nom du mandataire', :mandataire_last_name],
        ['Prénom du mandataire', :mandataire_first_name],
      ]
      if procedure.ask_birthday
        columns += [['Date de naissance', individual&.birthdate]]
      end
    elsif with_etablissement
      columns += [
        ['Établissement SIRET', siret],
        ['Établissement siège social', etablissement&.siege_social],
        ['Établissement NAF', etablissement&.naf],
        ['Établissement libellé NAF', etablissement&.libelle_naf],
        ['Établissement Adresse', etablissement&.adresse],
        ['Établissement numero voie', etablissement&.numero_voie],
        ['Établissement type voie', etablissement&.type_voie],
        ['Établissement nom voie', etablissement&.nom_voie],
        ['Établissement complément adresse', etablissement&.complement_adresse],
        ['Établissement code postal', etablissement&.code_postal],
        ['Établissement localité', etablissement&.localite],
        ['Établissement code INSEE localité', etablissement&.code_insee_localite],
        ['Entreprise SIREN', etablissement&.entreprise_siren],
        ['Entreprise capital social', etablissement&.entreprise_capital_social],
        ['Entreprise numero TVA intracommunautaire', etablissement&.entreprise_numero_tva_intracommunautaire],
        ['Entreprise forme juridique', etablissement&.entreprise_forme_juridique],
        ['Entreprise forme juridique code', etablissement&.entreprise_forme_juridique_code],
        ['Entreprise nom commercial', etablissement&.entreprise_nom_commercial],
        ['Entreprise raison sociale', etablissement&.entreprise_raison_sociale],
        ['Entreprise SIRET siège social', etablissement&.entreprise_siret_siege_social],
        ['Entreprise code effectif entreprise', etablissement&.entreprise_code_effectif_entreprise],
        ['Entreprise date de création', etablissement&.entreprise_date_creation],
        ['Entreprise état administratif', etablissement&.entreprise_etat_administratif],
        ['Entreprise nom', etablissement&.entreprise_nom],
        ['Entreprise prénom', etablissement&.entreprise_prenom],
        ['Association RNA', etablissement&.association_rna],
        ['Association titre', etablissement&.association_titre],
        ['Association objet', etablissement&.association_objet],
        ['Association date de création', etablissement&.association_date_creation],
        ['Association date de déclaration', etablissement&.association_date_declaration],
        ['Association date de publication', etablissement&.association_date_publication],
      ]
    else
      columns << ['Entreprise raison sociale', etablissement&.entreprise_raison_sociale]
    end
    if procedure.chorusable? && procedure.chorus_configuration.complete?
      columns += [
        ['Domaine Fonctionnel', procedure.chorus_configuration.domaine_fonctionnel&.fetch("code") { '' }],
        ['Référentiel De Programmation', procedure.chorus_configuration.referentiel_de_programmation&.fetch("code") { '' }],
        ['Centre De Coût', procedure.chorus_configuration.centre_de_cout&.fetch("code") { '' }],
      ]
    end
    columns += [
      ['À archiver', :archived],
      ['État du dossier', Dossier.human_attribute_name("state.#{state}")],
      ['Dernière mise à jour le', :updated_at],
      ['Dernière mise à jour du dossier le', :last_champ_updated_at],
      ['Déposé le', :depose_at],
      ['Passé en instruction le', :en_instruction_at],
      procedure.sva_svr_rule? ? ["Date décision #{procedure.sva_svr_configuration.human_decision}", :sva_svr_decision_on] : nil,
      ['Traité le', :processed_at],
      ['Motivation de la décision', :motivation],
      ['Instructeurs', followers_instructeurs.map(&:email).join(' ')],
    ].compact

    if procedure.routing_enabled?
      columns << ['Groupe instructeur', groupe_instructeur.label]
    end

    columns
  end
end
