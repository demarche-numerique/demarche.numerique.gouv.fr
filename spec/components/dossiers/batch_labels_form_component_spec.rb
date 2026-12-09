# frozen_string_literal: true

RSpec.describe Dossiers::BatchLabelsFormComponent, type: :component do
  let(:instructeur) { instructeurs.default }
  let(:procedure) { procedures.individual }
  let(:d1) { dossiers.en_construction }
  let(:d2) { dossiers.en_instruction }
  let!(:urgent) { create(:label, procedure:, name: 'Urgent', color: 'brown_cafe_creme') }
  let!(:relancer) { create(:label, procedure:, name: 'Relancer', color: 'green_bourgeon') }
  let!(:signer) { create(:label, procedure:, name: 'À signer', color: 'blue_ecume') }
  let(:dossier_ids) { [d1.id, d2.id] }
  let(:selection) { BatchLabelSelection.new(instructeur:, procedure:, dossier_ids:) }

  before do
    d1.add_label(urgent)
    d1.add_label(relancer)
    d2.add_label(urgent)
  end

  subject(:page) { render_inline(described_class.new(procedure:, selection:, dossier_ids:)) }

  it 'renders the menu content for the selection' do
    expect(page).to have_css('legend', text: 'Ajouter un label sur les 2 dossiers sélectionnés')
    expect(page).to have_checked_field('Urgent')
    expect(page).to have_unchecked_field('À signer')
    expect(page).to have_css("input[type=checkbox][data-mixed='true'][value='#{relancer.id}']")
    expect(page).to have_css("input[type=hidden][name='batch_operation[untouched_label_ids][]'][value='#{relancer.id}']", visible: :all, count: 1)
    expect(page).to have_css("input[type=hidden][name='batch_operation[shown_label_ids][]']", visible: :all, count: procedure.labels.count)
    expect(page).to have_css("input[name='batch_operation[dossier_ids][]'][value='#{d1.id},#{d2.id}']", visible: :all)
    expect(page).to have_button('Valider', disabled: true)
    expect(page).to have_button('Annuler')
    expect(page).to have_link('administrateurs de la démarche')
    expect(page).to have_css("[form='batch-labels-form']", visible: :all, minimum: 5)
  end

  it 'wires the checkboxes and buttons to the controllers' do
    expect(page).to have_css("input[type=checkbox][data-batch-labels-target='checkbox'][data-action='change->batch-labels#touch']", count: procedure.labels.count)
    expect(page).to have_css("input[data-batch-labels-untouched]", visible: :all, count: 1)
    expect(page).to have_css("button[type=button][data-action='menu-button#close']", text: 'Annuler')
    expect(page).to have_css("button[type=submit][data-batch-labels-target='submit']", text: 'Valider')
    expect(page).not_to have_css('form')
  end

  context 'with a single dossier' do
    let(:dossier_ids) { [d1.id] }

    it 'uses the singular title' do
      expect(page).to have_css('legend', text: 'Ajouter un label sur le dossier sélectionné')
    end
  end

  it 'renders in English' do
    I18n.with_locale(:en) do
      expect(page).to have_css('legend', text: 'Add a label to the 2 selected applications')
      expect(page).to have_button('Confirm', disabled: true)
      expect(page).to have_button('Cancel')
      expect(page).to have_link('procedure administrators')
    end
  end
end
