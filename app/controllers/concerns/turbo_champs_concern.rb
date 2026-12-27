# frozen_string_literal: true

module TurboChampsConcern
  extend ActiveSupport::Concern

  private

  def champs_to_turbo_update(params, champs)
    to_update = champs.filter { it.public_id.in?(params.keys) }
      .filter { it.refresh_after_update? || it.buffer_stream? }
      .flat_map { [it].concat(it.prefillable_champs) }
    to_show, to_hide = champs_to_toggle(champs, to_update)

    return to_show, to_hide, to_update
  end

  def champ_to_turbo_update(champ, champs)
    to_update = [champ].concat(champ.prefillable_champs)
    to_show, to_hide = champs_to_toggle(champs, to_update)

    return to_show, to_hide, to_update
  end

  def champs_to_toggle(champs, to_update)
    conditional = champs.filter { it.conditional? || it.in_repetition? }
    champs_to_show, champs_to_hide = (conditional - to_update).partition(&:visible?)
    # a section leaves the form once none of its titles and nothing it holds shows
    sections_to_show, sections_to_hide = conditional
      .filter { it.header_section? && !it.alternate_heading? }
      .partition(&:section_visible?)

    [
      ids_to_one_selector(champs_to_show.map(&:input_group_id) + sections_to_show.map(&:section_group_id)),
      ids_to_one_selector(champs_to_hide.map(&:input_group_id) + sections_to_hide.map(&:section_group_id)),
    ]
  end

  def ids_to_one_selector(ids)
    ids
      .map { "##{it}" }
      .join(',')
  end
end
