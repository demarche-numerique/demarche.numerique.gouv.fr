# frozen_string_literal: true

module Extensions
  # graphql-ruby's connection extension, with the pagination arguments described in French.
  class Connection < GraphQL::Schema::Field::ConnectionExtension
    def apply
      field.argument :after, "String", "Retourne les éléments situés après ce curseur (voir `pageInfo.endCursor`).", required: false
      field.argument :before, "String", "Retourne les éléments situés avant ce curseur (voir `pageInfo.startCursor`).", required: false
      field.argument :first, "Int", "Retourne les _n_ premiers éléments de la liste (100 au maximum).", required: false
      field.argument :last, "Int", "Retourne les _n_ derniers éléments de la liste (100 au maximum).", required: false
    end
  end
end
