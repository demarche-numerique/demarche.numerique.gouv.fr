# frozen_string_literal: true

require 'prawn/measurement_extensions'

def default_margin
  10
end

def section_indent_step
  15
end

def maybe_start_new_page(pdf, size)
  if pdf.cursor < size + default_margin
    pdf.start_new_page
  end
end

def carte_static_map_size
  300
end

# The map is rendered asynchronously (RenderCarteChampJob), so it can be
# missing, on an older dossier or right after a submission. The list of
# geometries that follows then stays the only representation, as before.
def add_carte_static_map(pdf, champ)
  return if !champ.static_map.attached?

  pdf.image StringIO.new(champ.static_map.download), width: carte_static_map_size, position: :center
  pdf.move_down default_margin
rescue ActiveStorage::Error, Prawn::Errors::UnsupportedImageType => e
  Sentry.capture_exception(e, tags: { dossier: champ.dossier_id, champ: champ.id })
  nil
end

def text_box(pdf, text, x, width)
  box = ::Prawn::Text::Box.new(text.to_s,
    document: pdf,
    width: width,
    overflow: :expand,
    at: [x, pdf.cursor])

  box.render
  box.height
end

def format_in_2_lines(pdf, label, text)
  min_height = [
    label.present? ? pdf.height_of_formatted([{ text: label, style: :bold, size: 12 }]) : nil,
    text.present? ? pdf.height_of_formatted([{ text: text }]) : nil,
  ].compact.sum
  maybe_start_new_page(pdf, min_height)

  pdf.pad_bottom(2) do
    pdf.font 'marianne', style: :bold, size: 12 do
      pdf.text label
    end
  end
  pdf.pad_bottom(default_margin) do
    pdf.text text
  end
end

def format_in_2_columns(pdf, label, text)
  min_height = [
    label.present? ? pdf.height_of_formatted([{ text: label }]) : nil,
    text.present? ? pdf.height_of_formatted([{ text: text }]) : nil,
  ].compact.max
  maybe_start_new_page(pdf, min_height)

  pdf.pad_bottom(default_margin) do
    height = [
      text_box(pdf, label, 0, 150),
      text_box(pdf, ':', 150, 10),
      text_box(pdf, text, 160, pdf.bounds.width - 160),
    ].max
    pdf.move_down height
  end
end

def add_title(pdf, title)
  maybe_start_new_page(pdf, 100)

  pdf.pad(default_margin) do
    pdf.font 'marianne', style: :bold, size: 20 do
      pdf.text title
    end
  end
end

def add_section_title(pdf, title, level = 1)
  maybe_start_new_page(pdf, 100)

  pdf.indent((level - 1) * section_indent_step) do
    pdf.pad_bottom(default_margin) do
      pdf.font 'marianne', style: :bold, size: 14 do
        pdf.text title
      end
    end
  end
end

def add_identite_individual(pdf, individual)
  pdf.pad_bottom(default_margin) do
    format_in_2_columns(pdf, "Civilité", individual.gender)
    format_in_2_columns(pdf, "Nom", individual.nom)
    format_in_2_columns(pdf, "Prénom", individual.prenom)

    if individual.birthdate.present?
      format_in_2_columns(pdf, "Date de naissance", try_format_date(individual.birthdate))
    end
  end
end

