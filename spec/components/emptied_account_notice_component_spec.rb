# frozen_string_literal: true

RSpec.describe EmptiedAccountNoticeComponent, type: :component do
  let(:user) { administrateurs.default.user }
  let(:shared) { true }

  subject { render_inline(described_class.new(user:)) }

  before { Flipper.enable(:administrateur_pro_connect_migration) }

  it 'shows nothing on an account that did not migrate' do
    expect(subject.to_html).to be_empty
  end

  context 'once the account was transferred' do
    before { ProConnectMigration.create!(user:, source_email: 'ancienne.adresse@exemple.fr', state: :granted, shared:, pro_connect_email: 'camille.dupont@exemple.fr') }

    it 'names the account that has its content, and tells its co-holders how to migrate' do
      expect(subject).to have_text('maintenant sur le compte camille.dupont@exemple.fr')
      expect(subject).to have_text("reconnectez-vous avec l’adresse #{user.email}")
    end

    it 'names the address the first migrant took since' do
      ProConnectMigration.last.update!(target_user: users.usager)

      expect(subject).to have_text("maintenant sur le compte #{users.usager.email}")
    end

    context 'when it was not shared' do
      let(:shared) { false }

      it 'leaves out how to migrate' do
        expect(subject).to have_text('maintenant sur le compte camille.dupont@exemple.fr')
        expect(subject).not_to have_text('reconnectez-vous')
      end
    end
  end
end
