# frozen_string_literal: true

require 'rails_helper'

describe Champs::ReferentielChamp, type: :model do
  let(:referentiel) { create(:api_referentiel, :exact_match) }
  let(:base_stable_id) { ActiveRecord::Base.connection.select_value("SELECT last_value FROM types_de_champ_id_seq").to_i }
  let(:public_type_de_champs) { [{ type: :referentiel, referentiel: }] }
  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:dossier) { create(:dossier, procedure:) }
  let(:referentiel_champ) { dossier.champs.find(&:referentiel?) }
  let(:champ) { dossier.public_root_champs.find(&:referentiel?) }

  describe '#valid?' do
    context 'when the champ is pending' do
      before { champ.update_columns(external_state: 'waiting_for_job') }

      it 'adds the correct error message' do
        champ.validate(:champ_value)
        expect(champ.errors[:external_id]).to include(I18n.t('activerecord.errors.messages.api_response_pending'))
      end
    end

    context 'when the champ is fetched' do
      before { champ.update_columns(external_state: 'fetched') }

      it 'is valid' do
        expect(champ.validate(:champ_value)).to be_truthy
      end
    end

    context 'when the champ is in error with a non-retryable error' do
      let(:external_data_exceptions) do
        ExternalDataException.new(error: 'Not retryable: 404, 400, 403, 401', code: 404)
      end

      before { champ.update_columns(external_state: 'external_error', fetch_external_data_exceptions: [external_data_exceptions]) }

      it 'adds the correct error message' do
        champ.validate(:champ_value)

        expect(champ.errors[:external_id]).to include(I18n.t('activerecord.errors.messages.code_404'))
      end
    end

    context 'when the champ is in error but fetch_external_data_exceptions is empty' do
      before { champ.update_columns(external_state: 'external_error', fetch_external_data_exceptions: []) }

      it 'adds the code_unknown error message without raising an error' do
        expect { champ.validate(:champ_value) }.not_to raise_error
        expect(champ.errors[:external_id]).to include(I18n.t('activerecord.errors.messages.code_unknown'))
      end
    end
  end

  describe '#fetch! when the API answers 200 with nothing at the result path' do
    let(:public_type_de_champs) { [{ type: :referentiel, referentiel:, referentiel_mapping: }] }
    let(:url) { ReferentielService.new(referentiel:).url("BAD_CODE") }
    let(:collection_mapping) do
      {
        "$.records[0].id" => { type: "integer_number" },
        "$.records[0].fields.Nom" => { type: "string", display_usager: "1" },
      }
    end

    before do
      stub_request(:get, url).to_return(status: 200, body: body.to_json, headers: { 'content-type' => 'application/json' })
      referentiel_champ.update!(external_id: "BAD_CODE")
      referentiel_champ.fetch_later!
      perform_enqueued_jobs
      referentiel_champ.reload
    end

    context 'when the mapping targets the first element of an empty collection' do
      let(:referentiel_mapping) { collection_mapping }
      let(:body) { { records: [] } }

      it 'treats the response as not found' do
        expect(referentiel_champ).to be_external_data_not_found
        expect(referentiel_champ.value).to be_nil
        expect(referentiel_champ.value_json).to be_nil

        referentiel_champ.valid?(:champ_value)
        expect(referentiel_champ.errors).to be_of_kind(:external_id, :code_404)
      end
    end

    context 'when the collection holds a record' do
      let(:referentiel_mapping) { collection_mapping }
      let(:body) { { records: [{ id: 1, fields: { Nom: nil } }] } }

      it 'keeps the response as fetched even when the mapped fields are empty' do
        expect(referentiel_champ).to be_fetched
        expect(referentiel_champ.value).to eq("BAD_CODE")
      end
    end

    context 'when the mapping targets the first element of an empty top-level array' do
      let(:referentiel_mapping) { { "$.[0].nom" => { type: "string", display_usager: "1" } } }
      let(:body) { [] }

      it 'treats the response as not found' do
        expect(referentiel_champ).to be_external_data_not_found
      end
    end

    context 'when the only mapped field is empty' do
      let(:referentiel_mapping) { { "$.records[0].fields.Nom" => { type: "string", display_usager: "1" } } }
      let(:body) { { records: [{ fields: { Nom: nil } }] } }

      it 'treats the response as not found' do
        expect(referentiel_champ).to be_external_data_not_found
      end
    end

    context 'when the only mapped field is false' do
      let(:referentiel_mapping) { { "$.records[0].fields.Actif" => { type: "boolean", display_usager: "1" } } }
      let(:body) { { records: [{ fields: { Actif: false } }] } }

      it 'keeps the response as fetched' do
        expect(referentiel_champ).to be_fetched
      end
    end

    context 'when the referentiel carries its own result path' do
      let(:referentiel) { create(:api_referentiel, :exact_match, result_path: "$.records") }
      let(:referentiel_mapping) { { "$.records[0].fields.Nom" => { type: "string", display_usager: "1" } } }
      let(:body) { { records: [{ fields: { Nom: nil } }] } }

      it 'checks that path rather than the one implied by the mapping' do
        expect(referentiel_champ).to be_fetched
      end
    end
  end

  describe '#may_fetch_later? when the URL uses the demandeur SIRET' do
    let(:url_tiptap) do
      {
        "type" => "doc",
        "content" => [
          {
            "type" => "paragraph",
            "content" => [
              { "type" => "text", "text" => "https://api.gouv.fr/" },
              { "type" => "mention", "attrs" => { "id" => ReferentielService::DEMANDEUR_SIRET_TAG, "label" => "SIRET" } },
            ],
          },
        ],
      }
    end
    let(:referentiel) { create(:api_referentiel, :exact_match, url_tiptap:, test_data_tiptap: { ReferentielService::DEMANDEUR_SIRET_TAG => "44011762001530" }) }
    let(:procedure) { create(:procedure, for_individual: false, public_type_de_champs:) }

    before { referentiel_champ.update!(external_id: "REF") }

    context 'before the SIRET step' do
      it { expect(referentiel_champ.may_fetch_later?).to be(false) }
    end

    context 'once the SIRET is known' do
      let(:dossier) { create(:dossier, :with_entreprise, procedure:) }

      it { expect(referentiel_champ.may_fetch_later?).to be(true) }
    end

    context 'on the procedure preview, which has no SIRET step' do
      let(:dossier) { create(:dossier, procedure:, for_procedure_preview: true) }

      it { expect(referentiel_champ.may_fetch_later?).to be(true) }
    end
  end

  describe '#fetch_external_data when the champ is inside a repetition' do
    include Dry::Monads[:result]

    let(:public_type_de_champs) do
      [{ type: :repetition, stable_id: 100, children: [{ type: :referentiel, stable_id: 101, referentiel: }] }]
    end
    let(:row_id) { dossier.repetition_add_row(dossier.type_de_champ(100), updated_by: 'test') }
    let(:champ_in_row) { dossier.champ_for_update(dossier.type_de_champ(101), row_id:, updated_by: 'test') }

    it 'passes its row_id, so the url tags resolve the champs of this row' do
      champ_in_row.update!(external_id: 'ext-1')

      expect_any_instance_of(ReferentielService).to receive(:call).with('ext-1', dossier:, row_id:).and_return(Success({}))

      champ_in_row.fetch_external_data
    end

    context 'when the champ is on a buffer stream' do
      let(:dossier) { create(:dossier, :en_construction, procedure:) }
      let(:champ_on_buffer) do
        dossier.with_update_stream(dossier.user) do
          row_id = dossier.repetition_add_row(dossier.type_de_champ(100), updated_by: 'test')
          dossier.champ_for_update(dossier.type_de_champ(101), row_id:, updated_by: 'test')
        end
      end

      it 'resolves the url tags on the stream of the champ, where the row being filled lives' do
        champ_on_buffer.update!(external_id: 'ext-1')

        expect_any_instance_of(ReferentielService).to receive(:call) do |_service, _external_id, dossier:, row_id:|
          expect(dossier.stream).to eq(champ_on_buffer.stream)
          expect(row_id).to eq(champ_on_buffer.row_id)
          Success({})
        end

        champ_on_buffer.fetch_external_data
      end
    end
  end

  describe '#update_external_data! when the referentiel champ is inside a repetition' do
    let(:mapping) { { "$.societes[0].nom" => { prefill: "1", prefill_stable_id: prefilled_stable_id } } }
    let(:own_row_id) { dossier.repetition_add_row(dossier.type_de_champ(100), updated_by: 'test') }
    let(:champ_in_row) { dossier.champ_for_update(dossier.type_de_champ(101), row_id: own_row_id, updated_by: 'test') }

    before { champ_in_row }

    subject(:prefilled) do
      champ_in_row.update_external_data!(data: { societes: [{ nom: 'ACME' }] })
      Dossier.find(dossier.id).champ_data.find { it.stable_id == prefilled_stable_id }
    end

    def row_ids_of(stable_id)
      reloaded = Dossier.find(dossier.id)
      reloaded.champ(stable_id).row_ids
    end

    context 'when the prefill targets its own repetition' do
      let(:prefilled_stable_id) { 102 }
      let(:public_type_de_champs) do
        [
          {
            type: :repetition, stable_id: 100, children: [
              { type: :referentiel, stable_id: 101, referentiel:, referentiel_mapping: mapping },
              { type: :text, stable_id: 102 },
            ],
          },
        ]
      end

      it 'keeps the data on its own row, without adding one' do
        rows_before = row_ids_of(100)

        expect(prefilled.value).to eq('ACME')
        expect(prefilled.row_id).to eq(own_row_id)
        expect(row_ids_of(100)).to eq(rows_before)
      end
    end

    # Réutiliser son propre row_id écrirait une ligne de sa répétition dans une autre :
    # aucun marqueur de ligne ne la porterait, la donnée serait persistée mais invisible.
    context 'when a public prefill targets a private repetition' do
      let(:prefilled_stable_id) { 201 }
      let(:public_type_de_champs) do
        [
          {
            type: :repetition, stable_id: 100, children: [
              { type: :referentiel, stable_id: 101, referentiel:, referentiel_mapping: mapping },
            ],
          },
        ]
      end
      let(:private_type_de_champs) do
        [{ type: :repetition, stable_id: 200, children: [{ type: :text, stable_id: 201 }] }]
      end
      let(:procedure) { create(:procedure, public_type_de_champs:, private_type_de_champs:) }

      it 'adds a row to the targeted repetition rather than reusing its own row_id' do
        rows_before = row_ids_of(200)

        expect(prefilled.value).to eq('ACME')
        expect(prefilled.row_id).not_to eq(own_row_id)
        expect(row_ids_of(200) - rows_before).to eq([prefilled.row_id])
      end
    end

    context 'when two rows of the source repetition prefill the same element' do
      let(:prefilled_stable_id) { 201 }
      let(:public_type_de_champs) do
        [
          {
            type: :repetition, stable_id: 100, children: [
              { type: :referentiel, stable_id: 101, referentiel:, referentiel_mapping: mapping },
            ],
          },
          { type: :repetition, stable_id: 200, children: [{ type: :text, stable_id: 201 }] },
        ]
      end

      def prefill_from(row_id)
        reloaded = Dossier.find(dossier.id)
        reloaded.champ_for_update(reloaded.type_de_champ(101), row_id:, updated_by: 'test')
          .update_external_data!(data: { societes: [{ nom: 'ACME' }] })
      end

      it 'keeps one row per source row, and replaying a source adds none' do
        other_row_id = dossier.repetition_add_row(dossier.type_de_champ(100), updated_by: 'test')
        rows_before = row_ids_of(200)

        prefill_from(own_row_id)
        prefill_from(other_row_id)
        expect((row_ids_of(200) - rows_before).size).to eq(2)

        expect { prefill_from(own_row_id) }.not_to change { row_ids_of(200) }
      end
    end
  end

  describe '#update_external_data! prefilling a siret already fetched' do
    let(:mapping) { { "$.siret" => { prefill: "1", prefill_stable_id: 201 } } }
    let(:public_type_de_champs) do
      [
        { type: :referentiel, stable_id: 100, referentiel:, referentiel_mapping: mapping },
        { type: :siret, stable_id: 201, mandatory: false },
      ]
    end

    def prefill(siret)
      Dossier.find(dossier.id).champs.find(&:referentiel?).update_external_data!(data: { siret: })
    end

    def siret_champ = Dossier.find(dossier.id).champs.find(&:siret?)

    it 'fetches the establishment of a new siret again' do
      prefill('41816609600069')
      siret_champ.update_columns(external_state: 'fetched')

      prefill('13002526500013')

      expect(siret_champ).to have_attributes(external_id: '13002526500013', external_state: 'waiting_for_job', prefilled: true)
    end

    it 'keeps the establishment when the api sends the same siret with spaces' do
      prefill('41816609600069')
      siret_champ.update_columns(external_state: 'fetched')

      prefill('418 166 096 00069')

      expect(siret_champ).to have_attributes(external_id: '41816609600069', external_state: 'fetched')
    end

    it 'fetches again a siret stored with spaces that the api had refused' do
      prefill('41816609600069')
      ChampData.where(id: siret_champ.id).update_all(["external_id = ?, external_state = 'external_error'", '418 166 096 00069'])
      expect(ChampData.where(id: siret_champ.id).pick(:external_id)).to eq('418 166 096 00069')

      prefill('418 166 096 00069')

      expect(siret_champ).to have_attributes(external_id: '41816609600069', external_state: 'waiting_for_job')
    end
  end

  describe '#update_external_data! prefilling a repetition from a root referentiel champ' do
    let(:mapping) do
      {
        "$.societes[0].nom" => { prefill: "1", prefill_stable_id: 201 },
        "$.societes[0].siren" => { prefill: "1", prefill_stable_id: 202 },
      }
    end
    let(:public_type_de_champs) do
      [
        { type: :referentiel, stable_id: 100, referentiel:, referentiel_mapping: mapping },
        {
          type: :repetition, stable_id: 200, mandatory: false, children: [
            { type: :text, stable_id: 201 },
            { type: :text, stable_id: 202 },
          ],
        },
      ]
    end

    # Chaque appel repart d'un dossier rechargé, comme une seconde requête : la comparaison
    # lit alors `prefilled_original_value` depuis la colonne jsonb.
    def prefill(data)
      Dossier.find(dossier.id).champs.find(&:referentiel?).update_external_data!(data:)
    end

    def repetition = Dossier.find(dossier.id).public_champs.find(&:repetition?)

    def rows = repetition.rows.map { it.children.map(&:value) }

    it 'adds exactly one row for a new element of the array' do
      prefill(societes: [{ nom: 'ACME', siren: '111' }])

      prefill(societes: [{ nom: 'ACME', siren: '111' }, { nom: 'BETA', siren: '222' }])

      expect(rows).to eq([['ACME', '111'], ['BETA', '222']])
    end

    it 'adds no row when an element with a nil field is replayed' do
      2.times { prefill(societes: [{ nom: 'ACME', siren: nil }]) }

      expect(rows).to eq([['ACME', nil]])
    end

    # Décision produit : pas de rapprochement par clé, la ligne obsolète reste à retirer.
    it 'adds a row when an element changed, leaving the outdated one in place' do
      prefill(societes: [{ nom: 'ACME', siren: '111' }])

      prefill(societes: [{ nom: 'ACME', siren: '222' }])

      expect(rows).to eq([['ACME', '111'], ['ACME', '222']])
    end

    it 're-injects an element whose row the usager removed' do
      prefill(societes: [{ nom: 'ACME', siren: '111' }])
      repetition.then { it.remove_row(it.row_ids.first, updated_by: 'test') }

      prefill(societes: [{ nom: 'ACME', siren: '111' }])

      expect(rows).to eq([['ACME', '111']])
    end

    it 'takes a single object for a one-element array' do
      prefill(societes: { nom: 'ACME', siren: '111' })

      expect(rows).to eq([['ACME', '111']])
    end

    it 'adds no row when the response carries no data' do
      expect { prefill(nil) }.not_to change { rows }
    end

    context 'when the API answers a top-level array' do
      let(:mapping) { { "$.[0].nom" => { prefill: "1", prefill_stable_id: 201 } } }

      it 'adds a row per element' do
        prefill([{ nom: 'ACME' }, { nom: 'BETA' }])

        expect(rows).to contain_exactly(['ACME', nil], ['BETA', nil])
      end
    end
  end

  describe '#fetch_external_data' do
    subject { referentiel_champ.update_external_data!(data:) }

    context 'when referentiel had not prefill' do
      let(:data) { {} }
      let(:public_type_de_champs) { [type: :referentiel, referentiel: referentiel, referentiel_mapping: nil] }
      it 'does not raise error' do
        expect { subject }.not_to raise_error
      end
    end

    context 'when prefill/mapping is configured' do
      let(:prefillable_stable_id) { base_stable_id + 102 }
      let(:prefilled_type_de_champ_options) { {} }
      let(:public_type_de_champs) do
        [
          {
            type: :referentiel,
            referentiel: referentiel,
            referentiel_mapping: {
              "$.ok" => { prefill: "1", prefill_stable_id: prefillable_stable_id },
            },
          },
          { type: prefilled_type_de_champ_type, stable_id: prefillable_stable_id }.merge(prefilled_type_de_champ_options),
        ]
      end

      describe 'when prefillable_stable_id has been destroyed' do
        let(:prefillable_stable_id) { 9999 }
        let(:prefilled_type_de_champ_type) { :text }

        it 'does not raise an error' do
          expect { subject }.to raise_error(StandardError)
        end
      end

      describe 'prefilled_original_value tracking' do
        let(:data) { { "ok" => "hello" } }
        let(:prefilled_type_de_champ_type) { :text }

        it 'writes prefilled_original_value on the prefilled champ' do
          subject
          prefilled_champ = dossier.champ_data.find { it.stable_id == prefillable_stable_id }
          expect(prefilled_champ.prefilled_original_value).to eq({ "value" => "hello" })
          expect(prefilled_champ.value).to eq("hello")
          expect(prefilled_champ.prefilled?).to be true
        end

        context 'when re-prefilling overwrites the original value' do
          it 'updates prefilled_original_value with new value' do
            subject
            referentiel_champ.reload
            referentiel_champ.update_external_data!(data: { "ok" => "world" })
            prefilled_champ = dossier.reload.champ_data.find { it.stable_id == prefillable_stable_id }
            expect(prefilled_champ.prefilled_original_value).to eq({ "value" => "world" })
          end
        end
      end
    end
  end

  describe 'copy on the user buffer' do
    let(:dossier) { create(:dossier, :en_construction, procedure:) }

    it 'keeps the fetched data of the main stream' do
      referentiel_champ.update_columns(external_id: 'ABC', value: 'ACME', data: { 'nom' => 'ACME' }, external_state: 'fetched')

      reloaded = Dossier.find(dossier.id)
      copy = reloaded.with_update_stream(reloaded.user) do
        reloaded.champ_for_update(reloaded.type_de_champ(referentiel_champ.stable_id), updated_by: 'test')
      end

      expect(copy.reload).to have_attributes(external_id: 'ABC', value: 'ACME', data: { 'nom' => 'ACME' })
    end
  end

  describe 'data=' do
    subject { referentiel_champ.update(data:) }

    context 'when exact_match' do
      let(:referentiel) { create(:api_referentiel, :exact_match) }
      let(:data) { { "ok" => "ko" } }
      it 'supers' do
        expect { subject }.to change { referentiel_champ.reload.data }.to(eq(data))
      end
    end

    context 'when autocomplete' do
      let(:types) { Referentiels::MappingFormComponent::TYPES }
      let(:referentiel) { create(:api_referentiel, :autocomplete, datasource: datasource) }
      let(:public_type_de_champs) do
        [
          {
            type: :referentiel,
            referentiel:,
            referentiel_mapping:,
          },
        ]
      end

      let(:message_encryptor_service) { MessageEncryptorService.new }
      let(:data) { message_encryptor_service.encrypt_and_sign(raw_data, purpose: :storage, expires_in: 1.hour) }

      context 'when data is Hash' do
        let(:datasource) { '$.deep.nested' }
        let(:referentiel_mapping) do
          {
            "$.deep.nested[0].string" => { type: types[:string], display_usager: "1" },
          }
        end
        let(:raw_data) { { "ok" => "ko", 'string' => 'value' } }
        it 'decrypts data and rewrap object in <datasource> as payload' do
          expect { subject }
            .to change { referentiel_champ.reload.data }
            .from(nil)
            .to({ "deep" => { "nested" => [{ "ok" => "ko", 'string' => 'value' }] } })
        end
        it 'saves value json with expected mapping' do
          expect { subject }
            .to change { referentiel_champ.reload.value_json }
            .from(nil)
            .to({ '$.deep.nested[0].string' => 'value' })
        end
      end

      context 'when data is Array' do
        let(:datasource) { '$.' }
        let(:raw_data) { [{ "ok" => "ko", 'string' => 'value' }] }
        let(:referentiel_mapping) do
          {
            "$.[0].string" => { type: types[:string], display_usager: "1" },
          }
        end
        it 'decrypts data and rewrap object in <datasource> as payload' do
          expect { subject }
            .to change { referentiel_champ.reload.data }
            .from(nil)
            .to([[{ "ok" => "ko", 'string' => 'value' }]])
        end
        it 'saves value json with expected mapping' do
          expect { subject }
            .to change { referentiel_champ.reload.value_json }
            .from(nil)
            .to({ "$.[0].string" => 'value' })
        end
      end

      context 'when data is not present' do
        let(:data) { nil }
        let(:datasource) { '$.deep.nested' }
        let(:referentiel_mapping) { {} }
        it 'void data' do
          expect { subject }.not_to change { referentiel_champ.reload.data }
        end
      end

      context 'when the champ is already filled' do
        subject { referentiel_champ.update(value: 'other', data:) }

        let(:datasource) { '$.deep.nested' }
        let(:referentiel_mapping) do
          {
            "$.deep.nested[0].string" => { type: types[:string], display_usager: "1" },
          }
        end
        let(:saved_data) { { "deep" => { "nested" => [{ 'string' => 'value' }] } } }
        let(:value_json) { { '$.deep.nested[0].string' => 'value' } }

        before do
          referentiel_champ.update_columns(value: 'value', data: saved_data, value_json:)
        end

        shared_examples 'a rejected selection' do
          it 'keeps the saved selection and tells the usager' do
            expect(subject).to be(false)
            expect(referentiel_champ.errors).to be_of_kind(:value, :unreadable_selection)
            expect(referentiel_champ.value).to eq('value')

            referentiel_champ.reload
            expect(referentiel_champ.value).to eq('value')
            expect(referentiel_champ.data).to eq(saved_data)
            expect(referentiel_champ.value_json).to eq(value_json)
          end
        end

        context 'when data is not a token (the displayed values re-submitted as JSON)' do
          let(:data) { value_json.to_json }

          it_behaves_like 'a rejected selection'
        end

        context 'when the token has expired' do
          let(:raw_data) { { 'string' => 'other' } }
          let(:data) { travel_to(2.hours.ago) { super() } }

          it_behaves_like 'a rejected selection'
        end

        context 'when a new value comes without a token' do
          let(:data) { '' }

          it_behaves_like 'a rejected selection'
        end

        context 'when the current value is re-submitted without a token' do
          subject { referentiel_champ.update(value: 'value', data: '') }

          it 'keeps the saved data' do
            expect(subject).to be(true)
            expect(referentiel_champ.reload.data).to eq(saved_data)
          end
        end

        context 'when the current selection is re-submitted with a fresh token' do
          subject { referentiel_champ.update(value: 'value', data:) }

          let(:raw_data) { { 'string' => 'value' } }

          it 'rewrites nothing and does not prefill again' do
            expect(dossier).not_to receive(:prefill_and_enqueue_fetch_external_data_jobs)

            expect(subject).to be(true)
            expect(referentiel_champ.saved_changes).to be_empty
          end
        end

        context 'when the selection is cleared' do
          subject { referentiel_champ.update(value: '', data: '') }

          it 'voids the data' do
            expect { subject }.to change { referentiel_champ.reload.data }.from(saved_data).to(nil)
          end
        end
      end
    end
  end

  describe 'external_id=' do
    it 'removes the spaces of a number, so the API finds it' do
      champ.external_id = '10 003 394 896'
      expect(champ.external_id).to eq('10003394896')
    end
  end

  describe '#selected_items' do
    let(:referentiel) { create(:api_referentiel, :autocomplete) }

    before { referentiel_champ.update_columns(value: 'label', value_json: { '$.string' => 'value' }) }

    it 'seeds the combobox with the label only: the server can only read the encrypted token of a suggestion' do
      expect(referentiel_champ.selected_items).to eq([{ label: 'label', value: 'label' }])
    end
  end

  describe 'prefilling public champs while the dossier is en construction' do
    let(:procedure) do
      create(:procedure,
             public_type_de_champs: [{ type: :text, libelle: 'Nom', stable_id: 99 }],
             private_type_de_champs: [
               {
                 type: :referentiel,
                 stable_id: 88,
                 referentiel:,
                 referentiel_mapping: {
                   public_mapping_path => { prefill: "1", prefill_stable_id: 99, type: "string" },
                   private_mapping_path => { prefill: "1", prefill_stable_id: 77, type: "string" },
                 },
               },
               { type: :text, libelle: 'Avis', stable_id: 77 },
             ])
    end
    let(:dossier) { create(:dossier, :en_construction, procedure:) }
    let(:champ) { dossier.champ_data.find { it.stable_id == 88 } }

    def public_target
      dossier.reload.public_flat_champs.find { it.stable_id == 99 }
    end

    def private_target
      dossier.reload.private_flat_champs.find { it.stable_id == 77 }
    end

    def proposed_public_target
      dossier.reload.with_instructeur_buffer_stream do
        dossier.public_flat_champs.find { it.stable_id == 99 }
      end
    end

    context 'in exact match mode' do
      let(:referentiel) { create(:api_referentiel, :exact_match) }
      let(:public_mapping_path) { "$.nom" }
      let(:private_mapping_path) { "$.avis" }

      # Sur un dossier en construction, où une écriture publique directe lèverait.
      it 'proposes the public target on the instructeur buffer and writes the private ones' do
        expect { champ.update_external_data!(data: { 'nom' => 'Dupont', 'avis' => 'Favorable' }, value: 'JE-VALIDE', value_json: {}) }
          .not_to raise_error

        expect(private_target.value).to eq('Favorable')
        expect(proposed_public_target.value).to eq('Dupont')
        expect(public_target.value).to be_nil
      end

      # Sur une répétition seulement : une cible racine serait de toute façon réécrite,
      # donc un test sur un champ simple ne prouverait rien.
      context 'when the target is a repetition child' do
        let(:procedure) do
          create(:procedure,
                 public_type_de_champs: [
                   {
                     type: :repetition, libelle: 'Dirigeants', stable_id: 310, mandatory: false,
                     children: [{ type: :text, libelle: 'Nom du dirigeant', stable_id: 311 }],
                   },
                 ],
                 private_type_de_champs: [
                   {
                     type: :referentiel,
                     stable_id: 88,
                     referentiel:,
                     referentiel_mapping: { "$.dirigeant[0].nom" => { prefill: "1", prefill_stable_id: 311, type: "string" } },
                   },
                 ])
        end

        def proposed_dirigeants
          dossier.reload.with_instructeur_buffer_stream do
            dossier.public_flat_champs.filter { it.stable_id == 311 }.map(&:value)
          end
        end

        it 'replaces a previous proposal rather than stacking on it' do
          champ.update_external_data!(data: { 'dirigeant' => [{ 'nom' => 'Dupont' }, { 'nom' => 'Martin' }] }, value: 'JE-VALIDE', value_json: {})
          expect(proposed_dirigeants).to match_array(['Dupont', 'Martin'])

          champ.update_external_data!(data: { 'dirigeant' => [{ 'nom' => 'Durand' }] }, value: 'AUTRE-REF', value_json: {})

          expect(proposed_dirigeants).to eq(['Durand'])
        end

        it 'leaves no empty row behind from one call to the next' do
          2.times { champ.update_external_data!(data: { 'dirigeant' => [{ 'autre' => 'x' }] }, value: 'JE-VALIDE', value_json: {}) }

          buffer_rows = dossier.reload.champ_data.count { it.instructeur_buffer_stream? && it.row? }
          expect(buffer_rows).to eq(1)
        end
      end

      context 'when the reference is abandoned' do
        before do
          champ.update!(external_id: 'JE-VALIDE')
          champ.update_external_data!(data: { 'nom' => 'Dupont' }, value: 'JE-VALIDE', value_json: {})
          expect(proposed_public_target.value).to eq('Dupont')
        end

        # Comme le contrôleur (DossierEditConcern#refresh_external_data) : la valeur, puis la remise à zéro.
        it 'drops the proposal when the reference changes, before the new call answers' do
          champ.reload.update!(external_id: 'AUTRE-REF')
          champ.reset_external_data!

          expect(proposed_public_target.value).to be_nil
        end

        it 'drops the proposal when the reference is emptied' do
          champ.reload.update!(external_id: nil)
          champ.reset_external_data!

          expect(proposed_public_target.value).to be_nil
        end
      end

      context 'when another referentiel proposes other champs' do
        let(:procedure) do
          create(:procedure,
                 public_type_de_champs: [{ type: :text, libelle: 'Nom', stable_id: 99 }, { type: :text, libelle: 'Ville', stable_id: 98 }],
                 private_type_de_champs: [
                   { type: :referentiel, stable_id: 88, referentiel:, referentiel_mapping: { "$.nom" => { prefill: "1", prefill_stable_id: 99, type: "string" } } },
                   { type: :referentiel, stable_id: 89, referentiel:, referentiel_mapping: { "$.ville" => { prefill: "1", prefill_stable_id: 98, type: "string" } } },
                 ])
        end
        let(:other_champ) { dossier.champ_data.find { it.stable_id == 89 } }

        def proposed_values(stable_id)
          dossier.reload.champ_data.find { it.stable_id == stable_id }.proposed_columns.map(&:value)
        end

        it 'keeps its proposal when this one is fetched again, and each lists its own' do
          other_champ.update_external_data!(data: { 'ville' => 'Lyon' }, value: 'VILLE', value_json: {})
          champ.update_external_data!(data: { 'nom' => 'Dupont' }, value: 'JE-VALIDE', value_json: {})
          champ.reload.update_external_data!(data: { 'nom' => 'Durand' }, value: 'AUTRE-REF', value_json: {})

          expect(proposed_values(88)).to eq(['Durand'])
          expect(proposed_values(89)).to eq(['Lyon'])
        end
      end
    end

    context 'in autocomplete mode' do
      let(:referentiel) { create(:api_referentiel, :autocomplete, datasource: '$.items') }
      let(:public_mapping_path) { "$.items[0].nom" }
      let(:private_mapping_path) { "$.items[0].avis" }
      let(:token) { MessageEncryptorService.new.encrypt_and_sign({ 'nom' => 'Dupont', 'avis' => 'Favorable' }, purpose: :storage, expires_in: 1.hour) }

      it 'proposes the public target on the instructeur buffer and writes the private ones' do
        expect { champ.data = token }.not_to raise_error

        expect(private_target.value).to eq('Favorable')
        expect(proposed_public_target.value).to eq('Dupont')
        expect(public_target.value).to be_nil
      end

      it 'drops the proposal when the combobox is emptied' do
        champ.update!(value: 'Dupont', data: token)
        expect(proposed_public_target.value).to eq('Dupont')

        champ.reload.update!(value: '', data: '')

        expect(proposed_public_target.value).to be_nil
      end
    end
  end

  describe '#locked_prefill?' do
    let(:referentiel) { create(:api_referentiel, :exact_match) }
    let(:procedure) do
      create(:procedure,
             public_type_de_champs: [{ type: :text, libelle: 'Nom', stable_id: 99 }],
             private_type_de_champs: [
               { type: :referentiel, stable_id: 88, referentiel:, referentiel_mapping: { "$.nom" => { prefill: "1", prefill_stable_id: 99, type: "string" } } },
               { type: :referentiel, stable_id: 87, referentiel:, referentiel_mapping: { "$.avis" => { prefill: "1", prefill_stable_id: 77, type: "string" } } },
               { type: :text, libelle: 'Avis', stable_id: 77 },
             ])
    end

    def champ(stable_id) = dossier.champ_data.find { it.stable_id == stable_id }

    context 'when the dossier is accepte' do
      let(:dossier) { create(:dossier, :accepte, procedure:) }

      it 'locks an annotation that prefills the form, not one that prefills annotations' do
        expect(champ(88)).to be_locked_prefill
        expect(champ(87)).not_to be_locked_prefill
      end
    end

    context 'when the dossier is en instruction' do
      let(:dossier) { create(:dossier, :en_instruction, procedure:) }

      it { expect(champ(88)).not_to be_locked_prefill }
    end
  end
end
