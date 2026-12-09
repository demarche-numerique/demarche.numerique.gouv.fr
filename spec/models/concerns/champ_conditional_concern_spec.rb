# frozen_string_literal: true

describe ChampConditionalConcern do
  include Logic

  let(:procedure) { create(:procedure, public_type_de_champs: [{ type: :decimal_number, stable_id: 99 }, { type: :decimal_number, stable_id: 999, condition: }]) }
  let(:dossier) { create(:dossier, :en_construction, :with_populated_champs, procedure:) }
  let(:champ) { dossier.public_root_champs.find { _1.stable_id == 99 }.tap { _1.update_column(:value, '1.1234') } }
  let(:last_champ) { dossier.public_root_champs.find { _1.stable_id == 999 }.tap { _1.update_column(:value, '1.1234') } }
  let(:condition) { nil }

  describe '#used_by_a_form_condition?' do
    context "when there are no condition" do
      it { expect(champ.used_by_a_form_condition?).to eq(false) }
    end

    context "when other tdc has a condition" do
      let(:condition) { ds_eq(champ_value(99), constant(1)) }

      it { expect(champ.used_by_a_form_condition?).to eq(true) }
    end
  end

  describe '#visible?' do
    context "when there are no condition" do
      it {
        expect(champ.visible?).to eq(true)
        expect(champ.valid?(:champ_value)).to eq(false)

        expect(last_champ.visible?).to eq(true)
        expect(last_champ.valid?(:champ_value)).to eq(false)
      }
    end

    context "when other tdc has a condition" do
      let(:condition) { ds_eq(champ_value(99), constant(1)) }

      it {
        expect(champ.visible?).to eq(true)
        expect(champ.valid?(:champ_value)).to eq(false)

        expect(last_champ.visible?).to eq(false)
        expect(last_champ.valid?(:champ_value)).to eq(true)
      }
    end

    context 'inside a repetition' do
      let(:procedure) do
        create(:procedure, :published, public_type_de_champs: [
          {
            type: :repetition,
            children: [{ type: :yes_no }],
            condition:,
          },
        ])
      end

      let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
      let(:first_repet) { dossier.champ_data.find { it.type == "Champs::RepetitionChamp" } }
      let(:first_yes_no) { dossier.champ_data.find { it.type == "Champs::YesNoChamp" && it.row_id == first_repet.row_id } }

      context 'when the repetition is visible' do
        let(:condition) { nil }

        it 'the enclosed champ is hidden' do
          expect(first_repet.visible?).to be true
          expect(first_yes_no.visible?).to be true
        end
      end

      context 'when the repetition is hidden' do
        let(:condition) { ds_eq(constant(true), constant(false)) }

        it 'the enclosed champ is hidden' do
          expect(first_repet.visible?).to be false
          expect(first_yes_no.visible?).to be false
        end
      end
    end

    context 'inside a header section' do
      let(:procedure) do
        create(:procedure, public_type_de_champs: [
          { type: :header_section, level: 1, stable_id: 10, condition: },
          { type: :text, stable_id: 11 },
          { type: :header_section, level: 2, stable_id: 12 },
          { type: :text, stable_id: 13 },
          { type: :repetition, stable_id: 14, children: [{ type: :text, stable_id: 15 }] },
          { type: :header_section, level: 1, stable_id: 20 },
          { type: :text, stable_id: 21 },
        ])
      end
      let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
      let(:champs) { dossier.public_flat_champs }
      let(:condition) { ds_eq(constant(true), constant(false)) }

      def stable_ids(champs) = champs.map(&:stable_id).uniq

      it 'is hidden with its section, whatever the depth' do
        expect(stable_ids(champs.filter(&:visible?))).to eq([20, 21])
        expect(stable_ids(champs.filter(&:conditional_display?))).to eq([10, 11, 12, 13, 14, 15])
      end

      context 'when the section is visible' do
        let(:condition) { ds_eq(constant(true), constant(true)) }

        it { expect(stable_ids(champs.filter(&:visible?))).to eq([10, 11, 12, 13, 14, 15, 20, 21]) }
      end

      context 'on a procedure where the condition of a header section hides its title only' do
        before { procedure.update!(section_conditions_enabled: false) }

        it 'stays visible' do
          expect(stable_ids(champs.filter(&:visible?))).to eq([11, 12, 13, 14, 15, 20, 21])
          expect(stable_ids(champs.filter(&:conditional_display?))).to eq([10])
        end
      end
    end

    context 'with header sections standing in for the title of a section' do
      let(:procedure) do
        create(:procedure, public_type_de_champs: [
          { type: :yes_no, stable_id: 1 },
          { type: :header_section, level: 1, stable_id: 10, condition: ds_eq(champ_value(1), constant(true)) },
          { type: :header_section, level: 1, stable_id: 11, condition: ds_eq(champ_value(1), constant(false)) },
          { type: :text, stable_id: 12 },
          { type: :header_section, level: 2, stable_id: 13 },
          { type: :text, stable_id: 14 },
          { type: :header_section, level: 1, stable_id: 20 },
          { type: :header_section, level: 1, stable_id: 21, condition: ds_eq(constant(true), constant(false)) },
          { type: :text, stable_id: 22 },
        ])
      end
      let(:dossier) { create(:dossier, procedure:) }
      let(:value) { 'true' }

      before { dossier.champ_data.find { it.stable_id == 1 }.update_columns(value:) }

      def visible_stable_ids = dossier.reload.public_flat_champs.filter(&:visible?).map(&:stable_id)

      # 20 holds nothing but has no condition: 21 heads a section of its own
      it 'shows the content of the section under the title that shows' do
        expect(visible_stable_ids).to eq([1, 10, 12, 13, 14, 20])
      end

      context 'when the other title shows' do
        let(:value) { 'false' }

        it { expect(visible_stable_ids).to eq([1, 11, 12, 13, 14, 20]) }
      end
    end

    context 'when the condition of a header section reads a champ of its own section' do
      let(:procedure) do
        create(:procedure, public_type_de_champs: [
          { type: :header_section, level: 1, stable_id: 10, condition: ds_eq(champ_value(11), constant(true)) },
          { type: :yes_no, stable_id: 11 },
        ])
      end
      let(:dossier) { create(:dossier, procedure:) }

      before { dossier.champ_data.find { it.stable_id == 11 }&.update_columns(value: 'true') }

      it 'ends, with nothing of the loop showing' do
        expect(dossier.reload.public_flat_champs.filter(&:visible?)).to be_empty
      end
    end

    context 'when the condition reads a checkbox nobody touched' do
      let(:unchecked) { ds_eq(Logic::ChampColumnValue.new(99, 'type_de_champ/99'), constant(false)) }
      let(:procedure) do
        create(:procedure, public_type_de_champs: [
          { type: :checkbox, stable_id: 99 },
          { type: :text, stable_id: 999, condition: unchecked },
        ])
      end
      let(:dossier) { create(:dossier, procedure:) }
      let(:conditional_champ) { dossier.public_root_champs.find { it.stable_id == 999 } }

      it 'reads « Non »' do
        expect(conditional_champ.visible?).to be true
      end
    end

    context 'when the condition reads a champ whose type changed since it was written' do
      let(:procedure) do
        create(:procedure, public_type_de_champs: [
          { type: :checkbox, stable_id: 99 },
          { type: :text, stable_id: 999, condition: ds_eq(champ_value(99), constant(true)) },
        ])
      end
      let(:dossier) { create(:dossier, procedure:) }
      let(:conditional_champ) { dossier.public_root_champs.find { it.stable_id == 999 } }

      before do
        dossier.champ_data.find { it.stable_id == 99 }.update_columns(type: 'Champs::YesNoChamp', value: 'true')
        dossier.reload
      end

      it 'reads the value the form displays' do
        expect(dossier.public_root_champs.first).to be_true
        expect(conditional_champ.visible?).to be true
      end
    end

    context 'when the condition no longer fits the type of the champ it reads' do
      let(:procedure) do
        create(:procedure, public_type_de_champs: [
          { type: :multiple_drop_down_list, stable_id: 99, options: ['val1', 'val2'] },
          { type: :text, stable_id: 999, condition: ds_include(champ_value(99), constant('val1')) },
        ])
      end
      let(:dossier) { create(:dossier, procedure:) }
      let(:conditional_champ) { dossier.public_root_champs.find { it.stable_id == 999 } }

      # the admin tests the draft procedure, then turns the champ the
      # condition reads into a yes/no: nothing rewrites the condition, and the
      # draft is only validated at publication
      before do
        draft = procedure.draft_revision
        draft.update_type_de_champ(draft.find_and_ensure_exclusive_use(99), type_champ: 'yes_no')
        dossier.champ_data.find { it.stable_id == 99 }.update_columns(value: 'true')
        dossier.reload
      end

      it 'is not met, so the champ is hidden' do
        expect(conditional_champ.visible?).to be false
      end
    end
  end

  describe '#submitted_filled?' do
    context 'when dossier on submitted revision' do
      it { expect(champ.submitted_filled?).to be_falsey }
    end

    context 'when dossier not on submitted revision' do
      before {
        procedure.publish_revision!(procedure.administrateurs.first)
        dossier.rebase!
        dossier.reload
      }

      it { expect(champ.submitted_filled?).to be_truthy }

      context 'when champ is empty' do
        before { champ.update(value: nil) }
        it { expect(champ.submitted_filled?).to be_falsey }
      end
    end
  end
end
