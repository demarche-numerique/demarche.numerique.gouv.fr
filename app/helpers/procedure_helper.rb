# frozen_string_literal: true

module ProcedureHelper
  def procedure_libelle_with_number(procedure)
    "#{procedure.libelle} - n°#{procedure.id} "
  end

  def procedure_badge(procedure, alignment_class = '')
    if procedure.close? || procedure.depubliee? || procedure.brouillon?
      tag.span(t("activerecord.attributes.procedure.aasm_state.#{procedure.aasm_state}"), class: "fr-badge fr-badge--sm #{alignment_class}")
    end
  end

  def procedure_badge_class(procedure)
    if procedure.brouillon?
      'fr-badge--new'
    elsif procedure.publiee?
      'fr-badge--success'
    elsif procedure.close?
      'fr-badge--error'
    else
      'fr-badge--warning'
    end
  end

  # Procedures close at the start of auto_archive_on, i.e. 23:59 the day before.
  def procedure_auto_archive_datetime(procedure)
    format_deadline((procedure.auto_archive_on - 1.day).in_time_zone.end_of_day)
  end

  def procedure_auto_archive_time
    format_deadline(Time.zone.now.end_of_day, format: :deadline_time)
  end

  def url_or_email_to_lien_dpo(procedure)
    URI::MailTo.build([procedure.lien_dpo, "subject="]).to_s
  rescue URI::InvalidComponentError
    uri = Addressable::URI.parse(procedure.lien_dpo)
    return "//#{uri}" if uri.scheme.nil?
    uri.to_s if Loofah::HTML5::Scrub.allowed_uri?(uri.to_s)
  end

  def estimated_fill_duration_minutes(procedure)
    seconds = procedure.active_revision.estimated_fill_duration
    minutes = (seconds / 60.0).round
    [1, minutes].max
  end

  TERMINE_STATE_CHART_STYLES = {
    'accepte' => { color: 'var(--background-flat-success)', zIndex: 2 },
    'refuse' => { color: 'var(--background-flat-error)', zIndex: 1 },
    'sans_suite' => { color: '#FAD859', zIndex: 0 },
  }.freeze

  def termines_by_week_chart_series(termines_by_week)
    return termines_by_week if termines_by_week.blank?

    first_week_with_decision = termines_by_week.map { |series| series[:data].values.index(&:positive?) }.min
    # Without markers, a single point draws nothing.
    weeks_to_skip = [first_week_with_decision, termines_by_week.first[:data].size - 2].min

    termines_by_week.map do |series|
      series.merge(
        name: dossier_display_state(series[:name]),
        data: series[:data].drop(weeks_to_skip).to_h,
        **TERMINE_STATE_CHART_STYLES.fetch(series[:name])
      )
    end
  end

  # the editor of the side of the form a type de champ sits on
  def type_de_champ_editor_path(procedure, type_de_champ, **params)
    if type_de_champ.public?
      champs_admin_procedure_path(procedure, **params)
    else
      annotations_admin_procedure_path(procedure, **params)
    end
  end

  # the drawer open on the properties of the type de champ
  # (type_de_champ_drawer_controller reads the parameters)
  def type_de_champ_properties_path(procedure, type_de_champ, tab: nil)
    type_de_champ_editor_path(procedure, type_de_champ, properties: type_de_champ.stable_id, tab:)
  end

  def admin_procedures_back_path(procedure)
    statut = if procedure.discarded?
      'supprimees'
    else
      case procedure.aasm_state
      when 'brouillon'
        'brouillons'
      when 'close', 'depubliee'
        'archivees'
      else
        'publiees'
      end
    end
    admin_procedures_path(statut:)
  end

  def admin_procedures_back_label(procedure)
    return t('helpers.admin_procedures_back_label.discarded') if procedure.discarded?
    case procedure.aasm_state
    when 'brouillon'
      t('helpers.admin_procedures_back_label.brouillon')
    when 'close', 'depubliee'
      t('helpers.admin_procedures_back_label.close')
    else
      t('helpers.admin_procedures_back_label.publiee')
    end
  end

  def can_recreate_a_dossier_from_a_procedure?(procedure)
    procedure.closing_reason_internal_procedure? &&
    procedure.replaced_by_procedure.present? &&
    !procedure.replaced_by_procedure.discarded? &&
    procedure.replaced_by_procedure.path.present? # TODO: to remove when all path are added, cf: https://github.com/demarche-numerique/demarche.numerique.gouv.fr/pull/11453
  end

  def clone_api_token_names(api_tokens)
    api_tokens
      .map { t('administrateurs.procedures.clone.api_tokens.token', name: it.name, email: it.administrateur.email) }
      .to_sentence
  end
end
