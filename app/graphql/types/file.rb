# frozen_string_literal: true

module Types
  class File < Types::BaseObject
    description "Fichier joint ou généré."

    field :url, Types::URL, "URL de téléchargement du fichier. Elle expire au bout d’une heure.", null: false
    field :filename, String, "Nom du fichier.", null: false
    field :byte_size, Int, null: false, deprecation_reason: "Utilisez le champ `byteSizeBigInt` à la place."
    field :byte_size_big_int, GraphQL::Types::BigInt, "Taille du fichier en octets.", null: false, method: :byte_size
    field :checksum, String, "Empreinte MD5 du fichier, encodée en base64.", null: false
    field :content_type, String, "Type MIME du fichier.", null: false
    field :created_at, GraphQL::Types::ISO8601DateTime, "Date de création du fichier.", null: false
    field :virus_scan_result, String, "Résultat de l’analyse antivirus : `pending`, `safe`, `infected` ou `integrity_error`.", null: false

    def url
      if object.is_a?(Hash)
        object[:url]
      else
        object.url
      end
    end

    # Deprecated Int field: clamp files over 2^31 - 1 bytes instead of crashing
    # the whole query with an IntegerEncodingError; byteSizeBigInt has the real value.
    def byte_size
      value = object.is_a?(Hash) ? object[:byte_size] : object.byte_size
      [value.to_i, GraphQL::Types::Int::MAX].min
    end

    def virus_scan_result
      if object.is_a?(Hash)
        object[:virus_scan_result] || ActiveStorage::VirusScanner::PENDING
      else
        object.virus_scan_result || object.metadata[:virus_scan_result] || ActiveStorage::VirusScanner::PENDING
      end
    end
  end
end
