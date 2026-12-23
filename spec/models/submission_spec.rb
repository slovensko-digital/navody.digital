require 'rails_helper'

RSpec.describe Submission, type: :model do
  include ActiveSupport::Testing::TimeHelpers

  it 'retains all download-only attachments for 20 minutes without subscribing the user' do
    files = [{ 'filename' => 'a.xml', 'body_base64' => 'QQ==' }, { 'filename' => 'b.xml', 'body_base64' => 'Qg==' }]
    submission = described_class.new(callback_url: '/', skip_subscribe: true, attachments: files,
                                     selected_subscription_types: ['NewsletterSubscription'])
    expect { submission.save! }.not_to have_enqueued_job
    expect(submission.reload.attachments).to eq(files)
    expect(submission.selected_subscription_types).to be_empty
    travel 19.minutes
    expect(described_class.expired).not_to include(submission)
    travel 2.minutes
    expect(described_class.expired).to include(submission)
  end
end
