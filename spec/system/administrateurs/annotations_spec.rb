# frozen_string_literal: true

describe 'As an administrateur I can edit annotation', js: true do
  include ActionView::RecordIdentifier
  let(:administrateur) { procedure.administrateurs.first }
  let(:procedure) { create(:procedure) }

  before do
    login_as administrateur.user, scope: :user
    visit annotations_admin_procedure_path(procedure)
  end

  scenario 'a header section holds the annotations added in it, and the summary links to it' do
    click_on 'Ajouter une annotation'

    open_champ_properties
    select_type_de_champ('Titre de section')
    wait_until { procedure.reload.active_revision.private_type_de_champs.first&.header_section? }
    close_champ_properties

    section = procedure.active_revision.private_type_de_champs.first
    within("##{dom_id(section, :type_de_champ_add_button)}") { click_on 'Ajouter une annotation' }

    expect(page).to have_css("##{dom_id(section, :children)} .type-de-champ-card", count: 1)
    expect(page).to have_css("##{dom_id(section, :type_de_champ_add_button)}", visible: :hidden)
    wait_until { procedure.reload.active_revision.private_type_de_champs.map { [it.type_champ, it.children.map(&:libelle)] } == [['header_section', ['Nouvelle annotation']]] }

    # check summary
    expect(page).to have_link(section.libelle)
  end
end
