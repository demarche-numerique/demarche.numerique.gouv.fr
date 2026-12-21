# frozen_string_literal: true

describe Columns::JSONPathColumn do
  let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :address }]) }
  let(:dossier) { create(:dossier, procedure:) }
  let(:champ) { dossier.champ_data.first }
  let(:stable_id) { champ.stable_id }
  let(:tdc_type) { champ.type_champ }
  let(:column) { described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, displayable: true, mandatory: true) }

  describe '#value' do
    let(:jsonpath) { '$.city_name' }

    subject { column.value(champ) }

    context 'when champ has value_json' do
      before { champ.update(value_json: { city_name: 'Grenoble' }) }

      it { is_expected.to eq('Grenoble') }
    end

    context 'when champ has no value_json' do
      it { is_expected.to be_nil }
    end

    context 'with a date column' do
      let(:jsonpath) { '$.since' }
      let(:column) { described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, type: :date, displayable: true, mandatory: true) }

      it 'reads the ISO string as a date, for the exports' do
        champ.update(value_json: { since: '2026-03-04' })
        expect(column.value(champ)).to eq(Date.new(2026, 3, 4))

        champ.update(value_json: { since: 'not a date' })
        expect(column.value(champ)).to be_nil
      end
    end
  end

  describe '#filtered_ids' do
    context 'with regular search' do
      let(:jsonpath) { '$.city_name' }

      subject { column.filtered_ids(Dossier.all, { operator: 'match', value: ['reno', 'Lyon'] }) }

      context 'when champ has value_json' do
        before { champ.update(value_json: { city_name: 'Grenoble' }) }

        it { is_expected.to eq([dossier.id]) }
      end

      context 'when champ has no value_json' do
        it { is_expected.to eq([]) }
      end
    end

    context 'with a numeric jsonpath key (e.g. a referentiel column whose header is a number)' do
      let(:jsonpath) { '$.referentiel.data.row.4' }

      subject { column.filtered_ids(Dossier.all, { operator: 'match', value: ['Lyon'] }) }

      context 'when champ has value_json matching' do
        before { champ.update(value_json: { referentiel: { data: { row: { '4' => 'Lyon' } } } }) }

        it { is_expected.to eq([dossier.id]) }
      end

      context 'when champ has value_json not matching' do
        before { champ.update(value_json: { referentiel: { data: { row: { '4' => 'Paris' } } } }) }

        it { is_expected.to eq([]) }
      end
    end

    context 'with search terms containing regex metacharacters' do
      let(:jsonpath) { '$.city_name' }
      let(:dossiers) { Dossier.where(id: dossier.id) }

      before { champ.update(value_json: { city_name: 'SARL (LES TROIS CHENES)' }) }

      it 'matches the metacharacters literally' do
        expect(column.filtered_ids(dossiers, { operator: 'match', value: ['SARL (LES TROIS CHENES)'] })).to eq([dossier.id])
      end

      it 'does not let a metacharacter stand for another character' do
        expect(column.filtered_ids(dossiers, { operator: 'match', value: ['SARL .LES.'] })).to eq([])
      end

      it 'keeps the other terms when one of them would be a malformed regex' do
        expect(column.filtered_ids(dossiers, { operator: 'match', value: ['*reno*', 'CHENES'] })).to eq([dossier.id])
      end
    end

    context 'with date range' do
      let(:jsonpath) { '$.issue_date' }
      let(:column) { described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, type: :date, displayable: true, mandatory: true) }
      let(:dossier_in_range)  { create(:dossier, procedure:) }
      let(:dossier_out_range) { create(:dossier, procedure:) }

      context 'bounded on both sides (this_year)' do
        before do
          dossier_in_range.champ_data.first.update(value_json: { issue_date: Date.current.iso8601 })
          dossier_out_range.champ_data.first.update(value_json: { issue_date: 5.years.ago.to_date.iso8601 })
        end

        subject { column.filtered_ids(Dossier.all, { operator: 'this_year' }) }

        it do
          is_expected.to include(dossier_in_range.id)
          is_expected.not_to include(dossier_out_range.id)
        end
      end

      context 'bounded only on the right (before operator)' do
        before do
          dossier_in_range.champ_data.first.update(value_json: { issue_date: '2020-06-15' })
          dossier_out_range.champ_data.first.update(value_json: { issue_date: '2022-06-15' })
        end

        subject { column.filtered_ids(Dossier.all, { operator: 'before', value: ['2021-01-01'] }) }

        it do
          is_expected.to include(dossier_in_range.id)
          is_expected.not_to include(dossier_out_range.id)
        end
      end

      context 'bounded only on the left (after operator)' do
        before do
          dossier_in_range.champ_data.first.update(value_json: { issue_date: '2022-06-15' })
          dossier_out_range.champ_data.first.update(value_json: { issue_date: '2020-06-15' })
        end

        subject { column.filtered_ids(Dossier.all, { operator: 'after', value: ['2021-01-01'] }) }

        it do
          is_expected.to include(dossier_in_range.id)
          is_expected.not_to include(dossier_out_range.id)
        end
      end

      context 'bounded on both sides, bounds included (between operator)' do
        before do
          dossier_in_range.champ_data.first.update(value_json: { issue_date: '2021-06-30' })
          dossier_out_range.champ_data.first.update(value_json: { issue_date: '2021-07-01' })
        end

        subject { column.filtered_ids(Dossier.all, { operator: 'between', value: ['2021-01-01', '2021-06-30'] }) }

        it do
          is_expected.to include(dossier_in_range.id)
          is_expected.not_to include(dossier_out_range.id)
        end
      end

      context 'nil..nil range' do
        before do
          dossier_in_range.champ_data.first.update(value_json: { issue_date: '2022-06-15' })
          dossier_out_range.champ_data.first.update(value_json: { issue_date: '2020-06-15' })
        end

        subject { column.filtered_ids(Dossier.all, { operator: 'after', value: [nil] }) }

        it { is_expected.to include(dossier_in_range.id, dossier_out_range.id) }
      end

      # update_filter does not validate the date, so this one reaches the column.
      context 'with a date out of range' do
        before do
          dossier_in_range.champ_data.first.update(value_json: { issue_date: '2022-06-15' })
          dossier_out_range.champ_data.first.update(value_json: { issue_date: '2020-06-15' })
        end

        subject { column.filtered_ids(Dossier.all, { operator: 'before', value: ['2024-13-45'] }) }

        it { is_expected.to include(dossier_in_range.id, dossier_out_range.id) }
      end
    end

    context 'with integer' do
      let(:jsonpath) { '$.issue_integer' }
      let(:column) { described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, type: :integer, displayable: true, mandatory: true) }
      let(:dossier_match) { create(:dossier, procedure:) }
      let(:dossier_no_match) { create(:dossier, procedure:) }

      before do
        dossier_match.champ_data.first.update(value_json: { issue_integer: 2000 })
        dossier_no_match.champ_data.first.update(value_json: { issue_integer: 2012 })
      end

      subject { column.filtered_ids(Dossier.all, { operator: 'match', value: }) }

      context 'with exact integer match' do
        let(:value) { ['2000'] }

        it do
          is_expected.to include(dossier_match.id)
          is_expected.not_to include(dossier_no_match.id)
        end
      end

      context 'with multiple integer values' do
        let(:value) { ['2000', '1234'] }

        it do
          is_expected.to include(dossier_match.id)
          is_expected.not_to include(dossier_no_match.id)
        end
      end

      context 'with non integer search term' do
        let(:value) { ['abc'] }

        it 'returns all dossiers (nothing filterable)' do
          is_expected.to include(dossier_match.id, dossier_no_match.id)
        end
      end

      context 'with mixed valid and invalid terms' do
        let(:value) { ['abc', '2000'] }

        it do
          is_expected.to include(dossier_match.id)
          is_expected.not_to include(dossier_no_match.id)
        end
      end
    end

    context 'with search terms containing jsonpath string delimiters' do
      let(:jsonpath) { '$.city_name' }
      let(:dossiers) { Dossier.where(id: dossier.id) }

      before { champ.update(value_json: { city_name: 'Aix "la" Belle' }) }

      it 'matches a term containing a double quote' do
        expect(column.filtered_ids(dossiers, { operator: 'match', value: ['"la"'] })).to eq([dossier.id])
      end

      it 'does not blow up on a term ending with a backslash' do
        expect(column.filtered_ids(dossiers, { operator: 'match', value: ['Aix\\'] })).to eq([])
      end
    end

    context 'with blank filter values' do
      let(:jsonpath) { '$.postal_code' }
      let(:dossier1) { create(:dossier, procedure:) }
      let(:dossier2) { create(:dossier, procedure:) }
      let(:dossier3) { create(:dossier, procedure:) }
      let(:dossiers) { Dossier.where(id: [dossier1.id, dossier2.id, dossier3.id]) }

      before do
        dossier1.champ_data.first.update(value_json: { postal_code: '60580' })
        dossier2.champ_data.first.update(value_json: { postal_code: '75001' })
      end

      context 'when filter value contains only blank strings' do
        subject { column.filtered_ids(dossiers, { operator: 'match', value: ['', '  ', nil] }) }

        it 'returns all dossiers without filtering' do
          is_expected.to contain_exactly(dossier1.id, dossier2.id, dossier3.id)
        end
      end
    end

    context "on a champ which requires the user to confirm the accuracy of the data (champs FC)" do
      let(:jsonpath) { '$.fc_data' }
      let(:column) { Columns::FranceConnectChampColumn.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, type: :integer, displayable: true, mandatory: true) }
      let(:dossier_with_correct_data) { create(:dossier, procedure:) }
      let(:dossier_with_incorrect_data) { create(:dossier, procedure:) }

      before do
        dossier_with_correct_data.champ_data.first.update(value_json: { fc_data: 123 }, value: 'true')
        dossier_with_incorrect_data.champ_data.first.update(value_json: { fc_data: 123 }, value: 'false')
      end

      subject { column.filtered_ids(Dossier.all, { operator: 'match', value: ['123'] }) }

      it do
        is_expected.to include(dossier_with_correct_data.id)
        is_expected.not_to include(dossier_with_incorrect_data.id)
      end

      context do
        let(:column) { described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, type: :integer, displayable: true, mandatory: true) }

        it 'has no effect on standard json path columns (to be sure)' do
          is_expected.to include(dossier_with_correct_data.id)
          is_expected.to include(dossier_with_incorrect_data.id)
        end
      end
    end
  end

  describe '#sorted_ids' do
    let(:jsonpath) { '$.city_name' }

    def dossier_with(value_json)
      create(:dossier, procedure:).tap { it.champ_data.first.update_columns(value: value_json[:city_name].to_s.reverse, value_json:) }
    end

    def dossier_in(city) = dossier_with({ city_name: city }.compact)

    it 'sorts on the JSON attribute, the dossiers without it or with a JSON null last ascending' do
      zurich, annecy, lyon, none, null = [dossier_in('Zurich'), dossier_in('Annecy'), dossier_in('Lyon'), dossier_in(nil), dossier_with({ city_name: nil })]
      dossiers = Dossier.where(id: [zurich, annecy, lyon, none, null])

      expect(column.sorted_ids(dossiers, 'asc', count: 5)).to eq([annecy, lyon, zurich, none, null].map(&:id))
      expect(column.sorted_ids(dossiers, 'desc', count: 5)).to eq([null, none, zurich, lyon, annecy].map(&:id))
    end
  end

  describe '#filter_options' do
    let(:jsonpath) { '$.city_name' }
    let(:column) { described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, displayable: true, mandatory: true, suggestions: true) }
    let(:groupe) { procedure.defaut_groupe_instructeur }
    let(:other_groupe) { create(:groupe_instructeur, procedure:) }

    def dossier_in(city, state: :en_construction, groupe_instructeur: groupe)
      @submitted_at = (@submitted_at || 1.month.ago) + 1.day
      create(:dossier, state, procedure:, groupe_instructeur:).tap do
        it.update_columns(depose_at: (@submitted_at unless state == :brouillon))
        it.champ_data.first.update_columns(value_json: { city_name: city }.compact)
      end
    end

    before do
      dossier_in('Annecy')
      2.times { dossier_in('Lyon') }
      dossier_in(nil)
      dossier_in('')
      dossier_in('Paris', state: :brouillon)
      dossier_in('Marseille', groupe_instructeur: other_groupe)
    end

    it 'suggests the filled values of the groups dossiers, the most frequent first' do
      expect(column.filter_options([groupe.id])).to eq(['Lyon', 'Annecy'])
      expect(column.filter_options([groupe.id, other_groupe.id])).to eq(['Lyon', 'Annecy', 'Marseille'])
      expect(column.filter_options([])).to eq([])
    end

    it 'skips the dossiers the administration no longer sees' do
      dossier_in('Lille').update_columns(hidden_by_user_at: Time.current)
      dossier_in('Nice', state: :accepte).update_columns(hidden_by_user_at: Time.current)

      expect(column.filter_options([groupe.id])).to eq(['Lyon', 'Annecy', 'Nice'])
    end

    it 'only reads the latest submitted dossiers' do
      stub_const('Columns::JSONPathColumn::SUGGESTIONS_SAMPLE_SIZE', 3)
      stub_const('Columns::JSONPathColumn::SUGGESTIONS_MIN_PER_GROUP', 1)
      dossier_in('Zurich')

      expect(column.filter_options([groupe.id])).to eq(['Zurich'])
    end

    it 'returns a copy of static options' do
      options = [['Lyon', 'Lyon']]
      static = described_class.new(procedure_id: procedure.id, label: 'label', stable_id:, tdc_type:, jsonpath:, displayable: true, mandatory: true, options_for_select: options)

      static.filter_options([groupe.id]) << ['Paris', 'Paris']
      expect(static.options_for_select).to eq([['Lyon', 'Lyon']])
    end
  end

  describe '#initializer' do
    let(:jsonpath) { %{$.'city_name} }

    it { expect(column.jsonpath).to eq(%{$.''city_name}) }
  end
end
