# frozen_string_literal: true

module Types
  class Order < Types::BaseEnum
    description "Ordre de tri."

    value('ASC', 'Ordre croissant.', value: :asc)
    value('DESC', 'Ordre décroissant.', value: :desc)
  end
end
