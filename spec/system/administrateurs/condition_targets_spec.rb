# frozen_string_literal: true

# In champ_value mode, the list of targets of a condition row reaches the
# browser with its chosen target only, and gets filled in from the list the
# editor renders once (TypesDeChampEditor::ConditionTargetsTemplateComponent).
# Filled in, it must hold what the server would render as a whole.
describe 'As an administrateur, the targets of a condition', js: true do
  include Logic

  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { type: :yes_no, libelle: 'hors section' },
      { type: :header_section, level: 1, libelle: 'Partie 1' },
      { type: :integer_number, libelle: 'age' },
      { type: :header_section, level: 2, libelle: 'Sous-partie' },
      { type: :yes_no, libelle: 'majeur' },
      { type: :header_section, level: 1, libelle: 'Partie sans cible' },
      { type: :text, libelle: 'nom' },
      { type: :header_section, level: 1, libelle: 'Partie 2' },
      {
        type: :repetition, libelle: 'enfants', children: [
          { type: :header_section, level: 1, libelle: 'Partie répétée' },
          { type: :integer_number, libelle: 'age enfant' },
          { type: :yes_no, libelle: 'scolarisé' },
        ],
      },
      { type: :integer_number, libelle: 'dernier' },
    ])
  end

  let(:revision) { procedure.draft_revision }

  def tdc(libelle) = revision.reload.type_de_champs.find { it.libelle == libelle }

  def condition_on(libelle, target) = tdc(libelle).update!(condition: greater_than_eq(champ_value(tdc(target).stable_id), constant(1)))

  def targets_select(libelle) = find_by_id("#{tdc(libelle).stable_id}-targeted_champ-0")

  def browser_options(libelle)
    targets_select(libelle).click
    targets_select(libelle).evaluate_script('Array.from(this.options).map(o => [o.text, o.disabled, o.getAttribute("value") ?? ""])')
  end

  # what the server renders when the list is not filled in by the browser: the
  # flag does so, and the form has no annotation it would add
  def server_options(libelle)
    Flipper.enable(:annotation_condition_champs_public, procedure)
    champ = tdc(libelle)
    html = ApplicationController.render(Conditions::ChampsConditionsComponent.new(tdc: champ, upper_tdcs: champ.condition_source_type_de_champs, procedure: Procedure.find(procedure.id)), layout: false)
    Nokogiri::HTML.fragment(html).css("select##{champ.stable_id}-targeted_champ-0 option").map { [it.text, it.key?('disabled'), it['value'].to_s] }
  ensure
    Flipper.disable(:annotation_condition_champs_public, procedure)
  end

  before do
    condition_on('majeur', 'age')
    condition_on('scolarisé', 'age enfant')
    condition_on('dernier', 'hors section')

    login_as procedure.administrateurs.first.user, scope: :user
    visit champs_admin_procedure_path(procedure)
  end

  scenario 'the browser fills in the same list as the server would render' do
    ['majeur', 'scolarisé', 'dernier'].each do |libelle|
      expect(browser_options(libelle)).to eq(server_options(libelle)), "list of targets of « #{libelle} »"
    end

    # a section without target left out, the repetition not a target
    expect(browser_options('dernier').map(&:first)).to eq(['Sélectionner', 'hors section', 'Partie 1', 'age', 'majeur'])
  end

  scenario 'a list already filled in holds a renamed target under its new name' do
    browser_options('dernier')

    within("##{ActionView::RecordIdentifier.dom_id(tdc('age'), :type_de_champ_editor)}") do
      fill_in 'Libellé du champ', with: 'âge du demandeur', match: :first
    end
    expect(page).to have_content('Formulaire enregistré')
    wait_until { tdc('âge du demandeur').present? }

    wait_until { browser_options('dernier').map(&:first).include?('âge du demandeur') }
    expect(browser_options('dernier')).to eq(server_options('dernier'))
  end
end
