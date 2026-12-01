# frozen_string_literal: true

module Types::Champs::Descriptor
  class DossierLinkChampDescriptorType < Types::BaseObject
    description "Description d’un champ « #{Types::TypeDeChampLabel[:dossier_link]} ». Sa valeur se lit avec le fragment `DossierLinkChamp`."
    implements Types::ChampDescriptorType
  end
end
