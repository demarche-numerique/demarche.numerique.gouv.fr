# frozen_string_literal: true

describe 'user registration routes', type: :request do
  before { post_user_session(users.usager) }

  it 'serves only the sign up and account update routes' do
    [[:get, '/users/edit'], [:get, '/users/cancel'], [:delete, '/users']].each do |verb, path|
      send(verb, path)

      expect(response).to have_http_status(:not_found), "#{verb.upcase} #{path}"
    end
  end
end
