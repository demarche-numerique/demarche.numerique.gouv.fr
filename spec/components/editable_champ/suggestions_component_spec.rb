# frozen_string_literal: true

describe EditableChamp::SuggestionsComponent, type: :component do
  before_all do
    seed "cases/champ_suggestions"
    enable_flag
    dossiers.suggestions_brouillon.build_champ_suggestions!
  end

  let(:dossier) { dossiers.suggestions_brouillon }
  let(:user) { dossier.user }
  let(:champ) { dossier.public_flat_champs.find { it.type_de_champ.libelle == 'Prénom' } }

  before do
    enable_flag
    allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(user)
  end

  def enable_flag = enable_champ_matching(procedures.suggestions_source, procedures.suggestions_target)

  subject(:rendered) { render_inline(described_class.new(champ:)) }

  context 'when the dossier is an owner draft with suggestions' do
    it 'renders the titled group with one owned button per suggestion' do
      expect(rendered).to have_css('[role="group"][aria-labelledby]')
      expect(rendered).to have_css('p.fr-text--bold', text: 'Utiliser les données de mes autres dossiers')
      expect(rendered).to have_css('p .fr-sr-only', text: 'pour remplir ce champ')

      suggestion = dossier.champ_suggestions_for(champ.type_de_champ).first
      path = "/dossiers/#{dossier.id}/champs/#{champ.public_id}/suggestions/#{suggestion.id}"
      expect(rendered).to have_css("li button[formaction='#{path}'][form][title='Marlène']", text: 'Marlène')
    end

    it 'stays displayed when the champ already has a value' do
      champ.update!(value: 'Autre')

      expect(rendered).to have_css('button', text: 'Marlène')
    end

    it 'renders in English' do
      I18n.with_locale(:en) do
        expect(rendered).to have_text('Use data from my other applications')
      end
    end
  end

  context 'when the user is not the owner' do
    let(:user) { users.instructeur }

    it { expect(rendered.to_html).to be_blank }
  end

  context 'when the flag is off for the procedure' do
    before { Flipper.disable(:champ_matching, ProcedureFlipperActor.new(procedures.suggestions_target.id)) }

    it { expect(rendered.to_html).to be_blank }
  end

  context 'when the dossier is for a third party' do
    before { dossier.update_column(:for_tiers, true) }

    it { expect(rendered.to_html).to be_blank }
  end

  context 'when the dossier is no longer a draft' do
    before { dossier.update_column(:state, Dossier.states.fetch(:en_construction)) }

    it { expect(rendered.to_html).to be_blank }
  end

  context 'when the champ has no suggestion' do
    before { allow(dossier).to receive(:champ_suggestions_for).and_return([]) }

    it { expect(rendered.to_html).to be_blank }
  end
end
