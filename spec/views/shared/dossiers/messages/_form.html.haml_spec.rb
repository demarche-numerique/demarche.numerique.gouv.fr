# frozen_string_literal: true

describe 'shared/dossiers/messages/_form', type: :view do
  let(:dossier) { dossiers.en_construction }
  let(:commentaire) { Commentaire.new }

  subject(:rendered_form) do
    render partial: 'shared/dossiers/messages/form', locals: { commentaire:, form_url: '/commentaires', dossier:, connected_user: dossier.user }
    rendered
  end

  before do
    allow(view).to receive(:instructeur_signed_in?).and_return(false)
    allow(view).to receive(:administrateur_signed_in?).and_return(false)
    allow(view).to receive(:expert_signed_in?).and_return(false)
  end

  it 'ne marque ni le message ni la pièce jointe comme obligatoires' do
    form = Nokogiri::HTML.fragment(rendered_form)
    expect(form.at_css('label[for="commentaire_body"]').text.strip).to eq('Votre message')
    expect(form.css('[required]')).to be_empty
  end

  it 'conserve le message obligatoire pour les groupes gestionnaires sans pièce jointe' do
    allow(view).to receive(:current_user).and_return(users.usager)
    render partial: 'shared/dossiers/messages/form', locals: { commentaire: CommentaireGroupeGestionnaire.new, form_url: '/commentaires' }

    expect(rendered).to include('Votre message (obligatoire)')
    expect(rendered).to have_css('textarea[required]')
  end

  it 'annonce la taille maximale par fichier et la possibilité d’en joindre plusieurs' do
    expect(rendered_form).to include('Taille maximale par fichier : 200 Mo. Plusieurs fichiers possibles')
  end

  it 'expose la limite de taille au contrôle côté client' do
    expect(rendered_form).to include('data-max-file-size="209715200"')
  end

  context 'quand la pièce jointe est en erreur' do
    before { commentaire.errors.add(:piece_jointe, :file_size_not_less_than, max: '200 Mo') }

    it 'affiche le message d’erreur' do
      expect(rendered_form).to include('La taille maximale du fichier autorisée est de 200 Mo.')
    end

    it 'marque le groupe de champ en erreur' do
      expect(rendered_form).to include('fr-input-group--error')
    end
  end

  context 'quand le message est vide' do
    before { commentaire.errors.add(:body, :blank) }

    it 'relie le champ à son erreur et le signale invalide' do
      textarea = Nokogiri::HTML.fragment(rendered_form).at_css('textarea#commentaire_body')
      expect(textarea['aria-describedby']).to eq('commentaire-body-error')
      expect(textarea['aria-invalid']).to eq('true')
    end
  end

  it 'ne signale pas le champ invalide sans erreur' do
    expect(Nokogiri::HTML.fragment(rendered_form).at_css('textarea#commentaire_body')['aria-invalid']).to be_nil
  end
end
