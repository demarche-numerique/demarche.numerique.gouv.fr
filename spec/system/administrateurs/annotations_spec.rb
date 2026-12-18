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
    add_champ('Titre de section', to: "Ajouter\u00a0une\u00a0annotation")
    wait_until { procedure.reload.active_revision.private_type_de_champs.first&.header_section? }

    section = procedure.active_revision.private_type_de_champs.first
    within("##{dom_id(section, :type_de_champ_add_button)}") { add_champ(to: "Ajouter\u00a0une\u00a0annotation") }

    expect(page).to have_css("##{dom_id(section, :children)} .type-de-champ-card", count: 1)
    expect(page).to have_css("##{dom_id(section, :type_de_champ_add_button)}", visible: :hidden)
    wait_until { procedure.reload.active_revision.private_type_de_champs.map { [it.type_champ, it.children.map(&:libelle)] } == [['header_section', ['Nouvelle annotation']]] }

    # check summary
    expect(page).to have_link(section.libelle)
  end
end
