require "rails_helper"

RSpec.describe NotificationSubscriptionMailer, type: :mailer do
  it 'sends the confirmation link to the subscriber using the public HTTPS address' do
    allow(described_class).to receive(:default_url_options).and_return(host: 'navody.example.com', protocol: 'https')
    mail = described_class.with(email: 'jana@example.com', token: 'test-token').confirmation_email
    expect(mail.to).to eq(['jana@example.com'])
    link = Nokogiri::HTML(mail.body.decoded).at_css('.yield a')['href']
    expect(link).to eq("https://navody.example.com#{confirm_notification_subscription_group_path('test-token')}")
  end
end
