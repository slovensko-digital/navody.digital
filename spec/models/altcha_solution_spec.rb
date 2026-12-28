require 'rails_helper'

RSpec.describe AltchaSolution, type: :model do
  before { allow(Altcha).to receive(:hmac_key).and_return('test-hmac-key') }

  def solved_payload(number: 1234)
    challenge = Altcha::Challenge.create(number: number, max_number: 45_000)
    Base64.strict_encode64(challenge.to_h.except(:maxnumber).merge(number: number).to_json)
  end

  describe '.verify_and_save' do
    it 'rejects malformed widget payloads without raising or storing them' do
      [nil, 'invalid', [], 42, false].each do |value|
        expect(described_class.verify_and_save(Base64.strict_encode64(value.to_json))).to be(false)
      end
      expect(described_class.count).to eq(0)
    end

    it 'stores only the verified fields when the widget includes extra metadata' do
      payload = JSON.parse(Base64.decode64(solved_payload)).merge('widget_version' => '3', 'id' => 999_999)
      expect(described_class.verify_and_save(Base64.strict_encode64(payload.to_json))).to be(true)
      expect(described_class.sole.id).not_to eq(999_999)
    end

    it 'accepts and stores a valid solution' do
      expect { expect(described_class.verify_and_save(solved_payload)).to be(true) }
        .to change(described_class, :count).by(1)
    end

    it 'rejects a replayed solution' do
      payload = solved_payload

      expect(described_class.verify_and_save(payload)).to be(true)
      expect(described_class.verify_and_save(payload)).to be(false)
    end

    it 'allows only one database record per verified signature' do
      expect(described_class.verify_and_save(solved_payload)).to be(true)
      duplicate = described_class.sole.dup
      duplicate.salt = 'different metadata'
      expect { duplicate.save! }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it 'rejects a wrong number' do
      payload = JSON.parse(Base64.decode64(solved_payload)).merge('number' => 1)

      expect(described_class.verify_and_save(Base64.strict_encode64(payload.to_json))).to be(false)
    end
  end
end
