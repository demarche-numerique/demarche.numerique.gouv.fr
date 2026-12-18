# frozen_string_literal: true

# The card of a type de champ in the editor: what it is and how it will look,
# what its options ask, and what moves or removes it. Its properties are edited
# in the drawer (PropertiesComponent); the list item around it is NodeComponent.
class TypesDeChampEditor::CardComponent < ApplicationComponent
  include ChampHintsHelper

  DRAWER_ID = 'type-de-champ-drawer'

  attr_reader :type_de_champ

  # a type de champ of the draft, laid out: it knows what it sits with
  # editor_errors: what the draft holds against its types de champ, by stable
  # id (Procedure::ErrorsSummary#type_de_champ_messages)
  def initialize(type_de_champ:, focused: false, editor_errors: {})
    @type_de_champ = type_de_champ
    @focused = focused
    @editor_errors = editor_errors
  end

  # where the card of a type de champ shows what stands against it
  def self.errors_dom_id(stable_id) = "editor_errors_type_de_champ_#{stable_id}"

  private

  delegate :revision, to: :type_de_champ
  delegate :procedure, to: :revision

  def errors_dom_id = self.class.errors_dom_id(type_de_champ.stable_id)

  def siblings
    @siblings ||= type_de_champ.flat_siblings
  end

  def index
    @index ||= siblings.index(type_de_champ)
  end

  def type_label
    label = t(type_de_champ.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs', app_name: APPLICATION_NAME)

    if type_de_champ.header_section?
      t('.header_section_type', label:, level: type_de_champ.header_section_level_value)
    else
      label
    end
  end

  def error_messages
    @editor_errors.fetch(type_de_champ.stable_id, [])
  end

  # what its options ask of the usager, in the words the usager reads
  def infos
    [
      *type_infos,
      *constraint_hints(type_de_champ),
      (t('.infos.prefilled_referentiel') if type_de_champ.prefilled_by_type_de_champ),
    ].compact
  end

  def type_infos
    case type_de_champ.type_champ
    when 'decimal_number'
      [t('.infos.decimal_number')]
    when 'date'
      [
        (t('.infos.birthdate') if type_de_champ.birthdate?),
        (t('.infos.prefill_with_france_connect_information') if type_de_champ.prefill_with_france_connect_information?),
      ]
    when 'datetime'
      [t('.infos.datetime')]
    when 'repetition'
      [repetition_info]
    when 'piece_justificative'
      piece_justificative_infos
    when 'drop_down_list'
      [
        (t('.infos.drop_down_advanced') if type_de_champ.drop_down_advanced?),
        (t('.infos.drop_down_other') if type_de_champ.drop_down_other?),
      ]
    when 'multiple_drop_down_list'
      [(t('.infos.drop_down_advanced') if type_de_champ.drop_down_advanced?)]
    when 'dossier_link'
      [(t('.infos.procedures_limit', count: Array(type_de_champ.dossier_link_procedure_ids).compact_blank.size) if type_de_champ.procedures_limit?)]
    when 'explication'
      [
        (t('.infos.collapsible_explanation') if type_de_champ.collapsible_explanation_enabled?),
        (t('.infos.notice_explicative', filename: type_de_champ.notice_explicative.filename) if type_de_champ.notice_explicative.attached?),
      ]
    when 'carte'
      carte_infos
    when 'formatted'
      [(t('.infos.formatted_advanced', expression: type_de_champ.expression_reguliere) if type_de_champ.formatted_advanced? && type_de_champ.expression_reguliere.present?)]
    when 'pre_rempli'
      [(t('.infos.pre_rempli_hidden') if type_de_champ.pre_rempli_hidden?)]
    when 'referentiel'
      [(t('.infos.referentiel_ready') if referentiel_ready?)]
    else
      type_de_champ.france_connect? ? [t(".infos.france_connect.#{type_de_champ.type_champ}")] : []
    end
  end

  def repetition_info
    return if !type_de_champ.limit_repetitions?

    min = type_de_champ.min_repetitions.presence
    max = type_de_champ.max_repetitions.presence

    if min && max
      t('.infos.repetitions.both', min:, max:)
    elsif min
      t('.infos.repetitions.min_only', min:)
    elsif max
      t('.infos.repetitions.max_only', max:)
    end
  end

  def piece_justificative_infos
    families = type_de_champ.pj_format_families
      .map { t(it, scope: 'activerecord.attributes.type_de_champ.format_families') }

    [
      (t('.infos.pj_format_families', families: families.to_sentence) if type_de_champ.pj_limit_formats? && families.present?),
      (t('.infos.pj_auto_purge') if type_de_champ.pj_auto_purge?),
      (t('.infos.piece_justificative_template', filename: type_de_champ.piece_justificative_template.filename) if type_de_champ.piece_justificative_template.attached?),
    ]
  end

  def carte_infos
    layers = type_de_champ.editable_options.flatten(1)
      .filter_map { |(name, checked)| t(".layers.#{name}") if checked }

    [(t('.infos.carte_layers', layers: layers.to_sentence) if layers.present?)]
  end

  def referentiel_ready?
    type_de_champ.referentiel.try(:ready?)
  end

  # what the administrateur should know before publishing, short of an error
  def warnings
    [
      lock_warning,
      (t('.warnings.communes_html') if type_de_champ.communes?),
    ].compact
  end

  # explanations the page shows in a modal: out of the drawer, a modal itself
  def modal_buttons
    # the page of the annotations has no such modal
    return [] if type_de_champ.private?

    [
      ([t('.info_remontees_button'), api_champ_columns_admin_procedure_path(id: procedure.id, stable_id: type_de_champ.stable_id)] if api_champ_columns?),
      ([t('.communes_info_button'), commune_info_admin_procedure_path(id: procedure.id, stable_id: type_de_champ.stable_id)] if type_de_champ.communes?),
    ].compact
  end

  def api_champ_columns?
    type_de_champ.siret? || type_de_champ.communes? || type_de_champ.departements? || type_de_champ.address? || type_de_champ.epci?
  end

  def modal_button_options(src)
    {
      type: 'button',
      class: 'fr-btn fr-btn--tertiary-no-outline fr-btn--sm fr-btn--icon-left fr-icon-info-line',
      src:,
      data: { fr_opened: 'false', turbo_frame: 'api-champ-columns', action: 'lazy-modal#load' },
      aria: { controls: 'api-champ-columns-modal', haspopup: 'dialog' },
    }
  end

  def lock_warning
    case type_de_champ.type_champ_lock_reason
    when :used_by_routing_rules
      t('.warnings.used_by_routing_rules_html', link: link_to(t('.warnings.routing_link'), admin_procedure_groupe_instructeurs_path(procedure, anchor: 'routing-rules')))
    when :used_by_referentiel_urls
      t('.warnings.used_by_referentiel_urls_html', link: referentiel_link)
    when :used_by_ineligibilite_rules
      t('.warnings.used_by_ineligibilite_rules_html', link: link_to(t('.warnings.ineligibilite_link'), edit_admin_procedure_ineligibilite_rules_path(procedure)))
    end
  end

  def referentiel_link
    referentiel_type_de_champ = type_de_champ.referentiel_type_de_champ_using_url
    return t('.warnings.referentiel_link') if referentiel_type_de_champ.nil?

    link_to(t('.warnings.referentiel_link'), edit_admin_procedure_referentiel_path(procedure, referentiel_type_de_champ.stable_id), data: { turbo: false })
  end

  def move_button(direction)
    title = t(".move_#{direction}_title")

    button_to(
      send(:"move_#{direction}_admin_procedure_type_de_champ_path", procedure, type_de_champ.stable_id),
      method: :patch,
      class: "fr-btn fr-btn--tertiary-no-outline fr-icon-arrow-#{direction}-line move-#{direction}",
      title:
    ) { tag.span(title, class: 'fr-sr-only') }
  end

  def properties_button_options
    {
      type: 'button',
      class: 'fr-btn fr-btn--tertiary-no-outline fr-btn--icon-left fr-icon-settings-5-line',
      aria: { controls: DRAWER_ID, haspopup: 'dialog' },
      data: {
        fr_opened: 'false',
        action: 'type-de-champ-drawer#load',
        type_de_champ_drawer_url_param: edit_admin_procedure_type_de_champ_path(procedure, type_de_champ.stable_id),
        type_de_champ_drawer_stable_id_param: type_de_champ.stable_id,
        controller: (@focused ? 'autofocus' : nil),
      }.compact,
    }
  end

  def turbo_confirm
    if (prefilled_by = type_de_champ.prefilled_by_type_de_champ)
      t('.confirm_prefilled_removal', libelle: prefilled_by.libelle)
    else
      t('.confirm_removal')
    end
  end
end
