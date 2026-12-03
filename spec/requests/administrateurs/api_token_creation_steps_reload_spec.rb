# frozen_string_literal: true

# Turbo rewrites the history entry of a posted page into a plain URL, so
# reloading a creation step, or coming back to it, issues a GET.
describe 'reloading an API token creation step', type: :request do
  ['autorisations', 'securite'].each do |step|
    it "sends the #{step} step back to the first step" do
      get "/admin/api_tokens/#{step}"
      expect(response).to have_http_status(:found)
      expect(response).to redirect_to('/admin/api_tokens/nom')
    end
  end

  it 'sends the created token page back to the profile' do
    get '/admin/api_tokens'
    expect(response).to have_http_status(:found)
    expect(response).to redirect_to('/profil?context=administrateur')
  end
end
