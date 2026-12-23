require 'rails_helper'

RSpec.describe SubscribeToNewsletterJob, type: :job do
  describe '#perform_now' do
    it 'subscribes the contact to the requested list' do
      expect(EmailService).to receive(:find_list).with('list-name').and_return(id: '34')
      expect(EmailService).to receive(:create_contact).with(
        email: 'email',
        listIds: ['34'],
        updateEnabled: true
      )
      described_class.perform_now('email', 'list-name')
    end

    context 'list not found' do
      it 'raises exception' do
        expect(EmailService).to receive(:find_list).with('list-name').and_return(nil)
        expect{
          described_class.perform_now('email', 'list-name')
        }.to raise_error(RuntimeError, 'Contact list not found: list-name')
      end
    end
  end
end
