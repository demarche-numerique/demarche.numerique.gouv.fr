# frozen_string_literal: true

# Doc métier : https://entreprise.api.gouv.fr/catalogue/siaf/associations
# Journal des démarches : https://entreprise.api.gouv.fr/catalogue/siaf/associations_dossiers
# SIAF est en bêta, ses clés peuvent encore changer : mapping défensif.
class APIEntreprise::SiafAdapter < APIEntreprise::Adapter
  def initialize(siren_or_siret_or_rna, procedure_id)
    @siren_or_siret_or_rna = siren_or_siret_or_rna
    @procedure_id = procedure_id
  end

  # Deux appels : la fiche association ne porte pas la date de première
  # publication au JOAFE, elle vit dans le journal des démarches, sur la
  # démarche de type « Création ».
  def to_params
    case get_resource
    in Success(body)
      @data_source = body

      case fetch_publication_date
      in Success(publication_date)
        Success(process_params(publication_date:))
      in Failure => failure
        failure
      end
    in Failure(type: :not_found, **)
      Success({})
    in Failure => failure
      failure
    end
  end

  private

  def get_resource
    api(@procedure_id).siaf_association(@siren_or_siret_or_rna)
  end

  def fetch_publication_date
    rna = data_source.dig(:data, :identifiants, :rna)
    return Success(nil) if rna.blank?

    case api(@procedure_id).siaf_association_dossiers(rna)
    in Success(body)
      Success(
        body.dig(:data, :dossiers).to_a
          .filter { it[:type] == 'Création' }
          .filter_map { it.dig(:publication_joafe, :date) }
          .first
      )
    in Failure(type: :not_found, **)
      # L'association existe, son journal non : la date de publication reste vide.
      Success(nil)
    in Failure => failure
      failure
    end
  end

  def process_params(publication_date:)
    data = data_source[:data]
    return {} if data.nil?

    meta = data_source[:meta]

    {
      "association_rna" => data.dig(:identifiants, :rna),
      "association_titre" => data.dig(:identite, :nom),
      "association_objet" => data.dig(:activites, :objet),
      "association_date_creation" => data.dig(:identite, :date_creation),
      "association_date_declaration" => meta&.dig(:date_derniere_mise_a_jour),
      "association_date_publication" => publication_date,
      "adresse" => data.dig(:identite, :adresse_siege),
    }
  end
end
