# frozen_string_literal: true

# Never shows the last response (nor the mapping example values copied from it)
# or the authentication data: the page is meant for support.
class Manager::ReferentielConfigurationComponent < ApplicationComponent
  MappingRow = Data.define(:jsonpath, :type, :usage, :used)

  def initialize(procedure:, revision:, type_de_champ:)
    @procedure = procedure
    @revision = revision
    @type_de_champ = type_de_champ
  end

  private

  attr_reader :procedure, :revision, :type_de_champ

  def referentiel = type_de_champ.referentiel

  def other_revision_link
    if revision.draft?
      link_to(t(".see_published"), helpers.referentiel_manager_procedure_path(procedure, stable_id: type_de_champ.stable_id)) if procedure.published_revision&.type_de_champ(type_de_champ.stable_id)&.referentiel?
    elsif procedure.draft_revision.type_de_champ(type_de_champ.stable_id)&.referentiel?
      link_to(t(".see_draft"), helpers.referentiel_manager_procedure_path(procedure, stable_id: type_de_champ.stable_id, revision: 'draft'))
    end
  end

  def champ_description
    parts = [type_de_champ.libelle, "stable_id #{type_de_champ.stable_id}", type_de_champ.private? ? t(".private") : t(".public")]
    parts << t(".in_repeatable_block", libelle: type_de_champ.enclosing_repetition.libelle) if type_de_champ.in_repetition?
    parts.join(" · ")
  end

  def test_url = ReferentielService.new(referentiel:).test_url

  def suggestion_template
    template = referentiel.json_template.deep_symbolize_keys
    substitutions = TiptapService.used_tags_and_libelle_for(template).to_h { |id, _| [id, "{#{id}}"] }
    TiptapService.new.to_texts_and_tags(template, substitutions, strip: false)
  end

  def mapping_rows
    @mapping_rows ||= type_de_champ.safe_referentiel_mapping.map do |jsonpath, options|
      if options[:prefill] == "1"
        stable_id = options[:prefill_stable_id]
        target = revision.type_de_champ(stable_id) if stable_id.present?
        MappingRow.new(jsonpath:, type: options[:type], usage: prefill_usage(options, stable_id, target), used: target.present?)
      else
        usage = display_usage(jsonpath, options)
        MappingRow.new(jsonpath:, type: options[:type], usage:, used: usage.present?)
      end
    end
  end

  def mapping_row(row)
    tag.tr do
      safe_join([
        tag.td(tag.code(safe_join(row.jsonpath.split(/(?<=\.)/), tag.wbr)), class: "cell-data"),
        tag.td(row.type.presence || "—", class: "cell-data"),
        tag.td(row.usage || "—", class: "cell-data"),
      ])
    end
  end

  def used_rows = mapping_rows.filter(&:used)

  def unused_rows = mapping_rows.reject(&:used)

  def prefill_usage(options, stable_id, target)
    return t(".usage.prefill_without_target") if stable_id.blank?
    return t(".usage.prefill_missing_target", stable_id:) if target.nil?

    usage = prefill_target_usage(target, stable_id)
    usage += t(".usage.target_in_repeatable_block", libelle: target.enclosing_repetition.libelle) if target.in_repetition?
    usage += t(".usage.only_while_brouillon") if type_de_champ.public? && target.private?
    usage += t(".usage.only_while_en_construction") if type_de_champ.private? && target.public?
    usage += t(".usage.display_ignored") if options[:display_usager] == "1" || options[:display_instructeur] == "1"
    usage
  end

  def prefill_target_usage(target, stable_id)
    if target.private?
      t(".usage.prefills_annotation", libelle: target.libelle, stable_id:)
    elsif type_de_champ.private?
      t(".usage.proposes", libelle: target.libelle, stable_id:)
    else
      t(".usage.prefills", libelle: target.libelle, stable_id:)
    end
  end

  # On an annotation, display_usager feeds the annotation form and
  # display_instructeur only the printed dossier.
  def display_usage(jsonpath, options)
    flags = [:usager, :instructeur].filter { options[:"display_#{it}"] == "1" }
    return if flags.empty?

    scope = type_de_champ.private? ? "displayed_private" : "displayed"
    t(".usage.#{scope}.#{flags.join('_and_')}", libelle: options[:libelle].presence || jsonpath)
  end
end
