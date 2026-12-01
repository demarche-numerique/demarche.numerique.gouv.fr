# frozen_string_literal: true

class Types::LabelType < Types::BaseObject
  description "Label qu’un instructeur peut associer aux dossiers d’une démarche."

  global_id_field :id, description: "Identifiant du label."

  class Types::LabelColorEnum < Types::BaseEnum
    Label.colors.each_key do |color|
      value color, I18n.t!(color, scope: [:activerecord, :attributes, :'label/color'], locale: :fr).upcase_first, value: color
    end

    description "Couleurs disponibles pour les labels."
  end

  field :name, String, "Nom du label.", null: false
  field :color, Types::LabelColorEnum, null: false, description: "Couleur du label."

  def self.authorized?(object, context)
    context.authorized_demarche?(context.dataloader.with(Sources::Association, :procedure).load(object))
  end
end