def add_identite_etablissement(pdf, etablissement)
  pdf.pad_bottom(default_margin) do
    format_in_2_columns(pdf, "SIRET", etablissement.siret)
    format_in_2_columns(pdf, "SIRET du siège social", etablissement.entreprise.siret_siege_social) if etablissement.entreprise.siret_siege_social.present?
    format_in_2_columns(pdf, "Dénomination", raison_sociale_or_name(etablissement))
    format_in_2_columns(pdf, "Forme juridique ", etablissement.entreprise_forme_juridique)

    if etablissement.entreprise_capital_social.present?
      format_in_2_columns(pdf, "Capital social ", pretty_currency(etablissement.entreprise_capital_social))
    end

    format_in_2_columns(pdf, "Libellé NAF ", etablissement.libelle_naf)
    format_in_2_columns(pdf, "Code NAF ", etablissement.naf)
    format_in_2_columns(pdf, "Date de création ", try_format_date(etablissement.entreprise.date_creation))

    if etablissement.entreprise_etat_administratif.present?
      format_in_2_columns(pdf, "État administratif", humanized_entreprise_etat_administratif(etablissement))
    end

    if @acls[:include_infos_administration]
      if etablissement.entreprise_effectif_mensuel.present?
        format_in_2_columns(pdf, "Effectif mensuel #{try_format_mois_effectif(etablissement)} de l'établissement (URSSAF ou MSA) ", number_with_delimiter(etablissement.entreprise_effectif_mensuel.to_s))
      end
      if etablissement.entreprise_effectif_annuel_annee.present?
        format_in_2_columns(pdf, "Effectif moyen annuel #{etablissement.entreprise_effectif_annuel_annee} de l’unité légale (URSSAF ou MSA) ", number_with_delimiter(etablissement.entreprise_effectif_annuel.to_s))
      end
    end

    format_in_2_columns(pdf, "Effectif (ISPF) ", effectif(etablissement))
    format_in_2_columns(pdf, "Code effectif ", etablissement.entreprise.code_effectif_entreprise)
    if etablissement.entreprise.numero_tva_intracommunautaire.present?
      format_in_2_columns(pdf, "Numéro de TVA intracommunautaire ", etablissement.entreprise.numero_tva_intracommunautaire)
    end
    format_in_2_columns(pdf, "Adresse ", etablissement.adresse)

    if etablissement.association?
      format_in_2_columns(pdf, "Numéro RNA ", etablissement.association_rna)
      format_in_2_columns(pdf, "Titre ", etablissement.association_titre)
      format_in_2_columns(pdf, "Objet ", etablissement.association_objet)
      format_in_2_columns(pdf, "Date de création ", try_format_date(etablissement.association_date_creation))
      format_in_2_columns(pdf, "Date de publication ", try_format_date(etablissement.association_date_publication))
      format_in_2_columns(pdf, "Date de déclaration ", try_format_date(etablissement.association_date_declaration))
    end
  end
end

def add_quotient_familial(pdf, qf_data)
  qf = qf_data["quotient_familial"]
  allocataires = qf_data["allocataires"]
  enfants = qf_data["enfants"]
  adresse = qf_data["adresse"]

  pdf.pad_bottom(default_margin) do
    if qf.present?
      pdf.font 'marianne', style: :bold do
        pdf.text "Quotient familial #{qf['fournisseur']} :"
      end

      format_in_2_columns(pdf, "Valeur", number_with_delimiter(qf["valeur"], delimiter: " "))
      format_in_2_columns(pdf, "Période effective", I18n.l(Date.parse(qf["periode_effective"]), format: "%m/%Y"))
    end

    allocataires&.each_with_index do |allocataire, index|
      suffix = allocataires.size > 1 ? " #{index + 1}" : ""

      pdf.font 'marianne', style: :bold do
        pdf.text "Allocataire#{suffix} :"
      end

      add_individual_for_quotient_familial(pdf, allocataire)
    end

    enfants&.each_with_index do |enfant, index|
      suffix = enfants.size > 1 ? " #{index + 1}" : ""

      pdf.font 'marianne', style: :bold do
        pdf.text "Enfant#{suffix} :"
      end

      add_individual_for_quotient_familial(pdf, enfant)
    end

    if adresse.present?
      pdf.font 'marianne', style: :bold do
        pdf.text "Adresse de la famille :"
      end

      format_in_2_columns(pdf, "Identité du destinataire", adresse["destinataire"])
      format_in_2_columns(pdf, "Adresse", format_adresse_for_quotient_familial(adresse))
    end
  end
end

def add_individual_for_quotient_familial(pdf, individual)
  if individual["nom_naissance"].present?
    format_in_2_columns(pdf, "Nom de naissance", individual["nom_naissance"])
  end

  if individual["nom_usage"].present?
    format_in_2_columns(pdf, "Nom d'usage", individual["nom_usage"])
  end

  if individual["prenoms"].present?
    format_in_2_columns(pdf, "Prénoms", individual["prenoms"])
  end

  if individual["date_naissance"].present?
    format_in_2_columns(
      pdf,
      "Date de naissance",
      I18n.l(Date.parse(individual["date_naissance"]), format: :short)
    )
  end

  if individual["sexe"].present?
    format_in_2_columns(pdf, "Sexe", individual["sexe"])
  end
