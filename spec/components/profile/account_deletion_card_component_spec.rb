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
    expect(subject).not_to have_text(:all, 'brouillon')
    expect(subject).not_to have_text(:all, 'dossier')
  end

  context 'with guests on a dossier' do
    let(:dossier) { create(:dossier, :accepte, user:) }

    before { create(:invite, dossier:) }

    it 'says that a guest loses their access' do
      expect(subject).to have_text(:all, 'La personne invitée sur vos dossiers perdra aussi son accès.')
    end

    it 'counts a guest of several dossiers once' do
      create(:invite, dossier: create(:dossier, user:))
      expect(subject).to have_text(:all, 'La personne invitée sur vos dossiers perdra aussi son accès.')
    end

    it 'ignores a dossier in the trash, already closed to its guests' do
      dossier.update!(hidden_by_user_at: 1.day.ago)
      expect(subject).not_to have_text(:all, 'invitée')
    end
  end

  context 'with a brouillon, a submitted dossier in the trash and decided dossiers' do
    before do
      create(:dossier, user:)
      create(:dossier, :en_construction, user:, hidden_by_user_at: 1.day.ago)
      create_list(:dossier, 2, :accepte, user:)
    end

    it 'says what becomes of them' do
      expect(subject).to have_text(:all, 'Votre brouillon sera supprimé.')
      expect(subject).to have_text(:all, 'Le dossier déposé qui est dans votre corbeille sera supprimé.')
      expect(subject).to have_text(:all, 'Vos dossiers traités restent conservés par l’administration')
    end
  end

  context 'with a dossier under review' do
    before { create(:dossier, :en_instruction, user:) }

    it 'says why and offers nothing' do
      expect(subject).to have_text('dossiers déposés ou en instruction')
      expect(subject).to have_link('la liste de vos dossiers', href: '/dossiers')
      expect(subject).not_to have_button('Supprimer mon compte')
    end
  end

  context 'with a transfer of its dossiers waiting to be accepted' do
    before { create(:dossier_transfer, dossiers: [create(:dossier, :accepte, user:)]) }

    it 'points to the dossiers list, where the transfer can be cancelled' do
      expect(subject).to have_link('la liste de vos dossiers', href: '/dossiers')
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
