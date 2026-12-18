# frozen_string_literal: true

describe 'As an administrateur I can edit types de champ condition', js: true do
  include Logic

  let(:administrateur) { procedure.administrateurs.first }
  let(:procedure) do
    create(:procedure,
           public_type_de_champs: [
             { type: :integer_number, libelle: 'age' },
             { type: :text, libelle: 'nom du parent' },
           ])
  end
  let(:procedure_id) { procedure.id }

  let(:first_tdc) { procedure.draft_revision.type_de_champs.first }
  let(:second_tdc) { procedure.draft_revision.type_de_champs.second }

  before do
    login_as administrateur.user, scope: :user
    visit champs_admin_procedure_path(procedure)
  end

  # the condition of a champ is edited in the drawer of its properties
  def open_condition
    open_champ_properties('nom du parent', tab: 'Logique conditionnelle')
  end

  shared_examples 'condition editor' do
    scenario 'add/remove/add condition' do
      open_condition

      click_on 'cliquer pour activer'
      find('button[title="Supprimer la ligne"]').click
      click_on 'cliquer pour activer'
      expect(page).to have_css('.condition-table')
    end

    scenario "adding a new condition" do
      open_condition
      click_on 'cliquer pour activer'

      within '.condition-table tbody tr:nth-child(1)' do
        expect(page).to have_select('type_de_champ[condition_form][rows][][targeted_champ]', options: ['Sélectionner', 'age'])

        within('.target') { select('age') }
        within('.operator') { select('Supérieur ou égal à') }
        within('.value') { fill_in with: 18 }
      end

      expected_condition = greater_than_eq(champ_column_value(first_tdc.columns(procedure_id:).first), constant(18))
      wait_until { second_tdc.reload.condition == expected_condition }

      # the card says the champ has a condition
      close_champ_properties
      within champ_card('nom du parent') do
        expect(page).to have_css('.fr-badge', text: 'Logique conditionnelle')
      end
    end

    scenario "the first type de champ is removed" do
      within champ_card('age') do
        accept_alert do
          click_on 'Supprimer'
        end
      end
      expect(page).to have_selector('.type-de-champ-card', count: 1)

      # no champ to depend on: no condition to edit
      open_champ_properties('nom du parent')
      expect(page).to have_css('[role=tab]', exact_text: 'Général')
      expect(page).to have_no_content('Logique conditionnelle')
    end

    context 'with a preexisting condition' do
      before do
        second_tdc.update(condition: greater_than_eq(target_value, constant(18)))

        page.refresh
      end

      scenario "removing all conditions" do
        within champ_card('nom du parent') do
          expect(page).to have_css('.fr-badge', text: 'Logique conditionnelle')
        end

        open_condition
        accept_alert do
          click_on 'cliquer pour désactiver'
        end

        # the condition table is deleted
        expect(page).to have_no_table

        close_champ_properties
        expect(page).to have_no_css('.fr-badge', text: 'Logique conditionnelle')
      end

      scenario "removing a condition" do
        open_condition
        within '.condition-table tbody tr:nth-child(1)' do
          within('.delete-column') { click_on 'Supprimer la ligne' }
        end

        # the condition table is deleted
        expect(page).to have_no_table
      end

      scenario "adding a second row" do
        open_condition
        click_on 'Ajouter une condition'

        # the condition table has 2 rows
        within '.condition-table tbody' do
          expect(page).to have_selector('tr', count: 2)
        end
      end

      scenario "adding a contradictory row" do
        expect(page).to have_no_selector('.errors-summary')

        open_condition
        click_on 'Ajouter une condition'

        within '.condition-table tbody tr:nth-child(2)' do
          within('.target') { select('age') }
          within('.operator') { select('Inférieur à') }
          within('.value') { fill_in with: 10 }
        end

        expect(page).to have_selector('.errors-summary', text: 'Aucune valeur du champ « age » ne vérifie à la fois « supérieur ou égal à 18 » et « inférieur à 10 ».')

        within '.condition-table tbody tr:nth-child(2)' do
          within('.value') { fill_in with: 65 }
        end

        expect(page).to have_no_selector('.errors-summary')
      end

      scenario "changing target champ to a not managed type" do
        expect(page).to have_no_selector('.type-de-champ-card .fr-message--error')

        open_champ_properties('age')
        select_type_de_champ('Département')
        close_champ_properties

        # the card of the champ that depends on it says so
        within champ_card('nom du parent') do
          expect(page).to have_selector('.fr-message--error')
        end
      end

      scenario "moving a target champ below the condition" do
        expect(page).to have_no_selector('.type-de-champ-card .fr-message--error')

        within champ_card('age') do
          click_on 'Déplacer le champ vers le bas'
        end

        # the now first champ has an error
        within champ_card(at: 1) do
          expect(page).to have_css('.type-de-champ-preview__libelle', text: 'nom du parent')
          expect(page).to have_selector('.fr-message--error')
        end
      end

      scenario "moving the condition champ above the target" do
        expect(page).to have_no_selector('.type-de-champ-card .fr-message--error')

        within champ_card('nom du parent') do
          click_on 'Déplacer le champ vers le haut'
        end

        # the now first champ has an error
        within champ_card(at: 1) do
          expect(page).to have_css('.type-de-champ-preview__libelle', text: 'nom du parent')
          expect(page).to have_selector('.fr-message--error')
        end
      end
    end
  end

  context 'in champ_value mode' do
    let(:target_value) { champ_value(first_tdc.stable_id) }

    include_examples 'condition editor'
  end

  context 'in column_value mode' do
    let(:target_value) { champ_column_value(first_tdc.columns(procedure_id:).first) }

    include_examples 'condition editor'
  end
end
