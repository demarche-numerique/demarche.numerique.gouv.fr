# frozen_string_literal: true

describe Manager::ProConnectMigrationsController, type: :controller do
  render_views

  let(:account) { administrateurs.default.user }
  let!(:origin) do
    ProConnectMigration.create!(
      user: account, source_email: account.email, pro_connect_email: users.usager.email,
      state: :granted, target_user: users.usager, shared: true, code_digest: 'empreinte-du-code'
    )
  end

  before { sign_in create(:super_admin) }

  describe '#index' do
    it 'finds a migration by its old address, and only that one' do
      other = ProConnectMigration.create!(user: users.usager, source_email: 'accueil@ailleurs.fr')

      get :index, params: { search: account.email }

      expect(response.body).to include(manager_pro_connect_migration_path(origin))
      expect(response.body).not_to include(manager_pro_connect_migration_path(other))
    end
  end

  describe '#show' do
    it 'shows the old address without the code digest' do
      get :show, params: { id: origin.id }

      expect(response.body).to include(account.email, 'ouvert aux co-titulaires')
      expect(response.body).not_to include('empreinte-du-code')
      expect(response.body).not_to include('a repris l’ancienne adresse')
    end

    it 'links the migration of a co-holder to the one of the holder' do
      granted = ProConnectMigration.create!(user: account, source_email: account.email, parent: origin, state: :granted, target_user: users.instructeur)

      get :show, params: { id: granted.id }

      expect(response.body).to include(manager_pro_connect_migration_path(origin))
      expect(response.body).not_to include('ouvert aux co-titulaires')
    end

    it 'names the account that took the old address of a renamed one' do
      renamed = ProConnectMigration.create!(user: account, source_email: 'contact@exemple.fr', state: :renamed, target_user: account, shared: false)
      taker = create(:user, email: 'contact@exemple.fr')

      get :show, params: { id: renamed.id }

      expect(response.body).to include(manager_user_path(taker), 'a repris l’ancienne adresse', 'fermé aux co-titulaires')
    end
  end
end