end

def format_adresse_for_quotient_familial(adresse)
  [
    adresse["complement_information"],
    adresse["complement_information_geographique"],
    adresse["lieu_dit"],
    adresse["numero_libelle_voie"],
    adresse["code_postal_ville"],
    adresse["pays"],
  ].compact.join(", ")
end

def add_single_champ(pdf, champ)
  tdc = champ.type_de_champ
  return if champ.conditional? && !champ.visible?
  return if @acls[:for_usager] && champ.hidden_from_usager?

  case champ.type
  when 'Champs::PieceJustificativeChamp'
    format_in_2_lines(pdf, tdc.libelle, champ.piece_justificative_file.map { |pj| "- #{pj.filename}" }.join("\n"))
  when 'Champs::HeaderSectionChamp'
    libelle = if @dossier.auto_numbering_section_headers_for?(tdc)
      "#{@dossier.index_for_section_header(tdc)}. #{tdc.libelle}"
    else
      tdc.libelle
    end

    add_section_title(pdf, libelle, champ.level)
  when 'Champs::ExplicationChamp'
    format_in_2_lines(pdf, tdc.libelle, strip_tags(tdc.description))
  when 'Champs::CarteChamp'
    # Check the room for the libelle and the map together before printing
    # anything: a page break between the two would strand the libelle alone at
    # the bottom of the page (cf. format_in_2_lines).
    if champ.static_map.attached?
      libelle_height = pdf.height_of_formatted([{ text: tdc.libelle, style: :bold, size: 12 }])
      maybe_start_new_page(pdf, libelle_height + carte_static_map_size)
    end

    pdf.pad_bottom(4) do
      pdf.font 'marianne', style: :bold, size: 12 do
        pdf.text tdc.libelle
      end

      add_carte_static_map(pdf, champ)

      pdf.indent(default_margin) do
        champ.geo_areas.each do |area|
          pdf.text "- #{clean_string_for_pdf(area.label)}"
          if area.description.present?
            pdf.indent(8) do
              pdf.pad_bottom(4) do
                pdf.text clean_string_for_pdf(area.description)
              end
            end
          end
        end
      end
    end
  when 'Champs::SiretChamp'
    pdf.font 'marianne', style: :bold do
      pdf.text tdc.libelle
    end
    if champ.etablissement.present?
      add_identite_etablissement(pdf, champ.etablissement)
    elsif champ.awaiting_fix?
      pdf.pad_bottom(default_margin) do
        format_in_2_columns(pdf, "SIRET", champ.siret)
        pdf.text "Les informations sur l’entreprise n’ont pas pu être récupérées."
      end
    end
  when 'Champs::IntegerNumberChamp', 'Champs::DecimalNumberChamp'
    value = champ.blank? ? 'Non communiqué' : number_with_delimiter(champ.to_s)
    format_in_2_lines(pdf, tdc.libelle, value)
  when 'Champs::AddressChamp'
    value = champ.blank? ? 'Non communiqué' : champ.to_s
    format_in_2_lines(pdf, tdc.libelle, value)
    if champ.full_address? && champ.france?
      format_in_2_lines(pdf, "Code INSEE :", champ.commune&.fetch(:code))
      format_in_2_lines(pdf, "Code Postal :", champ.commune&.fetch(:postal_code))
      format_in_2_lines(pdf, "Département :", champ.departement_code_and_name)
    end
  when 'Champs::CommuneChamp'
    value = champ.blank? ? 'Non communiqué' : champ.to_s
    format_in_2_lines(pdf, tdc.libelle, value)
    format_in_2_lines(pdf, "Code Postal :", champ.code_postal) if champ.code_postal?
    format_in_2_lines(pdf, "Département :", champ.departement_code_and_name) if champ.departement?
  when 'Champs::TextareaChamp'
    value = champ.blank? ? 'Non communiqué' : champ.to_s
    format_in_2_lines(pdf, tdc.libelle, clean_string_for_pdf(value))
  when 'Champs::QuotientFamilialChamp', 'Champs::AAHChamp', 'Champs::AEEHChamp', 'Champs::EtudiantBoursierChamp', 'Champs::ARSChamp'
    if champ.fc_data_correct?
      pdf.font 'marianne', style: :bold do
        pdf.text champ.libelle
      end
      add_quotient_familial(pdf, champ.value_json['api_part']) if champ.type == 'Champs::QuotientFamilialChamp'
    else
      format_in_2_lines(pdf, champ.libelle, champ.piece_justificative_file.map { |pj| "- #{pj.filename}" }.join("\n"))
    end
  else
    value = champ.blank? ? 'Non communiqué' : champ.to_s
    format_in_2_lines(pdf, tdc.libelle, value)
  end
