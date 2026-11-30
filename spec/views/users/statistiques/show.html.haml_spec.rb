# frozen_string_literal: true

describe 'users/statistiques/show', type: :view do
  let(:procedure) { create(:procedure) }

  before do
    assign(:procedure, procedure)
  end

  subject { render }

  it "display stats" do
    expect(subject).to have_text("Répartition par semaine")
    expect(subject).to have_text("Avancée des dossiers")
    expect(subject).to have_text("Taux d’acceptation")
    expect(subject).to have_text(procedure.libelle)
  end

  it 'titles the callouts with h2 under the page h1' do
    expect(subject).to have_selector('h1', text: procedure.libelle)
    expect(subject).to have_selector('h2.fr-callout__title', minimum: 4)
    expect(subject).not_to have_selector('h3')
  end

  it 'does not show the user indication mention' do
    expect(subject).not_to have_text("indiqué aux usagers")
  end

  context 'with dossiers terminés in the last weeks' do
    before do
      assign(:termines_by_week, [
        { name: 'accepte', data: { '06 avr.' => 0, '13 avr.' => 2, '20 avr.' => 0 } },
        { name: 'refuse', data: { '06 avr.' => 0, '13 avr.' => 0, '20 avr.' => 1 } },
      ])
    end

    it 'names, colours and layers each weekly series after its state' do
      render
      expect(view.content_for(:charts_js)).to include('"name":"Refusé"')
      expect(view.content_for(:charts_js)).to include('"color":"var(--background-flat-error)"')
      expect(view.content_for(:charts_js)).to include('"color":"var(--background-flat-success)","zIndex":2')
    end

    it 'starts the weekly chart at the first week with a decision' do
      render
      expect(view.content_for(:charts_js)).to include('"data":[["13 avr.",2],["20 avr.",0]]')
      expect(view.content_for(:charts_js)).to include('"data":[["13 avr.",0],["20 avr.",1]]')
    end
  end

  context 'without any decision in the window' do
    before { assign(:termines_by_week, []) }

    it 'still renders the page' do
      expect(subject).to have_text("Répartition par semaine")
    end
  end

  context 'when the only decision is in the current week' do
    before { assign(:termines_by_week, [{ name: 'accepte', data: { '06 avr.' => 0, '13 avr.' => 0, '20 avr.' => 1 } }]) }

    it 'keeps the week before, a line needing two points' do
      render
      expect(view.content_for(:charts_js)).to include('"data":[["13 avr.",0],["20 avr.",1]]')
    end
  end
end
