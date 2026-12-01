require 'rails_helper'

RSpec.describe AltchaSolution, type: :model do
  before { allow(Altcha).to receive(:hmac_key).and_return('test-hmac-key') }

  def solved_payload(number: 1234)
    challenge = Altcha::Challenge.create(number: number, max_number: 45_000)
    Base64.strict_encode64(challenge.to_h.except(:maxnumber).merge(number: number).to_json)
  end

  describe '.verify_and_save' do
    it 'accepts and stores a valid solution' do
      expect { expect(described_class.verify_and_save(solved_payload)).to be(true) }
        .to change(described_class, :count).by(1)
    end

    it 'rejects a replayed solution' do
      payload = solved_payload

      expect(described_class.verify_and_save(payload)).to be(true)
      expect(described_class.verify_and_save(payload)).to be(false)
    end

    it 'rejects a wrong number' do
      payload = JSON.parse(Base64.decode64(solved_payload)).merge('number' => 1)

      expect(described_class.verify_and_save(Base64.strict_encode64(payload.to_json))).to be(false)
    end
  end
end
