# frozen_string_literal: true

module DossierSectionsConcern
  extend ActiveSupport::Concern

  def auto_numbering_section_headers_for?(type_de_champ)
    type_de_champ.section_numbered?
  end

  # nil for a header section the usager does not see
  def index_for_section_header(header)
    visible = -> (section) { champ(section.public_id(nil)).visible? }

    header.section_number(&visible) if visible.call(header)
  end
end
