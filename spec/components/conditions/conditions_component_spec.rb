# frozen_string_literal: true

describe Conditions::ConditionsComponent, type: :component do
  # What a condition may cite of a champ in column mode: the columns a row can
  # compare. Whether a champ is a source in this mode is read off them.
  describe '.target_columns' do
    let_it_be(:procedure, refind: true) { create(:procedure, :with_all_champs) }
    let(:root_type_de_champs) { procedure.draft_revision.public_root_type_de_champs }

    def target_columns(type_de_champ) = described_class.target_columns(type_de_champ, procedure_id: procedure.id)

    it 'gives some to these types of champ only' do
      expect(root_type_de_champs.filter { target_columns(it).present? }.map(&:type_champ)).to contain_exactly(
        'civilite', 'address', 'communes', 'departements', 'regions', 'pays', 'siret',
        'decimal_number', 'integer_number', 'checkbox', 'drop_down_list', 'multiple_drop_down_list',
        'linked_drop_down_list', 'yes_no', 'annuaire_education', 'rna', 'rnf', 'epci', 'pre_rempli',
        'quotient_familial', 'etudiant_boursier', 'aah'
      )
    end

    it 'gives the columns a row can compare: a number, a choice, choices, yes or no' do
      address = root_type_de_champs.find(&:address?)

      expect(target_columns(address).map { [it.column_id, it.type] }).to eq([
        ["type_de_champ/#{address.stable_id}-$.department_code", :enum],
        ["type_de_champ/#{address.stable_id}-$.region_code", :enum],
      ])
    end

    it 'gives none to a repetition' do
      expect(target_columns(root_type_de_champs.find(&:repetition?))).to eq([])
    end

    # A champ becomes a source, or stops being one, as its type changes only:
    # the options of a list add or remove columns, never all of them.
    describe 'whatever the options of a list' do
      let_it_be(:procedure, refind: true) do
        create(:procedure, public_type_de_champs: [
          { type: :drop_down_list, options: ['a'] },
          { type: :multiple_drop_down_list, options: [] },
          { type: :drop_down_list, options: [] },
        ])
      end

      it 'gives some to a list, simple or advanced, with or without a referentiel or options' do
        drop_down, multiple, without_options = root_type_de_champs
        expect([multiple, without_options].map { target_columns(it).size }).to eq([1, 1])

        drop_down.update!(drop_down_mode: 'advanced')
        expect(target_columns(drop_down).size).to eq(1)

        drop_down.update!(referentiel: create(:csv_referentiel, :with_items))
        expect(target_columns(drop_down).size).to eq(4)
      end
    end
  end
end
