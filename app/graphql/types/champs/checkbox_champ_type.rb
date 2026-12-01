# frozen_string_literal: true

module Types::Champs
  class CheckboxChampType < Types::BaseObject
    description "Champ « #{Types::TypeDeChampLabel[:checkbox]} »."
    implements Types::ChampType

    field :value, Boolean, "La case est-elle cochée ? Vaut `false` si le champ n’est pas renseigné.", null: false

    def value
      case object.value
      when 'true', 'on', '1'
        true
      else
        false
      end
    end
  end
end
