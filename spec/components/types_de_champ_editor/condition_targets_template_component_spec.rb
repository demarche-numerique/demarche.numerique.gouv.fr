# frozen_string_literal: true

describe TypesDeChampEditor::ConditionTargetsTemplateComponent, type: :component do
  include Logic

  let(:procedure) do
    create(:procedure, public_type_de_champs: [
      { type: :header_section, level: 1, libelle: 'Partie' },
      { type: :yes_no, libelle: 'a' },
      { type: :header_section, level: 2, libelle: 'Sous-partie' },
      { type: :text, libelle: 't' },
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
    version = template['data-version']
    render_template
    expect(page.find('#condition-targets-template', visible: :all)['data-version']).to eq(version)

    procedure.draft_revision.find_and_ensure_exclusive_use(stable_id('a')).update!(libelle: 'a renamed')
    render_template
    expect(page.find('#condition-targets-template', visible: :all)['data-version']).not_to eq(version)
  end
end
