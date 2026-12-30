# frozen_string_literal: true

describe Conditions::ChampsConditionsComponent, type: :component do
  include Logic

  let(:procedure) { create(:procedure) }

  describe 'render' do
    let(:tdc) { create(:type_de_champ, condition:) }
    let(:condition) { nil }
    let(:upper_tdcs) { [] }
    let(:component) { described_class.new(tdc:, upper_tdcs:, procedure:) }
    let(:column_mode) { false }
    # public champs then list their targets in full: they may cite private annotations
    let(:annotation_condition_champs_public) { false }

    before do
      allow(procedure).to receive(:champ_value_in_condition?).and_return(!column_mode)
      Flipper.enable(:annotation_condition_champs_public, procedure) if annotation_condition_champs_public
      render_inline(component)
    end

    context 'when there are no upper tdc' do
      it { expect(page).not_to have_text('Logique conditionnelle') }
    end

    context 'when there are upper tdcs but not managed' do
      let(:upper_tdcs) { [build(:type_de_champ_email)] }

      it { expect(page).not_to have_text('Logique conditionnelle') }
    end

    context 'when there are upper tdc but no condition to display' do
      let(:upper_tdcs) { [build(:type_de_champ_integer_number)] }

      it do
        expect(page).to have_text('Logique conditionnelle')
        expect(page).to have_button('cliquer pour activer')
        expect(page).not_to have_selector('table')
      end
    end

    context 'in column mode, when the upper tdc offers columns without being conditionable' do
      let(:upper_tdcs) { [create(:type_de_champ_linked_drop_down_list)] }
      let(:column_mode) { true }

      it { expect(page).to have_text('Logique conditionnelle') }
    end

    context 'in column mode, when the upper tdcs offer no column a condition may cite' do
      let(:upper_tdcs) { [build(:type_de_champ_text), build(:type_de_champ_date)] }
      let(:column_mode) { true }

      it { expect(page).not_to have_text('Logique conditionnelle') }
    end

    context 'when the upper tdc is a pre_rempli' do
      let(:upper_tdcs) { [create(:type_de_champ_pre_rempli, drop_down_options: ['a', 'b'])] }

      context 'in champ_value mode' do
        it { expect(page).to have_text('Logique conditionnelle') }
      end

      context 'in column_value mode' do
        let(:column_mode) { true }

        it { expect(page).to have_text('Logique conditionnelle') }
      end
    end

    context 'when there are upper tdc and a condition' do
      let(:upper_tdc) { create(:type_de_champ_integer_number) }
      let(:upper_tdcs) { [upper_tdc] }

      shared_examples 'targeted condition rendering' do
        let(:upper_tdc_type) { :integer_number }

        context 'and one condition' do
          let(:condition) { ds_eq(target, constant(1)) }

          it do
            expect(page).to have_button('cliquer pour désactiver')
            expect(page).to have_selector('table')
            expect(page).to have_selector('tbody > tr', count: 1)
          end
        end

        context 'focus one row' do
          context 'enum' do
            let(:upper_tdc_type) { :drop_down_list }
            let(:condition) { empty_operator(target, constant(true)) }

            it do
              expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
              expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: ['Sélectionner', 'val1', 'val2', 'val3'])
            end
          end

          context 'regions' do
            let(:upper_tdc_type) { :regions }
            let(:condition) { empty_operator(target, constant(true)) }
            let(:region_options) { APIGeoService.regions.map { _1[:name] } }

            it do
              expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
              expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: (['Sélectionner'] + region_options))
            end
          end
        end

        context 'when the conditions are contradictory' do
          let(:condition) { ds_and([greater_than(target, constant(3)), less_than(target, constant(2))]) }

          it 'names the field and the conflicting rows' do
            expect(page).to have_selector('.errors-summary', text: "Aucune valeur du champ « #{upper_tdc.libelle} » ne vérifie à la fois « supérieur à 3 » et « inférieur à 2 ».")
          end
        end

        context 'when there are 3 conditions' do
          let(:condition) do
            ds_or([
              ds_eq(target, constant(1)),
              ds_eq(target, empty),
              greater_than(target, constant(3)),
            ])
          end

          it do
            expect(page).to have_selector('tbody > tr', count: 3)
            expect(page).to have_select("type_de_champ_condition_form_top_operator_name", selected: "Ou", options: ['Et', 'Ou'])
          end
        end
      end

      context 'in champ_value mode' do
        let(:upper_tdc) { create(:"type_de_champ_#{upper_tdc_type}") }
        let(:target) { champ_value(upper_tdc.stable_id) }

        include_examples 'targeted condition rendering'
      end

      context 'in column_value mode' do
        let(:column_mode) { true }
        # Le upper_tdc doit être attaché à la procedure pour que la
        # désérialisation de la condition (Column.find) retrouve la colonne.
        let(:procedure) do
          create(:procedure, public_type_de_champs: [{ type: upper_tdc_type, libelle: 'col' }])
        end
        let(:upper_tdc) { procedure.draft_revision.type_de_champs.first }
        let(:target) { champ_column_value(upper_tdc.columns(procedure_id: procedure.id).first) }

        include_examples 'targeted condition rendering'
      end

      context 'focus one row' do
        context 'empty' do
          let(:condition) { empty_operator(empty, empty) }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', options: ['Est'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: ['Sélectionner'])
          end
        end

        context 'number' do
          let(:condition) { empty_operator(constant(1), constant(0)) }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Égal à'])
            expect(page).to have_selector('input[name="type_de_champ[condition_form][rows][][value]"][value=0]')
          end
        end

        context 'boolean' do
          let(:condition) { empty_operator(constant(true), constant(true)) }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est', 'N’est pas'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: ['Oui', 'Non'])
          end
        end

        context 'communes' do
          let(:communes) { create(:type_de_champ_communes) }
          let(:upper_tdcs) { [communes] }
          let(:condition) { empty_operator(champ_value(communes.stable_id), constant(true)) }
          let(:departement_options) { APIGeoService.departements.map { "#{_1[:code]} – #{_1[:name]}" } }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: (['Sélectionner'] + departement_options))
          end
        end

        context 'epcis' do
          let(:epcis) { create(:type_de_champ_epci) }
          let(:upper_tdcs) { [epcis] }
          let(:condition) { empty_operator(champ_value(epcis.stable_id), constant(true)) }
          let(:departement_options) { APIGeoService.departements.map { "#{_1[:code]} – #{_1[:name]}" } }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: (['Sélectionner'] + departement_options))
          end
        end

        context 'departements' do
          let(:departements) { create(:type_de_champ_departements) }
          let(:upper_tdcs) { [departements] }
          let(:condition) { empty_operator(champ_value(departements.stable_id), constant(true)) }
          let(:departement_options) { APIGeoService.departements.map { "#{_1[:code]} – #{_1[:name]}" } }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: (['Sélectionner'] + departement_options))
          end
        end

        context 'pays' do
          let(:pays) { create(:type_de_champ_pays) }
          let(:upper_tdcs) { [pays] }
          let(:condition) { empty_operator(champ_value(pays.stable_id), constant(true)) }
          let(:pays_options) { APIGeoService.countries.map { "#{_1[:name]} – #{_1[:code]}" } }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: (['Sélectionner'] + pays_options))
          end
        end

        context 'address' do
          let(:address) { create(:type_de_champ_address) }
          let(:upper_tdcs) { [address] }
          let(:condition) { empty_operator(champ_value(address.stable_id), constant(true)) }
          let(:departement_options) { APIGeoService.departements.map { "#{_1[:code]} – #{_1[:name]}" } }

          it do
            expect(page).to have_select('type_de_champ[condition_form][rows][][operator_name]', with_options: ['Est'])
            expect(page).to have_select('type_de_champ[condition_form][rows][][value]', options: (['Sélectionner'] + departement_options))
          end
        end
      end

      context 'and a private annotation among the sources' do
        let(:procedure) do
          create(:procedure,
            public_type_de_champs: [{ type: :header_section, level: 1, libelle: 'Section publique' }, { type: :yes_no, libelle: 'Statut' }],
            private_type_de_champs: [{ type: :yes_no, libelle: 'Statut' }])
        end
        let(:annotation_condition_champs_public) { true }
        let(:annotation) { procedure.draft_revision.private_root_type_de_champs.first }
        let(:upper_tdcs) { procedure.draft_revision.public_root_type_de_champs + [annotation] }
        let(:condition) { ds_eq(champ_value(annotation.stable_id), constant(true)) }
        let(:select) { "select[name='type_de_champ[condition_form][rows][][targeted_champ]']" }

        it 'groups it apart from the last public section' do
          expect(page).to have_selector("#{select} > option[disabled]", text: 'Section publique')
          expect(page).to have_selector("#{select} > option", text: 'Statut', count: 1)
          expect(page).to have_selector("#{select} > optgroup[label='Annotations privées'] > option[selected]", text: 'Statut')
        end
      end

      context 'and header sections among the sources' do
        let(:procedure) do
          create(:procedure, public_type_de_champs: [
            { type: :header_section, level: 2, libelle: 'Première partie' },
            { type: :yes_no, libelle: 'a' },
            { type: :header_section, level: 3, libelle: 'Sous-partie' },
            { type: :yes_no, libelle: 'b' },
            { type: :header_section, level: 1, libelle: 'Seconde partie' },
            { type: :yes_no, libelle: 'c' },
          ])
        end
        let(:annotation_condition_champs_public) { true }
        let(:upper_tdcs) { procedure.draft_revision.public_root_type_de_champs }
        let(:condition) { empty_operator(empty, empty) }
        let(:select) { "select[name='type_de_champ[condition_form][rows][][targeted_champ]']" }

        it 'groups them under the ones at the top of the tree, whatever the level they declare' do
          expect(page.all("#{select} > option").map(&:text)).to eq(['Sélectionner', 'Première partie', 'a', 'b', 'Seconde partie', 'c'])
          expect(page.all("#{select} > option[disabled]").map(&:text)).to eq(['Première partie', 'Seconde partie'])
        end
      end

      context 'listing its targets from the template of the editor' do
        let(:procedure) do
          create(:procedure, public_type_de_champs: [
            { type: :header_section, level: 1, libelle: 'Partie' },
            { type: :yes_no, libelle: 'a' },
            { type: :yes_no, libelle: 'b' },
          ])
        end
        let(:upper_tdcs) { procedure.draft_revision.public_root_type_de_champs }
        let(:b) { upper_tdcs.last }
        let(:condition) { ds_eq(champ_value(b.stable_id), constant(true)) }
        let(:select) { "select[name='type_de_champ[condition_form][rows][][targeted_champ]']" }

        it 'renders the chosen target only, for the controller to fill in the others' do
          expect(page.all("#{select} > option").map(&:text)).to eq(['Sélectionner', 'b'])
          expect(page).to have_selector("#{select}[data-controller='condition-targets-template'][data-condition-targets-template-stable-id-value='#{tdc.stable_id}']:not(.alert)")
          expect(page).to have_selector("#{select} > option[selected]", text: 'b')
        end

        context 'when the chosen target is no longer above' do
          let(:condition) { ds_eq(champ_value(123_456), constant(true)) }

          it 'leaves « Sélectionner » chosen and flags it' do
            expect(page.all("#{select} > option").map(&:text)).to eq(['Sélectionner'])
            expect(page).to have_selector("#{select}.alert > option[selected]", text: 'Sélectionner')
          end
        end

        context 'for a private annotation' do
          let(:tdc) { create(:type_de_champ, :private, condition:) }

          it 'renders every target' do
            expect(page.all("#{select} > option").map(&:text)).to eq(['Sélectionner', 'Partie', 'a', 'b'])
            expect(page).to have_no_selector("#{select}[data-controller]")
          end
        end

        context 'in column mode' do
          let(:procedure) do
            create(:procedure, public_type_de_champs: [
              { type: :header_section, level: 1, libelle: 'Partie' },
              { type: :yes_no, libelle: 'a' },
              { type: :address, libelle: 'adresse' },
            ])
          end
          let(:column_mode) { true }
          let(:adresse) { upper_tdcs.last }
          let(:condition) { ds_eq(champ_column_value(adresse.columns(procedure_id: procedure.id).find { it.label.end_with?('Région') }), constant('53')) }

          it 'renders the chosen column only, named from the champ it belongs to' do
            expect(page.all("#{select} > option").map(&:text)).to eq(['Sélectionner', 'adresse – Région'])
            expect(page).to have_selector("#{select}[data-controller='condition-targets-template']:not(.alert) > option[selected]", text: 'adresse – Région')
          end

          context 'when the champ no longer offers the column' do
            let(:condition) { ds_eq(Logic::ChampColumnValue.new(adresse.stable_id, "type_de_champ/#{adresse.stable_id}-$.unknown"), constant('53')) }

            it 'leaves « Sélectionner » chosen and flags it' do
              expect(page.all("#{select} > option").map(&:text)).to eq(['Sélectionner'])
              expect(page).to have_selector("#{select}.alert > option[selected]", text: 'Sélectionner')
            end
          end
        end
      end

      context 'and 2 conditions' do
        let(:condition) { ds_and([empty_operator(empty, empty), empty_operator(empty, empty)]) }

        it do
          expect(page).to have_selector('tbody > tr', count: 2)
          expect(page).to have_select("type_de_champ_condition_form_top_operator_name", selected: "Et", options: ['Et', 'Ou'])
        end
      end
    end
  end

  describe '.rows' do
    let(:tdc) { build(:type_de_champ, condition: condition) }
    let(:condition) { nil }

    subject { described_class.new(tdc: tdc, upper_tdcs: [], procedure: procedure).send(:rows) }

    context 'when there is one condition' do
      let(:condition) { ds_eq(empty, constant(1)) }

      it { is_expected.to eq([[empty, Logic::Eq.name, constant(1)]]) }
    end

    context 'when there are 2 conditions' do
      let(:condition) { ds_and([ds_eq(empty, constant(1)), ds_eq(empty, empty)]) }

      let(:expected) do
        [
          [empty, Logic::Eq.name, constant(1)],
          [empty, Logic::Eq.name, empty],
        ]
      end

      it { is_expected.to eq(expected) }
    end

    context 'when there are 3 conditions' do
      let(:upper_tdc) { create(:type_de_champ_integer_number) }
      let(:upper_tdcs) { [upper_tdc] }

      let(:condition) do
        ds_or([
          ds_eq(champ_value(upper_tdc.stable_id), constant(1)),
          ds_eq(champ_value(upper_tdc.stable_id), empty),
          greater_than(champ_value(upper_tdc.stable_id), constant(3)),
        ])
      end

      let(:expected) do
        [
          [champ_value(upper_tdc.stable_id), Logic::Eq.name, constant(1)],
          [champ_value(upper_tdc.stable_id), Logic::Eq.name, empty],
          [champ_value(upper_tdc.stable_id), Logic::GreaterThan.name, constant(3)],
        ]
      end

      it { is_expected.to eq(expected) }
    end
  end
end