end

def add_champs(pdf, champs)
  current_indent = 0

  champs.each do |champ|
    if champ.type == 'Champs::HeaderSectionChamp'
      next if champ.conditional? && !champ.visible?
      current_indent = champ.level * section_indent_step
      add_single_champ(pdf, champ)
    elsif champ.repetition?
      pdf.indent(current_indent) do
        champ.rows.each do |row|
          row.flat_children.each do |inner_champ|
            add_single_champ(pdf, inner_champ)
          end
        end
      end
    else
      pdf.indent(current_indent) do
        add_single_champ(pdf, champ)
      end
    end
  end
end

def add_message(pdf, message)
  sender = message.redacted_email
  if message.sent_by_system?
    sender = 'Email automatique'
  elsif message.sent_by?(@dossier.user)
    sender = @dossier.user_email_for(:display)
  end

  format_in_2_lines(pdf, "#{sender}, #{try_format_datetime(message.created_at, format: :short_with_time)}",
    ActionView::Base.full_sanitizer.sanitize(clean_string_for_pdf(message.body)))
end

def add_avis(pdf, avis)
  title = "Avis demandé à #{avis.email_to_display}#{avis.confidentiel? ? ' (confidentiel)' : ''} :"

  message = "« #{avis.introduction} »"
  answer = avis.answer || 'En attente de réponse'

  binary_question = avis.question_label ? "« #{avis.question_label} »" : nil
  binary_answer = if binary_question.present?
    [true, false].include?(avis.question_answer) ? t("question_answer.#{avis.question_answer}", scope: 'helpers.label') : 'En attente de réponse'
  else
    nil
  end

  min_height = [
    pdf.height_of_formatted([{ text: title, style: :bold, size: 12 }]),

    pdf.height_of_formatted([{ text: message, size: 12 }]),
    pdf.height_of_formatted([{ text: answer, size: 12 }]),

    binary_question.present? ? pdf.height_of_formatted([{ text: binary_question, size: 12 }]) : nil,
    binary_answer.present? ? pdf.height_of_formatted([{ text: binary_answer, size: 12 }]) : nil,
  ].compact.sum

  maybe_start_new_page(pdf, min_height)

  pdf.pad_bottom(default_margin) do
    pdf.pad_bottom(2) do
      pdf.font 'marianne', style: :bold, size: 12 do
        pdf.text title
      end
    end

    pdf.font 'marianne', size: 12 do
      pdf.text clean_string_for_pdf(message), color: "666666"
      pdf.text clean_string_for_pdf(answer)
    end

    if binary_question.present?
      pdf.pad_top(4) do
        pdf.font 'marianne', size: 12 do
          pdf.text clean_string_for_pdf(binary_question), color: "666666"
          pdf.text binary_answer
        end
      end
    end
  end
end

def add_etat_dossier(pdf, dossier)
  pdf.pad_bottom(default_margin) do
    pending_correction = dossier.pending_correction? ? " (en attente de correction)" : nil
    pdf.text "Ce dossier est <b>#{clean_string_for_pdf(dossier_display_state(dossier, lower: true))}#{pending_correction}</b>.", inline_format: true
  end
end

