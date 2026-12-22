# frozen_string_literal: true

RSpec.describe Mutations::DossierModifierAnnotations, type: :graphql do
  let(:admin) { administrateurs.default }
  let(:procedure) { create(:procedure, :published, :for_individual, private_type_de_champs:, administrateurs: [admin]) }
  let(:private_type_de_champs) do
    [
      {
        type: :repetition,
        children: [
          { libelle: 'Nom' },
          { type: :integer_number, libelle: 'Age' },
          { type: :decimal_number, libelle: 'Montant' },
        ],
      },
      { type: :decimal_number, libelle: 'Montant' },
      {},
      { type: :email },
      { type: :link },
    ]
  end
  let(:dossiers) { [] }
  let(:instructeur) { create(:instructeur, followed_dossiers: dossiers) }
  let(:champs_private) { dossier.private_root_champs }

  let(:query) { '' }
  let(:context) { { administrateur_id: admin.id, procedure_ids: admin.procedure_ids, write_access: true } }
  let(:variables) { {} }

  subject { API::V2::Schema.execute(query, variables: variables, context: context) }

  let(:data) { subject['data'].deep_symbolize_keys }
  let(:errors) { subject['errors'] }

  before do
    instructeur.assign_to_procedure(procedure)
  end

  describe 'dossierModifierAnnotationAjouterLigne' do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_annotations, procedure: procedure) }
    let(:dossiers) { [dossier] }

    let(:annotation) { champs_private.find(&:repetition?) }
    let(:query) { DOSSIER_MODIFIER_ANNOTATION_AJOUTER_LIGNE_MUTATION }
    let(:variables) do
      {
        input: {
          dossierId: dossier.to_typed_id,
          annotationId: annotation.to_typed_id,
          instructeurId: instructeur.to_typed_id,
        },
      }
    end

    context 'with invalid champ' do
      let(:annotation) { champs_private.last }

      it 'return error' do
        expect(data).to eq(dossierModifierAnnotationAjouterLigne: {
          annotation: nil,
          errors: [{ message: "L’annotation \"#{annotation.to_typed_id}\" n’existe pas" }],
        })
      end
    end

    context 'with an annotation id without separator' do
      let(:annotation_id) { Base64.strict_encode64('Champ') }
      let(:variables) do
        { input: { dossierId: dossier.to_typed_id, annotationId: annotation_id, instructeurId: instructeur.to_typed_id } }
      end

      it 'return error' do
        expect(data).to eq(dossierModifierAnnotationAjouterLigne: {
          annotation: nil,
          errors: [{ message: "L’annotation \"#{annotation_id}\" n’existe pas" }],
        })
      end
    end

    it 'add row' do
      expect(annotation.row_ids.size).to eq(2)
      expect(data).to eq(dossierModifierAnnotationAjouterLigne: {
        annotation: {
          id: annotation.to_typed_id,
        },
        errors: nil,
      })
      dossier.reload
      expect(annotation.row_ids.size).to eq(3)
    end
  end

  describe 'dossierModifierAnnotationText' do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_annotations, procedure: procedure) }
    let(:dossiers) { [dossier] }

    let(:annotation) { champs_private.find(&:text?) }
    let(:query) { DOSSIER_MODIFIER_ANNOTATION_TEXT_MUTATION }
    let(:variables) do
      {
        input: {
          dossierId: dossier.to_typed_id,
          annotationId: annotation.to_typed_id,
          instructeurId: instructeur.to_typed_id,
          value: 'Hello world',
        },
      }
    end

    it 'update champ' do
      expect(data).to eq(dossierModifierAnnotationText: {
        annotation: {
          id: annotation.to_typed_id,
        },
        errors: nil,
      })
      expect(annotation.reload.value).to eq('Hello world')
    end

    context 'with invalid champ' do
      let(:annotation) { champs_private.find(&:repetition?) }

      it 'return error' do
        expect(data).to eq(dossierModifierAnnotationText: {
          annotation: nil,
          errors: [{ message: "L’annotation \"#{annotation.to_typed_id}\" n’existe pas" }],
        })
      end
    end

    context 'with rows' do
      let(:annotation) { champs_private.find(&:repetition?).rows.first.flat_children.first }
      let(:other_annotation) { champs_private.find(&:repetition?).rows.second.flat_children.first }

      it 'update champ' do
        expect(data).to eq(dossierModifierAnnotationText: {
          annotation: {
            id: annotation.to_typed_id,
          },
          errors: nil,
        })
        expect(annotation.reload.value).to eq('Hello world')
        expect(other_annotation.reload.value).not_to eq('Hello world')
      end
    end
  end

  describe 'dossierModifierAnnotationDecimalNumber' do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_annotations, procedure: procedure) }
    let(:dossiers) { [dossier] }

    let(:annotation) { champs_private.find(&:decimal_number?) }
    let(:query) { DOSSIER_MODIFIER_ANNOTATION_DECIMAL_MUTATION }
    let(:variables) do
      {
        input: {
          dossierId: dossier.to_typed_id,
          annotationId: annotation.to_typed_id,
          instructeurId: instructeur.to_typed_id,
          value: 12.34,
        },
      }
    end

    it 'update champ' do
      expect(data).to eq(dossierModifierAnnotationDecimalNumber: {
        annotation: {
          id: annotation.to_typed_id,
        },
        errors: nil,
      })
      expect(annotation.reload.value).to eq('12.34')
    end

    context 'with invalid champ' do
      let(:annotation) { champs_private.first }

      it 'return error' do
        expect(data).to eq(dossierModifierAnnotationDecimalNumber: {
          annotation: nil,
          errors: [{ message: "L’annotation \"#{annotation.to_typed_id}\" n’existe pas" }],
        })
      end
    end

    context 'with rows' do
      let(:annotation) { champs_private.find(&:repetition?).rows.first.flat_children.find(&:decimal_number?) }
      let(:other_annotation) { champs_private.find(&:repetition?).rows.second.flat_children.find(&:decimal_number?) }

      it 'update champ' do
        expect(data).to eq(dossierModifierAnnotationDecimalNumber: {
          annotation: {
            id: annotation.to_typed_id,
          },
          errors: nil,
        })
        expect(annotation.reload.value).to eq('12.34')
        expect(other_annotation.reload.value).not_to eq('12.34')
      end

      context 'on a row the dossier does not have' do
        let(:annotation_id) { GraphQL::Schema::UniqueWithinType.encode('Champ', "#{annotation.stable_id}|#{ULID.generate}") }
        let(:variables) { super().deep_merge(input: { annotationId: annotation_id }) }

        it 'returns error, without writing it' do
          expect { subject }.not_to change { dossier.champ_data.count }
          expect(data).to eq(dossierModifierAnnotationDecimalNumber: {
            annotation: nil,
            errors: [{ message: "L’annotation \"#{annotation_id}\" n’existe pas" }],
          })
        end
      end
    end
  end

  describe 'dossierModifierAnnotations' do
    let(:dossier) { create(:dossier, :en_construction, :with_populated_annotations, procedure: procedure) }
    let(:dossiers) { [dossier] }

    let(:annotation) { champs_private.find(&:decimal_number?) }
    let(:query) { DOSSIER_MODIFIER_ANNOTATIONS_MUTATION }
    let(:variables) do
      {
        input: {
          dossierId: dossier.to_typed_id,
          instructeurId: instructeur.to_typed_id,
          annotations:,
        },
      }
    end
    let(:annotations) { [{ id: annotation.to_typed_id, value: }] }
    let(:value) { { decimalNumber: 12.34 } }

    it 'update annotation' do
      expect(data).to eq(dossierModifierAnnotations: {
        annotations: [{ id: annotation.to_typed_id }],
        errors: nil,
      })
      expect(annotation.reload.value).to eq('12.34')
    end

    context 'with not found annotation' do
      let(:annotation_id) { GraphQL::Schema::UniqueWithinType.encode('Champ', Float::INFINITY) }
      let(:annotations) { [{ id: annotation_id, value: { text: '' } }] }

      it 'returns error' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [],
          errors: [{ message: "L‘annotation \"#{annotation_id}\" n’existe pas" }],
        })
      end

      context 'without separator' do
        let(:annotation_id) { Base64.strict_encode64('Champ') }

        it 'returns error' do
          expect(data).to eq(dossierModifierAnnotations: {
            annotations: [],
            errors: [{ message: "L‘annotation \"#{annotation_id}\" n’existe pas" }],
          })
        end
      end
    end

    context 'with wrong type annotation' do
      let(:value) { { text: "hello" } }

      it 'returns error' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [],
          errors: [{ message: "L‘annotation \"#{annotation.to_typed_id}\" n’est pas de type attendu" }],
        })
      end
    end

    context 'with a link annotation' do
      let(:annotation) { champs_private.find(&:link?) }
      let(:value) { { link: 'https://outil-metier.gouv.fr/dossiers/42' } }

      it 'updates the url' do
        expect(data[:dossierModifierAnnotations][:errors]).to be_nil
        expect(annotation.reload.value).to eq('https://outil-metier.gouv.fr/dossiers/42')
      end

      context 'with a javascript: url' do
        let(:value) { { link: 'javascript:alert(1)' } }

        it 'rejects it' do
          expect(data[:dossierModifierAnnotations][:errors]).to eq([{ message: 'n’est pas un lien valide' }])
          expect(annotation.reload.value).not_to start_with('javascript')
        end
      end
    end

    context 'with invalid annotation' do
      let(:annotation) { champs_private.find(&:email?) }
      let(:value) { { email: "test" } }

      it 'returns error' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [],
          errors: [{ message: "est invalide. Saisissez une adresse électronique valide. Exemple : adresse@mail.com" }],
        })
      end
    end

    context 'with rows' do
      let(:annotation) { champs_private.find(&:repetition?).rows.first.flat_children.find(&:decimal_number?) }
      let(:other_annotation) { champs_private.find(&:repetition?).rows.second.flat_children.find(&:decimal_number?) }

      it 'update annotation' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [{ id: annotation.to_typed_id }],
          errors: nil,
        })
        expect(annotation.reload.value).to eq('12.34')
        expect(other_annotation.reload.value).not_to eq('12.34')
      end

      context 'on a row the dossier does not have' do
        let(:annotation_id) { GraphQL::Schema::UniqueWithinType.encode('Champ', "#{annotation.stable_id}|#{ULID.generate}") }
        let(:annotations) { [{ id: annotation_id, value: }] }

        it 'returns error, without writing it' do
          expect { subject }.not_to change { dossier.champ_data.count }
          expect(data).to eq(dossierModifierAnnotations: {
            annotations: [],
            errors: [{ message: "L‘annotation \"#{annotation_id}\" n’existe pas" }],
          })
        end
      end
    end

    context 'with repetition annotation' do
      let(:annotation) { champs_private.find(&:repetition?) }
      let(:value) { { repetition: 2 } }

      it 'add rows' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [{ id: annotation.to_typed_id }],
          errors: nil,
        })
        expect(annotation.rows.size).to eq(2)
      end
    end

    context 'with dossier_link annotation and invalid dossier id' do
      let(:private_type_de_champs) { [{ type: :dossier_link }] }
      let(:dossier_link_annotation) { champs_private.find(&:dossier_link?) }
      let(:annotations) { [{ id: dossier_link_annotation.to_typed_id, value: { dossierLink: '999999' } }] }

      it 'returns error' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [],
          errors: [{ message: "Le dossier n’existe pas" }],
        })
      end
    end

    context 'with dossier_link annotation and valid dossier id' do
      let(:private_type_de_champs) { [{ type: :dossier_link }] }
      let(:linked_dossier) { create(:dossier, :en_construction, procedure: procedure) }
      let(:dossier_link_annotation) { champs_private.find(&:dossier_link?) }
      let(:annotations) { [{ id: dossier_link_annotation.to_typed_id, value: { dossierLink: linked_dossier.id.to_s } }] }

      it 'update annotation' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [{ id: dossier_link_annotation.to_typed_id }],
          errors: nil,
        })
        expect(dossier_link_annotation.reload.value).to eq(linked_dossier.id.to_s)
      end
    end

    context 'with multiple annotations' do
      let(:private_type_de_champs) do
        [
          {},
          { type: :integer_number },
          { type: :decimal_number },
          { type: :checkbox },
          { type: :yes_no },
          { type: :date },
          { type: :datetime },
          { type: :drop_down_list, options: ['option1', 'option2', 'option3'] },
          { type: :multiple_drop_down_list, options: ['option1', 'option2', 'option3'] },
        ]
      end

      let(:text_annotation) { champs_private.find(&:text?) }
      let(:integer_number_annotation) { champs_private.find(&:integer_number?) }
      let(:decimal_number_annotation) { champs_private.find(&:decimal_number?) }
      let(:checkbox_annotation) { champs_private.find(&:checkbox?) }
      let(:yes_no_annotation) { champs_private.find(&:yes_no?) }
      let(:date_annotation) { champs_private.find(&:date?) }
      let(:datetime_annotation) { champs_private.find(&:datetime?) }
      let(:drop_down_list_annotation) { champs_private.find(&:drop_down_list?) }
      let(:multiple_drop_down_list_annotation) { champs_private.find(&:multiple_drop_down_list?) }

      let(:annotations) { [text_annotation, integer_number_annotation, decimal_number_annotation, checkbox_annotation, yes_no_annotation, date_annotation, datetime_annotation, drop_down_list_annotation, multiple_drop_down_list_annotation] }
      let(:types) { [:text, :integerNumber, :decimalNumber, :checkbox, :yesNo, :date, :datetime, :dropDownList, :multipleDropDownList] }
      let(:values) { ['hello', 42, 42.3, true, false, 1.day.from_now.to_date.iso8601, 1.day.from_now.iso8601, 'option1', ['option1', 'option2']] }

      let(:variables) do
        {
          input: {
            dossierId: dossier.to_typed_id,
            instructeurId: instructeur.to_typed_id,
            annotations: annotations.zip(types, values).map { |(annotation, type, value)| { id: annotation.to_typed_id, value: { type => value } } },
          },
        }
      end

      it 'update annotations' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: annotations.map { { id: _1.to_typed_id } },
          errors: nil,
        })
        expect(annotations.map { _1.reload.value }).to eq(values.map { _1.class == Array ? _1.to_json : _1.to_s })
      end
    end

    context 'with etat civil and localisation annotations' do
      let(:private_type_de_champs) do
        [
          { type: :phone },
          { type: :iban },
          { type: :formatted },
          { type: :civilite },
          { type: :pays },
          { type: :regions },
          { type: :departements },
        ]
      end

      let(:phone_annotation) { champs_private.find(&:phone?) }
      let(:iban_annotation) { champs_private.find(&:iban?) }
      let(:formatted_annotation) { champs_private.find(&:formatted?) }
      let(:civilite_annotation) { champs_private.find(&:civilite?) }
      let(:pays_annotation) { champs_private.find(&:pays?) }
      let(:regions_annotation) { champs_private.find(&:regions?) }
      let(:departements_annotation) { champs_private.find(&:departements?) }

      let(:annotations) do
        [
          { id: phone_annotation.to_typed_id, value: { phone: '0612345678' } },
          { id: iban_annotation.to_typed_id, value: { iban: 'FR7630006000011234567890189' } },
          { id: formatted_annotation.to_typed_id, value: { formatted: 'ABC-123' } },
          { id: civilite_annotation.to_typed_id, value: { civilite: 'M' } },
          { id: pays_annotation.to_typed_id, value: { pays: 'FR' } },
          { id: regions_annotation.to_typed_id, value: { regions: '11' } },
          { id: departements_annotation.to_typed_id, value: { departements: '75' } },
        ]
      end

      it 'update annotations' do
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: annotations.map { { id: _1[:id] } },
          errors: nil,
        })
        expect(phone_annotation.reload.value).to eq('0612345678')
        expect(iban_annotation.reload.value).to eq('FR76 3000 6000 0112 3456 7890 189')
        expect(formatted_annotation.reload.value).to eq('ABC-123')
        expect(civilite_annotation.reload.value).to eq('M.')
        expect(pays_annotation.reload.value).to eq('France')
        expect(pays_annotation.external_id).to eq('FR')
        expect(regions_annotation.reload.value).to eq('Île-de-France')
        expect(regions_annotation.external_id).to eq('11')
        expect(departements_annotation.reload.value).to eq('Paris')
        expect(departements_annotation.external_id).to eq('75')
      end

      context 'with an invalid pays code' do
        let(:annotations) { [{ id: pays_annotation.to_typed_id, value: { pays: 'ZZ' } }] }

        it 'returns error' do
          expect(data[:dossierModifierAnnotations][:annotations]).to eq([])
          expect(data[:dossierModifierAnnotations][:errors]).to be_present
        end
      end
    end

    context 'with piece justificative annotation' do
      let(:private_type_de_champs) { [{ type: :piece_justificative }] }
      let(:piece_justificative_annotation) { champs_private.find(&:piece_justificative?) }

      let(:blobs) do
        Array.new(2) do
          ActiveStorage::Blob.create_and_upload!(
            io: Rails.root.join('spec/fixtures/files/logo_test_procedure.png').open,
            filename: 'logo_test_procedure.png',
            content_type: 'image/png',
            metadata: { virus_scan_result: ActiveStorage::VirusScanner::SAFE }
          )
        end
      end
      let(:annotations) { [{ id: piece_justificative_annotation.to_typed_id, value: { pieceJustificative: blobs.map(&:signed_id) } }] }

      it 'attach files' do
        expect { subject }.to change { piece_justificative_annotation.reload.piece_justificative_file.count }.by(2)
        expect(data).to eq(dossierModifierAnnotations: {
          annotations: [{ id: piece_justificative_annotation.to_typed_id }],
          errors: nil,
        })
        expect(piece_justificative_annotation.piece_justificative_file.blobs).to include(*blobs)
      end

      context 'with invalid signed blob id' do
        let(:annotations) { [{ id: piece_justificative_annotation.to_typed_id, value: { pieceJustificative: ['fake'] } }] }

        it 'returns error' do
          expect(data).to eq(dossierModifierAnnotations: {
            annotations: nil,
            errors: [{ message: 'L’identifiant du fichier téléversé est invalide' }],
          })
        end
      end
    end
  end

  DOSSIER_MODIFIER_ANNOTATION_AJOUTER_LIGNE_MUTATION = <<-GRAPHQL
  mutation($input: DossierModifierAnnotationAjouterLigneInput!) {
    dossierModifierAnnotationAjouterLigne(input: $input) {
      annotation { id }
      errors { message }
    }
  }
  GRAPHQL

  DOSSIER_MODIFIER_ANNOTATION_TEXT_MUTATION = <<-GRAPHQL
  mutation($input: DossierModifierAnnotationTextInput!) {
    dossierModifierAnnotationText(input: $input) {
      annotation { id }
      errors { message }
    }
  }
  GRAPHQL

  DOSSIER_MODIFIER_ANNOTATION_DECIMAL_MUTATION = <<-GRAPHQL
  mutation($input: DossierModifierAnnotationDecimalNumberInput!) {
    dossierModifierAnnotationDecimalNumber(input: $input) {
      annotation { id }
      errors { message }
    }
  }
  GRAPHQL

  DOSSIER_MODIFIER_ANNOTATIONS_MUTATION = <<-GRAPHQL
  mutation($input: DossierModifierAnnotationsInput!) {
    dossierModifierAnnotations(input: $input) {
      annotations { id }
      errors { message }
    }
  }
  GRAPHQL
end
