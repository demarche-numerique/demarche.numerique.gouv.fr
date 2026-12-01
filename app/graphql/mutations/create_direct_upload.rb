# frozen_string_literal: true

module Mutations
  class CreateDirectUpload < Mutations::BaseMutation
    description "Préparer le téléversement d’un fichier, à joindre ensuite par une autre mutation (justificatif, pièce jointe d’un message, annotation)."

    argument :dossier_id, ID, "Identifiant du dossier.", required: true, loads: Types::DossierType
    argument :filename, String, "Nom du fichier.", required: true
    argument :byte_size, Int, "Taille du fichier en octets.", required: true
    argument :checksum, String, "Empreinte MD5 du fichier, encodée en base64.", required: true
    argument :content_type, String, "Type MIME du fichier.", required: true

    class DirectUpload < Types::BaseObject
      description "Informations pour téléverser un fichier."

      field :url, String, "URL à laquelle envoyer le fichier (requête PUT).", null: false
      field :headers, String, "En-têtes HTTP à joindre à la requête, encodés en JSON.", null: false
      field :blob_id, ID, "Identifiant du fichier créé.", null: false
      field :signed_blob_id, ID, "Identifiant signé du fichier, à passer aux autres mutations.", null: false
    end

    field :direct_upload, DirectUpload, "Informations pour téléverser le fichier.", null: false

    # Unlike other mutations, the payload has no errors field and directUpload is
    # non-null: reporting a read-only token in the payload would violate nullability,
    # so surface it as a top-level error instead.
    def ready?(**args)
      if context.write_access?
        true
      else
        raise GraphQL::ExecutionError.new('Le jeton utilisé est configuré seulement en lecture', extensions: { code: :unauthorized })
      end
    end

    def resolve(filename:, byte_size:, checksum:, content_type:, dossier:)
      blob = ActiveStorage::Blob.create_before_direct_upload!(
        filename: filename,
        byte_size: byte_size,
        checksum: checksum,
        content_type: content_type,
        procedure_id: dossier.procedure.id
      )

      {
        direct_upload: {
          url: blob.service_url_for_direct_upload,
          # NOTE: we pass headers as JSON since they have no schema
          headers: blob.service_headers_for_direct_upload.to_json,
          blob_id: blob.id,
          signed_blob_id: blob.signed_id,
        },
      }
    end
  end
end
