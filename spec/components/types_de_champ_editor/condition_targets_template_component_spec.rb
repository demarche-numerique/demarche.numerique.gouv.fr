# frozen_string_literal: true

describe TypesDeChampEditor::ConditionTargetsTemplateComponent, type: :component do
  include Logic

  let_it_be(:procedure, refind: true) do
    create(:procedure, public_type_de_champs: [
      { type: :header_section, level: 1, libelle: 'Partie' },
      { type: :yes_no, libelle: 'a', stable_id: 1001 },
      { type: :header_section, level: 2, libelle: 'Sous-partie' },
      # a condition on the value of a champ: champ_value mode
      { type: :text, libelle: 't', condition: ds_eq(champ_value(1001), constant(true)) },
      { type: :repetition, libelle: 'r', children: [{ type: :header_section, level: 1, libelle: 'Partie répétée' }, { type: :yes_no, libelle: 'ra' }] },
    ], private_type_de_champs: [{ type: :yes_no, libelle: 'annotation' }])
  end
  let(:template) { page.find('#condition-targets-template', visible: :all) }
  let(:options) { template.all('option', visible: :all) }

  def stable_id(libelle) = procedure.draft_revision.type_de_champs.find { it.libelle == libelle }.stable_id

  def render_template = render_inline(described_class.new(revision: procedure.draft_revision))

  before { render_template }

  it 'lists the public champs in document order, the repeated ones after their repetition' do
    expect(options.map { it['data-stable-id'].to_i }).to eq(['Partie', 'a', 'Sous-partie', 't', 'r', 'Partie répétée', 'ra'].map { stable_id(it) })
    expect(options.map { it['data-repetition'] }).to eq([nil, nil, nil, nil, nil, stable_id('r').to_s, stable_id('r').to_s])
  end

  it 'gives a value and a label to the champs a condition may cite, a label to the sections at the top of the tree' do
    expect(options.map { [it['value'], it.text(:all), it.disabled?, it['data-section']] }).to eq([
      [nil, 'Partie', true, 'true'],
      [champ_value(stable_id('a')).to_json, 'a', false, nil],
      [nil, '', true, nil],
      [nil, '', true, nil],
      [nil, '', true, nil],
      [nil, 'Partie répétée', true, 'true'],
      [champ_value(stable_id('ra')).to_json, 'ra', false, nil],
    ])
  end

  it 'is hidden, and replaced as a whole by the streams' do
    expect(template['hidden']).to be_present
    expect(template['data-turbo-force']).to eq('server')
  end

  it 'carries a version that changes with what it lists only' do
    version = template['data-condition-targets-libelles-version-value']
    render_template
    expect(page.find('#condition-targets-template', visible: :all)['data-condition-targets-libelles-version-value']).to eq(version)

    procedure.draft_revision.find_and_ensure_exclusive_use(stable_id('a')).update!(libelle: 'a renamed')
    render_template
    expect(page.find('#condition-targets-template', visible: :all)['data-condition-targets-libelles-version-value']).not_to eq(version)
  end

  context 'in column mode, no condition citing the value of a champ' do
    let_it_be(:procedure, refind: true) do
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, libelle: 'Partie' },
        { type: :yes_no, libelle: 'a' },
        { type: :address, libelle: 'adresse' },
        { type: :text, libelle: 't' },
        { type: :repetition, libelle: 'r', children: [{ type: :header_section, level: 1, libelle: 'Partie répétée' }, { type: :integer_number, libelle: 'n' }] },
      ])
    end

    def target(libelle, column_id = "type_de_champ/#{stable_id(libelle)}") = Logic::ChampColumnValue.new(stable_id(libelle), column_id).to_json

    it 'gives each column a condition may cite its own entry, next to the ones of its champ' do
      adresse = "type_de_champ/#{stable_id('adresse')}"

      expect(options.map { [it['data-stable-id'].to_i, it['value'], it.text(:all), it.disabled?, it['data-section'], it['data-repetition']] }).to eq([
        [stable_id('Partie'), nil, 'Partie', true, 'true', nil],
        [stable_id('a'), target('a'), 'a', false, nil, nil],
        [stable_id('adresse'), target('adresse', "#{adresse}-$.department_code"), 'adresse – Département', false, nil, nil],
        [stable_id('adresse'), target('adresse', "#{adresse}-$.region_code"), 'adresse – Région', false, nil, nil],
        [stable_id('t'), nil, '', true, nil, nil],
        [stable_id('r'), nil, '', true, nil, nil],
        [stable_id('Partie répétée'), nil, 'Partie répétée', true, 'true', stable_id('r').to_s],
        [stable_id('n'), target('n'), 'n', false, nil, stable_id('r').to_s],
      ])
    end

    it 'carries a version that changes with the columns' do
      version = template['data-condition-targets-libelles-version-value']

      revision = procedure.draft_revision
      text = revision.find_and_ensure_exclusive_use(stable_id('t'))
      revision.update_type_de_champ(text.becomes_type('integer_number'), type_champ: 'integer_number')
      render_template
      expect(page.find('#condition-targets-template', visible: :all)['data-condition-targets-libelles-version-value']).not_to eq(version)
    end
  end
end
