# frozen_string_literal: true

module DossierSectionsConcern
  extend ActiveSupport::Concern

  def sections_for(type_de_champ)
    @sections = Hash.new do |hash, parent|
      case parent
      when :public
        hash[parent] = revision.public_root_type_de_champs.filter(&:header_section?)
      when :private
        hash[parent] = revision.private_root_type_de_champs.filter(&:header_section?)
      else
        hash[parent] = parent.flat_children.filter(&:header_section?)
      end
    end
    @sections[type_de_champ.enclosing_repetition || (type_de_champ.public? ? :public : :private)]
  end

  def auto_numbering_section_headers_for?(type_de_champ)
    return false if type_de_champ.in_repetition?

    sections_for(type_de_champ)&.none? { _1.libelle =~ /^\d/ }
  end

  # nil for a header section the usager does not see
  def index_for_section_header(header)
    visible = -> (section) { champ(section.public_id(nil)).visible? }

    header.section_number(&visible) if visible.call(header)
  end
end