def add_etats_dossier(pdf, dossier)
  if dossier.depose_at.present?
    format_in_2_columns(pdf, "Déposé le", try_format_datetime(dossier.depose_at, format: :short_with_time))
  end

  if dossier.pending_correction?
    format_in_2_columns(pdf, "Correction demandée le", try_format_datetime(dossier.pending_corrections.first.created_at, format: :short_with_time))
  end

  if dossier.en_instruction_at.present?
    format_in_2_columns(pdf, "En instruction le", try_format_datetime(dossier.en_instruction_at, format: :short_with_time))
  end

  if dossier.sva_svr_decision_triggered_at.present?
    format_in_2_columns(pdf, "Décision #{dossier.procedure.sva_svr_configuration.human_decision} prise le", try_format_datetime(dossier.sva_svr_decision_triggered_at, format: :short_with_time))
  elsif dossier.sva_svr_decision_on.present?
    value = if dossier.pending_correction?
      "#{dossier.sva_svr_decision_in_days} jours après la correction"
    else
      try_format_date(dossier.sva_svr_decision_on)
    end

    format_in_2_columns(pdf, "Date prévisionnelle #{dossier.procedure.sva_svr_configuration.human_decision}", value)
  end

  if dossier.processed_at.present?
    format_in_2_columns(pdf, "Décision le", try_format_datetime(dossier.processed_at, format: :short_with_time))
  end

  # The acknowledgement is not reset when the dossier goes back to review, so skip one predating the current decision.
  if dossier.termine_and_accuse_lecture? && dossier.accuse_lecture_agreement_at.present? && dossier.accuse_lecture_agreement_at >= dossier.processed_at.to_date
    format_in_2_columns(pdf, "Accusé de lecture le", try_format_datetime(dossier.accuse_lecture_agreement_at, format: :short))
  end
end

prawn_document(page_size: "A4") do |pdf|
  pdf.font_families.update('marianne' => {
    normal: Rails.root.join('lib/prawn/fonts/marianne/marianne-regular.ttf'),
    bold: Rails.root.join('lib/prawn/fonts/marianne/marianne-bold.ttf'),
  })
  pdf.font 'marianne'
  pdf.fallback_fonts = ['Helvetica']

  pdf.pad_bottom(40) do
    pdf.image DOSSIER_PDF_EXPORT_LOGO_SRC, width: 300, position: :center
    add_pdf_draft_warning(pdf, @dossier)
  end

  format_in_2_columns(pdf, 'Dossier n°', @dossier.id.to_s)
  format_in_2_columns(pdf, 'Démarche', @dossier.procedure.libelle)
  format_in_2_columns(pdf, 'Organisme', @dossier.procedure.organisation_name)

  add_etat_dossier(pdf, @dossier)

  if @dossier.motivation.present?
    format_in_2_columns(pdf, "Motif de la décision", clean_string_for_pdf(@dossier.motivation))
  end
  add_title(pdf, 'Historique')
  add_etats_dossier(pdf, @dossier)

  add_title(pdf, "Identité du demandeur")

  if @dossier.france_connected_with_one_identity?
    format_in_2_columns(pdf, 'Informations FranceConnect', france_connect_informations(@dossier.user.france_connect_informations.first))
  end

  format_in_2_columns(pdf, "Email", @dossier.user_email_for(:display))

  if @dossier.individual.present?
    add_identite_individual(pdf, @dossier.individual)
  elsif @dossier.etablissement.present?
    add_identite_etablissement(pdf, @dossier.etablissement)
  elsif @dossier.siret.present?
    format_in_2_columns(pdf, "SIRET", @dossier.siret)
  end

  add_title(pdf, 'Formulaire')
  add_champs(pdf, @dossier.public_root_champs)

  if @acls[:include_infos_administration] && @dossier.has_annotations?
    add_title(pdf, "Annotations privées")
    add_champs(pdf, @dossier.private_root_champs)
  end

  if (@acls[:include_infos_administration] || @acls[:include_avis_for_expert]) && @dossier.avis.present?
    add_title(pdf, "Avis")
    avis_to_print = @acls[:only_for_expert] ? @dossier.avis_for_expert(@acls[:only_for_expert]) : @dossier.avis
    avis_to_print.each do |avis|
      add_avis(pdf, avis)
    end
  end

  if @acls[:include_messagerie] && @dossier.commentaires.present?
    add_title(pdf, 'Messagerie')
    # use preloaded association
    @dossier.commentaires.sort_by(&:created_at).each do |commentaire|
      add_message(pdf, commentaire)
    end
  end

  pdf.number_pages '<page> / <total>', at: [pdf.bounds.right - 80, pdf.bounds.bottom], align: :right, size: 10
end
