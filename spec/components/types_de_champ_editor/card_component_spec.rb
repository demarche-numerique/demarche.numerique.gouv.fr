# frozen_string_literal: true

describe TypesDeChampEditor::CardComponent, type: :component do
  include Logic

  let(:procedure) { create(:procedure, public_type_de_champs:) }
  let(:public_type_de_champs) { [{ type: :text, libelle: 'Votre nom', mandatory: true }] }
  let(:draft) { procedure.draft_revision }
  let(:type_de_champ) { draft.public_root_type_de_champs.first }
  let(:options) { {} }

  subject(:card) { render_inline(described_class.new(type_de_champ:, **options)) }

  it 'says what the type de champ is, and previews it' do
    expect(card).to have_css("#editor_error_type_de_champ_#{type_de_champ.stable_id}.type-de-champ-card")
    expect(card).to have_css('.type-de-champ-card__type', text: 'Texte court')
    expect(card).to have_css('.type-de-champ-preview__libelle', text: 'Votre nom')
    expect(card).to have_no_css('.fr-badge')
    expect(card).to have_no_css('form[action$="/types_de_champ/' + type_de_champ.stable_id.to_s + '"] input[name="type_de_champ[libelle]"]')
  end

  it 'moves, removes and opens the properties of the type de champ' do
    expect(card).to have_css('.type-de-champ-card__position', text: '1')
    expect(card).to have_button('Déplacer le champ vers le haut')
    expect(card).to have_button('Déplacer le champ vers le bas')
    expect(card).to have_css("select[aria-label='Déplacer le champ à une autre position']")
    expect(card).to have_button('Supprimer')
    expect(card).to have_css("button[aria-controls='type-de-champ-drawer'][data-type-de-champ-drawer-url-param$='/types_de_champ/#{type_de_champ.stable_id}/edit']", text: /Propriétés\s+du champ «\u00a0Votre nom\u00a0»/)
  end

  context 'with a header section' do
    let(:public_type_de_champs) { [{ type: :header_section, libelle: 'Identité' }] }

    it { expect(card).to have_css('.type-de-champ-card__type', text: 'Titre de section (niveau 1)') }
  end

  context 'with a condition' do
    let(:public_type_de_champs) { [{ type: :yes_no, libelle: 'Majeur ?' }, { type: :text, libelle: 'Votre nom' }] }
    let(:type_de_champ) { draft.public_root_type_de_champs.second }

    before do
      source = draft.public_root_type_de_champs.first
      type_de_champ.update!(condition: ds_eq(champ_value(source.stable_id), constant(true)))
    end

    it { expect(card).to have_css('.fr-badge', text: 'Logique conditionnelle') }
  end

  context 'when the routing reads the type de champ' do
    before { allow_any_instance_of(Procedure).to receive(:stable_ids_used_by_routing_rules).and_return([type_de_champ.stable_id]) }

    it 'says so, links to the routing and keeps the type de champ' do
      expect(card).to have_css('.fr-badge', text: 'Routage')
      expect(card).to have_css('.fr-message--warning', text: 'Utilisé pour le routage : ce champ ne peut être ni supprimé ni changé de type.')
      expect(card).to have_link('le routage', href: Rails.application.routes.url_helpers.admin_procedure_groupe_instructeurs_path(procedure, anchor: 'routing-rules'))
      expect(card).to have_no_button('Supprimer')
    end
  end

  context 'when the eligibility rules read the type de champ' do
    before { allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(true) }

    it 'says so' do
      expect(card).to have_css('.fr-badge', text: 'Inéligibilité')
      expect(card).to have_css('.fr-message--warning', text: 'l’éligibilité des dossiers')
    end
  end

  context 'with a date held between bounds' do
    let(:public_type_de_champs) { [{ type: :date, libelle: 'Début des travaux', range_date: '1', start_date:, end_date: '2027-12-31' }] }
    let(:start_date) { '2027-01-01' }

    it 'tells them' do
      expect(card).to have_text('entre le 01/01/2027 et le 31/12/2027')
    end

    context 'when one cannot be read' do
      let(:start_date) { '2027-13-45' }

      it 'tells the other one' do
        expect(card).to have_text('31/12/2027')
        expect(card).to have_no_text('2027-13-45')
      end
    end
  end

  context 'when the url of a reference dataset reads the type de champ' do
    let(:public_type_de_champs) do
      [
        { type: :drop_down_list, stable_id: 2, libelle: 'Votre ville', options: ['Paris', 'Lyon'] },
        { type: :referentiel, stable_id: 3, referentiel: create(:api_referentiel, :exact_match, mentioned_stable_id: 2) },
      ]
    end
    let(:type_de_champ) { procedure.draft_revision.type_de_champ(2) }

    it 'says so, links to the reference dataset and keeps the type de champ' do
      expect(card).to have_css('.fr-message--warning', text: 'Utilisé par un référentiel avancé : ce champ ne peut être ni supprimé ni changé de type.')
      expect(card).to have_link('un référentiel avancé', href: Rails.application.routes.url_helpers.edit_admin_procedure_referentiel_path(procedure, 3))
      expect(card).to have_no_button('Supprimer')
    end

    context 'and the eligibility rules too' do
      before { allow_any_instance_of(TypeDeChamp).to receive(:used_by_ineligibilite_rules?).and_return(true) }

      it 'gives the same reason as the menu of the types' do
        expect(card).to have_link('un référentiel avancé')
        expect(card).to have_no_css('.fr-message--warning', text: 'l’éligibilité des dossiers')
      end
    end
  end

  context 'when a reference dataset prefills the type de champ' do
    let(:public_type_de_champs) do
      [
        {
          type: :referentiel,
          stable_id: 1,
          referentiel: create(:api_referentiel, :exact_match, :with_exact_match_response),
          referentiel_mapping: { '$.jsonpath' => { 'prefill' => '1', 'type' => 'drop_down_list', 'prefill_stable_id' => 2 } },
        },
        { type: :drop_down_list, stable_id: 2, libelle: 'Votre ville', options: ['Paris', 'Lyon'] },
      ]
    end
    let(:type_de_champ) { procedure.draft_revision.type_de_champ(2) }

    it { expect(card).to have_css('.fr-message--info', text: 'Champ prérempli (référentiel)') }
  end

  describe 'what the options ask' do
    context 'with a decimal number within limits' do
      let(:public_type_de_champs) { [{ type: :decimal_number, positive_number: '1', range_number: '1', min_number: '1', max_number: '2' }] }

      it 'spells them as the usager reads them' do
        expect(card.css('.fr-message--info').map { it.text.strip }).to eq([
          'Ce nombre peut comprendre des chiffres après la virgule (décimal)',
          'Ce nombre doit être positif.',
          'Ce nombre doit être compris entre 1 et 2.',
        ])
      end
    end

    context 'with a limited repetition' do
      let(:public_type_de_champs) { [{ type: :repetition, libelle: 'Enfants', limit_repetitions: '1', min_repetitions: '1', max_repetitions: '3', children: [{ type: :text, libelle: 'Prénom' }] }] }

      it 'spells the limits, and holds the cards of its types de champ' do
        expect(card).to have_css('.fr-message--info', text: 'L’usager doit ajouter entre 1 et 3 éléments')
        expect(card).to have_css('.type-de-champ-card__children .type-de-champ-card', text: 'Prénom')
      end

      it 'folds them, counted' do
        content_id = "children_type_de_champ_#{type_de_champ.stable_id}"

        expect(card).to have_css("##{content_id}[data-expand-target='content'] .type-de-champ-card", text: 'Prénom')
        expect(card).to have_css("button[aria-expanded='true'][aria-controls='#{content_id}']", text: /Contenu du bloc\s+«\u00a0Enfants\u00a0»/)
        expect(card).to have_css('.type-de-champ-card__count', text: '1 champ')
      end
    end

    context 'with an empty repetition' do
      let(:public_type_de_champs) { [{ type: :repetition, libelle: 'Enfants', children: [] }] }

      it { expect(card).to have_css('.type-de-champ-card__count', text: 'Aucun champ') }
    end

    context 'with a carte offering layers' do
      let(:public_type_de_champs) { [{ type: :carte, editable_options: { znieff: '1', cadastres: '1' } }] }

      it { expect(card).to have_css('.fr-message--info', exact_text: 'Couches proposées : ZNIEFF et Cadastres') }
    end

    context 'with a type FranceConnect fills' do
      let(:public_type_de_champs) { [{ type: :ars }] }

      it { expect(card).to have_css('.fr-message--info', text: 'allocation de rentrée scolaire (ARS)') }
    end

    context 'with a communes' do
      let(:public_type_de_champs) { [{ type: :communes }] }

      it 'warns, and explains in the modal of the page' do
        expect(card).to have_css('.fr-message--warning', text: 'Ne pas utiliser ce champ pour les communes de naissance.')
        expect(card).to have_css("button[aria-controls='api-champ-columns-modal'][src$='/api_champ_columns?stable_id=#{type_de_champ.stable_id}']", text: 'Liste des informations remontées')
        expect(card).to have_css("button[aria-controls='api-champ-columns-modal'][src$='/commune_info?stable_id=#{type_de_champ.stable_id}']", text: 'Comment fonctionne ce champ ?')
      end
    end
  end

  describe 'what stands against the type de champ' do
    let(:options) { { editor_errors: { type_de_champ.stable_id => ['doit être rempli'], 0 => ['autre champ'] } } }

    context 'with a reference dataset still to configure' do
      let(:public_type_de_champs) { [{ type: :referentiel, libelle: 'Votre ville' }] }
      let(:options) { { editor_errors: { type_de_champ.stable_id => ['n’est pas configuré'] } } }

      it 'says it once, as the error it is' do
        expect(card).to have_css('.fr-message--error', text: 'n’est pas configuré')
        expect(card).to have_no_css('.fr-message--warning')
      end
    end

    it 'shows in the card, where streams show it again' do
      expect(card.css("#editor_errors_type_de_champ_#{type_de_champ.stable_id} .fr-message--error").map { it.text.strip }).to eq(['doit être rempli'])
    end
  end
end
