# frozen_string_literal: true

describe Profile::AccountDeletionCardComponent, type: :component do
  let(:user) { create(:user) }
  let(:user_session) { user.open_user_session!('Firefox') }

  before do
    allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(user)
    allow(Current).to receive(:user_session).and_return(user_session)
  end

  subject { render_inline(described_class.new) && page }

  it 'offers to delete the account behind a confirmation' do
    expect(subject).to have_button('Supprimer mon compte')
    expect(subject).to have_selector('dialog#account-deletion-modal', visible: :all)
    expect(subject).to have_button('Confirmer la suppression de mon compte', visible: :all)
  end

  context 'with a dossier under review' do
    before { create(:dossier, :en_instruction, user:) }

    it 'says why, the trash included, and offers nothing' do
      expect(subject).to have_text('dossiers en construction ou en instruction')
      expect(subject).to have_link('corbeille', href: '/corbeille')
      expect(subject).not_to have_button('Supprimer mon compte')
    end
  end

  context 'with a dossier this session cannot open' do
    before { create(:dossier, :accepte, user:, procedure: create(:procedure, :published, france_connect_plus_required: true)) }

    it 'points to FranceConnect+' do
      expect(subject).to have_link('Connectez-vous avec FranceConnect+', href: '/profil/france_connect_plus')
      expect(subject).not_to have_button('Supprimer mon compte')
    end
  end

  context "with a dossier bound to another FranceConnect+ identity than the session's" do
    let(:user_session) do
      france_connect_information = create(:france_connect_information, user:, france_connect_particulier_id: 'another_sub')
      user.open_user_session!('Firefox', login_method: :france_connect_plus, france_connect_information:)
    end

    before { create(:dossier, :accepte, user:, france_connect_plus_sub: 'owner_sub', procedure: create(:procedure, :published, france_connect_plus_required: true)) }

    it 'says so, without a link that would loop through FranceConnect+' do
      expect(subject).to have_text('liés à une autre identité FranceConnect+')
      expect(subject).not_to have_link('Connectez-vous avec FranceConnect+')
    end
  end

  context 'with a role' do
    let(:user) { instructeurs.default.user }

    it 'renders nothing' do
      expect(subject.native.text).to be_blank
    end
  end
end
