require 'rails_helper'

RSpec.describe "Altcha", type: :request do
  before { allow(Altcha).to receive(:hmac_key).and_return('test-hmac-key') }

  describe "GET /altcha" do
    it 'issues a challenge with the same proof-of-work cost as before (30k-45k hashes)' do
      get '/altcha'

      expect(response).to have_http_status(:ok)
      challenge = JSON.parse(response.body)
      expect(challenge['maxnumber']).to eq(45_000)

      number = (0..challenge['maxnumber']).find do |n|
        Digest::SHA256.hexdigest("#{challenge['salt']}#{n}") == challenge['challenge']
      end

      expect(number).to be_between(30_000, 45_000)
    end
  end
end
