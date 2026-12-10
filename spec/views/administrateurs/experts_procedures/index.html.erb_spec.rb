# frozen_string_literal: true

describe 'administrateurs/experts_procedures/index', type: :view do
  let(:procedure) { procedures.individual }
  let(:experts_procedure) { [experts_procedures.default, experts_procedures.second] }

  before do
    controller.request.path_parameters[:procedure_id] = procedure.id
    assign(:procedure, procedure)
    assign(:experts_procedure, experts_procedure)
    allow(view).to receive(:current_administrateur).and_return(administrateurs.default)
  end

  subject { render }

  it 'renders the page header and the settings toggles' do
    subject

    expect(rendered).to have_css('h1', text: 'Avis externes')
    expect(rendered).to have_text('Pendant l’instruction d’un dossier, les instructeurs peuvent demander leur avis à un ou plusieurs experts.', normalize_ws: true)
    expect(rendered).to have_link('Comment gérer les avis externes', href: DOC_AVIS_EXPERTS_URL)
    expect(rendered).to have_text('Autoriser les instructeurs à solliciter des experts')
  end

  context 'when expert review is allowed' do
    before { procedure.update!(allow_expert_review: true) }

    it 'renders the messaging and predefined list toggles' do
      subject

      expect(rendered).to have_text('Autoriser les experts à accéder à la messagerie usager')
      expect(rendered).to have_text('Gérer les experts de la démarche avec une liste prédéfinie')
    end
  end

  context 'when the experts_require_administrateur_invitation is false' do
    before { procedure.update!(experts_require_administrateur_invitation: false) }

    it 'lists the experts without the invitation form nor the admin columns' do
      subject

      expect(rendered).not_to have_text('Entrez les adresses électroniques des experts que vous souhaitez ajouter à la liste prédéfinie', normalize_ws: true)
      expect(rendered).to have_css('th', text: 'Liste des experts')
      expect(rendered).to have_css('th', text: 'Nombre d’avis')
      expect(rendered).not_to have_css('th', text: 'Notifier des décisions sur les dossiers')
      expect(rendered).not_to have_css('th', text: 'Action')
      expect(rendered).to have_css('tbody tr', count: 2)
      expect(rendered).to have_css('td', text: 'expert@exemple.fr')
      expect(rendered).not_to have_button('Retirer')
    end
  end

  context 'when the experts_require_administrateur_invitation is true' do
    before { procedure.update!(experts_require_administrateur_invitation: true) }

    it 'renders the invitation form and the admin columns' do
      subject

      expect(rendered).to have_text('Entrez les adresses électroniques des experts que vous souhaitez ajouter à la liste prédéfinie', normalize_ws: true)
      expect(rendered).to have_button('Ajouter à la liste', disabled: true)
      expect(rendered).to have_css('th', text: 'Notifier des décisions sur les dossiers')
      expect(rendered).to have_css('th', text: 'Action')
      expect(rendered).to have_css('tbody input[type=checkbox]', count: 2)
      expect(rendered).to have_button('Retirer', count: 2)
      expect(rendered).to have_css("[data-turbo-confirm*='expert@exemple.fr'][data-turbo-confirm$='ne pourront plus lui demander d’avis.']")
    end
  end

  context 'when no expert has been invited' do
    let(:experts_procedure) { [] }

    it 'renders the empty state' do
      subject

      expect(rendered).not_to have_css('table')
      expect(rendered).to have_css('h2', text: 'Aucun expert sollicité pour le moment.')
      expect(rendered).to have_text('Les instructeurs de cette démarche n’ont pas encore fait appel aux experts.', normalize_ws: true)
    end
  end
end
