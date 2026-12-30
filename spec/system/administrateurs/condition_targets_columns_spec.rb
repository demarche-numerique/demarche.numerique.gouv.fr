# frozen_string_literal: true

# In column mode, as in champ_value mode, the list of targets of a condition
# row reaches the browser with its chosen target only, and gets filled in from
# the list the editor renders once, one entry per column a condition may cite
# (TypesDeChampEditor::ConditionTargetsTemplateComponent). Filled in, it must
# hold what the server would render as a whole.
describe 'As an administrateur, the targets of a condition in column mode', js: true do
  include Logic

  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { type: :drop_down_list, libelle: 'situation', options: ['seul', 'en couple'] },
      { type: :yes_no, libelle: 'représentant' },
      { type: :header_section, level: 1, libelle: 'Partie' },
      { type: :address, libelle: 'adresse' },
      { type: :text, libelle: 'nom' },
      {
        type: :repetition, libelle: 'enfants', children: [
          { type: :integer_number, libelle: 'age enfant' },
          { type: :yes_no, libelle: 'scolarisé' },
        ],
      },
      { type: :integer_number, libelle: 'dernier' },
    ])
  end

  let(:revision) { procedure.draft_revision }

  def tdc(libelle) = revision.reload.type_de_champs.find { it.libelle == libelle }

  # the column of a champ labelled as the champ, or the one labelled so
  def column(libelle, label = libelle) = tdc(libelle).columns(procedure_id: procedure.id).find { it.label == label }

  def condition_on(libelle, target, value) = tdc(libelle).update!(condition: ds_eq(champ_column_value(target), constant(value)))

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
    condition_on('représentant', column('situation'), 'seul')
    condition_on('nom', column('représentant'), true)
    condition_on('scolarisé', column('age enfant'), 1)
    condition_on('dernier', column('adresse', 'adresse – Région'), '53')

    login_as procedure.administrateurs.first.user, scope: :user
    visit champs_admin_procedure_path(procedure)
  end

  scenario 'the browser fills in the same list as the server would render' do
    expect(Procedure.find(procedure.id).champ_value_in_condition?).to be(false)

    ['représentant', 'nom', 'scolarisé', 'dernier'].each do |libelle|
      expect(targets_select(libelle)['data-controller']).to eq('condition-targets-template')
      expect(browser_options(libelle)).to eq(server_options(libelle)), "list of targets of « #{libelle} »"
    end

    expect(browser_options('dernier').map(&:first)).to eq(['Sélectionner', 'situation', 'représentant', 'Partie', 'adresse – Département', 'adresse – Région'])
  end

  # The arrow renders the champ moved and the one it passed only: the lists of
  # the cards below follow the new order as they get used.
  scenario 'a list already filled in follows a champ moved down by its arrow' do
    browser_options('dernier')

    within("##{ActionView::RecordIdentifier.dom_id(tdc('situation'), :type_de_champ_editor)}") do
      click_on 'Déplacer le champ vers le bas'
    end
    wait_until { revision.reload.public_root_type_de_champs.first.libelle == 'représentant' }

    wait_until { browser_options('dernier') == server_options('dernier') }
    expect(browser_options('dernier').map(&:first).first(3)).to eq(['Sélectionner', 'représentant', 'situation'])
  end

  # The streams render again the cards citing the champ only: the list of
  # « dernier », which cites none of them, fills itself in again as it is used.
  scenario 'a list already filled in offers the columns of the champs created and removed since' do
    card = -> (type_de_champ) { find_by_id(ActionView::RecordIdentifier.dom_id(type_de_champ, :type_de_champ_editor)) }
    browser_options('dernier')

    within(card.(tdc('nom'))) { within(find('.type-de-champ-add-button.root')) { add_champ } }
    wait_until { revision.reload.type_de_champs.count == 10 }
    created = revision.type_de_champs.max_by(&:id)
    select_type_de_champ('Nombre', from: ActionView::RecordIdentifier.dom_id(created, :type_champ))
    wait_until { TypeDeChamp.find(created.id).integer_number? }
    wait_until { browser_options('dernier') == server_options('dernier') }
    expect(browser_options('dernier').map(&:last)).to include(Logic::ChampColumnValue.new(created.stable_id, "type_de_champ/#{created.stable_id}").to_json)

    within(card.(tdc('représentant'))) { accept_alert { click_on 'Supprimer' } }
    wait_until { tdc('représentant').nil? }
    wait_until { browser_options('dernier') == server_options('dernier') }
    expect(browser_options('dernier').map(&:first)).not_to include('représentant')
  end
end
