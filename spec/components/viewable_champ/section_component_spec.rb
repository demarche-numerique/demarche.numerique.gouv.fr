# frozen_string_literal: true

describe ViewableChamp::SectionComponent, type: :component do
  include Logic

  let(:dossier) { create(:dossier, :with_populated_champs, procedure:) }
  let(:profile) { 'usager' }
  let(:component) { described_class.new(champs: dossier.public_champs, demande_seen_at: nil, profile:) }
  before { render_inline(component).to_html }

  context 'with header sections standing in for the title of a section' do
    let_it_be(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, stable_id: 10, libelle: 'L’association déclare', condition: ds_eq(constant(true), constant(true)) },
        { type: :header_section, level: 1, stable_id: 11, libelle: 'Le représentant légal déclare', condition: ds_eq(constant(true), constant(false)) },
        { type: :text, stable_id: 12, libelle: 'Engagement' },
      ])
    end

    it 'shows them above the champs of the section, as one section' do
      expect(page).to have_selector('.top-bordered', count: 1)
      expect(page).to have_selector('.top-bordered h3:not(.hidden)#champ-10 + h3.hidden#champ-11')
      expect(page).to have_text('Engagement')
    end

    it 'names the title that shows on the button folding the section' do
      expect(page).to have_selector('.top-bordered button .fr-sr-only', text: 'L’association déclare')
    end
  end

  context 'with a header section standing in for a title that shows too' do
    let_it_be(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, stable_id: 10, libelle: 'Pièces pour un mineur', condition: ds_eq(constant(true), constant(true)) },
        { type: :header_section, level: 1, stable_id: 11, libelle: 'Votre identité' },
        { type: :text, stable_id: 12, libelle: 'Nom' },
      ])
    end

    it 'names the title of the section on the button folding it' do
      expect(page).to have_selector('.top-bordered button .fr-sr-only', text: 'Votre identité')
    end
  end

  context 'with a hidden section' do
    let_it_be(:procedure) do
      create(:procedure, public_type_de_champs: [
        { type: :header_section, level: 1, stable_id: 10, libelle: 'Votre véhicule', condition: ds_eq(constant(true), constant(false)) },
        { type: :text, stable_id: 11, libelle: 'Immatriculation', condition: ds_eq(constant(true), constant(false)) },
        { type: :header_section, level: 1, stable_id: 12, libelle: 'Pour finir' },
        { type: :text, stable_id: 13, libelle: 'Commentaire' },
      ])
    end

    it 'leaves nothing of it once nothing it holds shows' do
      expect(page).to have_selector('.top-bordered', count: 1)
      expect(page).to have_no_selector('#champ-10')
      expect(page).to have_selector('button .fr-sr-only', count: 1, text: 'Pour finir')
    end

    context 'holding a champ an instructeur sees once submitted' do
      let(:profile) { 'instructeur' }
      let(:dossier) do
        create(:dossier, :with_populated_champs, procedure:).tap do |dossier|
          allow(dossier.champ('11')).to receive(:submitted_filled?).and_return(true)
        end
      end

      it 'keeps it' do
        expect(page).to have_selector('.top-bordered', count: 2)
        expect(page).to have_text('Immatriculation')
      end
    end
  end
end
