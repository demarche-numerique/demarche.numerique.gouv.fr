# frozen_string_literal: true

module Types::Champs::Descriptor
  class DossierLinkChampDescriptorType < Types::BaseObject
    description "Description d’un champ « Lien vers un autre dossier ». Sa valeur se lit dans un `DossierLinkChamp`."
    implements Types::ChampDescriptorType
  end
end
