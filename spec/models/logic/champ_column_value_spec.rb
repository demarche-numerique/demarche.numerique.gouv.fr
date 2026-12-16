# frozen_string_literal: true

describe Logic::ChampColumnValue do
  include Logic

  let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :yes_no, libelle: 'yes' }]) }
  let(:column) { procedure.find_column(label: 'yes') }
  let(:champ_column_value) { Logic::ChampColumnValue.new(column.stable_id, column.column_id) }

  describe '#compute' do
    let(:dossier) { create(:dossier, procedure:) }
    let(:champ) { dossier.champ_data.first }

    before { champ.update(value: 'true') }

    it { expect(champ_column_value.compute([champ])).to be(true) }

    context 'when the targeted champ is not visible' do
      before { allow(champ).to receive(:visible?).and_return(false) }

      it { expect(champ_column_value.compute([champ])).to be_nil }
    end

    context 'when the targeted champ is blank' do
      before { champ.update(value: nil) }

      it { expect(champ_column_value.compute([champ])).to be_nil }
    end

    context 'when the targeted champ is missing from the list' do
      it { expect(champ_column_value.compute([])).to be_nil }
    end

    context 'when the type de champ no longer offers the column' do
      let(:champ_column_value) { Logic::ChampColumnValue.new(column.stable_id, "#{column.column_id}-$.postal_code") }

      it { expect(champ_column_value.compute([champ])).to be_nil }

      context 'when the targeted champ is blank' do
        before { champ.update(value: nil) }

        it { expect(champ_column_value.compute([champ])).to be_nil }
      end
    end

    context 'with a checkbox' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :checkbox, libelle: 'yes' }]) }

      it { expect(champ_column_value.compute([champ])).to be(true) }

      context 'when nobody touched it' do
        before { champ.update(value: nil) }

        it 'reads unchecked' do
          expect(champ_column_value.compute([champ])).to be(false)
          expect(ds_eq(champ_column_value, constant(false)).compute([champ])).to be(true)
        end
      end

      context 'when it is not visible' do
        before do
          champ.update(value: nil)
          allow(champ).to receive(:visible?).and_return(false)
        end

        it { expect(champ_column_value.compute([champ])).to be_nil }
      end
    end
  end

  # stable_id is needed when computing error (Eq.errors)
  describe '#stable_id' do
    it { expect(champ_column_value.stable_id).to eq(column.stable_id) }
  end

  # Preserves parity with Logic::ChampValue: a condition on a drop_down_list with
  # "other" enabled compares against the OTHER sentinel, not the human label
  # surfaced by ChampColumn#value in the dashboard.
  describe '#compute with a drop_down_list with other enabled' do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :drop_down_list, libelle: 'menu', drop_down_other: true },
      ])
    end
    let(:column) { procedure.find_column(label: 'menu') }
    let(:champ_column_value) { Logic::ChampColumnValue.new(column.stable_id, column.column_id) }
    let(:dossier) { create(:dossier, procedure:) }
    let(:champ) { dossier.champ_data.first }

    context "when the user picked 'other' without typing a value" do
      before { champ.update!(value: Champs::DropDownListChamp::OTHER) }

      it { expect(champ_column_value.compute([champ])).to eq(Champs::DropDownListChamp::OTHER) }
    end

    context "when the user picked 'other' and typed a custom value" do
      before do
        champ.update!(value: Champs::DropDownListChamp::OTHER)
        champ.update!(value_other: 'ma valeur')
      end

      it { expect(champ_column_value.compute([champ])).to eq(Champs::DropDownListChamp::OTHER) }
    end
  end

  describe '#sources' do
    it { expect(champ_column_value.sources).to eq([column.stable_id]) }
  end

  describe '#errors' do
    it do
      expect(champ_column_value.errors(procedure.active_revision.type_de_champs)).to eq([])
      expect(champ_column_value.errors([])).to eq([{ type: :not_available }])
    end
  end

  describe '#type' do
    let(:draft_tdcs) { procedure.draft_revision.type_de_champs }
    let(:column) { draft_tdcs.first.columns(procedure_id: procedure.id).first }

    subject { Logic::ChampColumnValue.new(column.stable_id, column.column_id).type(draft_tdcs) }

    context 'integer column' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :integer_number, libelle: 'n' }]) }
      let(:label) { 'n' }

      it { is_expected.to eq(:number) }
    end

    context 'decimal column' do
      let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :decimal_number, libelle: 'd' }]) }
      let(:label) { 'd' }

      it { is_expected.to eq(:number) }
    end

    context 'yes_no column' do
      let(:label) { 'yes' }

      it { is_expected.to eq(:boolean) }
    end

    context 'drop_down_list column' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :drop_down_list, libelle: 'menu' }]) }
      let(:label) { 'menu' }

      it { is_expected.to eq(:enum) }

      context 'when a tdc has changed between revision' do
        let(:stable_id) { procedure.active_revision.type_de_champs.first.stable_id }

        before do
          draft = procedure.draft_revision
          draft.update_type_de_champ(draft.find_and_ensure_exclusive_use(stable_id).becomes_type('multiple_drop_down_list'), type_champ: 'multiple_drop_down_list')
        end

        it { is_expected.to eq(:enums) }
      end
    end
  end

  describe '#options' do
    describe 'when there are different revision' do
      let(:procedure) { create(:procedure, :published, public_type_de_champs: [linked_drop_down]) }
      let(:draft_tdcs) { procedure.draft_revision.type_de_champs }
      let(:linked_drop_down) do
        { type: :linked_drop_down_list, libelle: 'linked', drop_down_options: }
      end
      let(:drop_down_options) { ['--1--', 'A', '--2--', 'B'] }
      let(:linked_drop_down_stable_id) { procedure.active_revision.type_de_champs.first.stable_id }
      let(:column) { procedure.find_column(label: 'linked (Secondaire)') }
      let(:champ_column_value) { Logic::ChampColumnValue.new(column.stable_id, column.column_id) }

      before do
        procedure.draft_revision
          .find_and_ensure_exclusive_use(linked_drop_down_stable_id).update(drop_down_options: ['--1--', 'A', '--2--', 'C'])
      end

      it 'are based on the tdc given as arg' do
        expect(champ_column_value.options(draft_tdcs).map(&:first)).to eq(['A', 'C'])
      end
    end
  end

  describe '#to_s' do
    it { expect(champ_column_value.to_s(procedure.active_revision.type_de_champs)).to eq(column.label) }
  end

  describe 'serialization round-trip' do
    it 'rebuilds an equal ChampColumnValue from to_h' do
      rebuilt = Logic::ChampColumnValue.from_h(champ_column_value.to_h)

      expect(rebuilt).to eq(champ_column_value)
      expect(rebuilt.sources).to eq(champ_column_value.sources)
    end

    it 'rebuilds an equal ChampColumnValue from to_json (Logic.from_json)' do
      rebuilt = Logic.from_json(champ_column_value.to_json)

      expect(rebuilt).to eq(champ_column_value)
    end
  end

  describe '#==' do
    let(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :yes_no, libelle: 'yes' },
        { type: :integer_number, libelle: 'n' },
      ])
    end

    it 'is equal to another ChampColumnValue pointing to the same column' do
      column = procedure.find_column(label: 'yes')
      other = Logic::ChampColumnValue.new(column.stable_id, column.column_id)

      expect(champ_column_value).to eq(other)
    end

    it 'is not equal to a ChampColumnValue pointing to another column' do
      column = procedure.find_column(label: 'n')
      other = Logic::ChampColumnValue.new(column.stable_id, column.column_id)

      expect(champ_column_value).not_to eq(other)
    end
  end

  describe 'when the type de champ became a repetition' do
    let(:procedure) { create(:procedure, :published, public_type_de_champs: [{ type: :yes_no, libelle: 'yes' }]) }
    let(:repetition) { procedure.draft_revision.type_de_champs.first }
    let(:champ) { double(stable_id: repetition.stable_id, visible?: true, type_de_champ: repetition) }

    before do
      procedure.draft_revision
        .find_and_ensure_exclusive_use(column.stable_id)
        .update(type_champ: 'repetition')
    end

    it 'is no longer available' do
      draft_tdcs = procedure.draft_revision.reload.type_de_champs

      expect(repetition).to be_repetition
      expect(champ_column_value.errors(draft_tdcs)).to eq([{ type: :not_available }])
      expect(champ_column_value.type(draft_tdcs)).to eq(:unmanaged)
      expect(champ_column_value.possible_values(draft_tdcs)).to be_nil
      expect(champ_column_value.compute([champ])).to be_nil
    end
  end

  describe 'when the underlying column has disappeared' do
    let(:h_id) { { procedure_id: 999_999, column_id: "type_de_champ/123" } }
    let(:broken) { Logic::ChampColumnValue.from_h({ "term" => "Logic::ChampColumnValue", "column_id" => h_id, "stable_id" => 1234 }) }

    it 'does not raise on from_h' do
      expect { broken }.not_to raise_error
    end

    it do
      expect(broken.compute([])).to be_nil
      expect(broken.type([])).to eq(:unmanaged)
      expect(broken.options([])).to eq([])
      expect(broken.sources).to eq([1234])
      expect(broken.to_s([])).to be_nil
    end

    it 'errors always returns :not_available, regardless of the tdcs passed' do
      expect(broken.errors([])).to eq([{ type: :not_available }])
      expect(broken.errors(procedure.active_revision.type_de_champs)).to eq([{ type: :not_available }])
    end

    it 'to_h preserves the original h_id (no nesting / no wrapping leak)' do
      expect(broken.to_h).to eq({ "term" => "Logic::ChampColumnValue", "column_id" => h_id, 'stable_id' => 1234 })
    end

    it 'survives multiple save/reload cycles without growing nested wrappers' do
      twice_round_tripped = Logic::ChampColumnValue.from_h(broken.to_h)

      expect(twice_round_tripped.to_h).to eq(broken.to_h)
    end
  end
end
