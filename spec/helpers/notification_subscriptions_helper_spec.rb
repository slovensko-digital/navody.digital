require 'rails_helper'

RSpec.describe NotificationSubscriptionsHelper, type: :helper do
  it 'includes the signed-in email and preselects a single notification type' do
    user = create(:user)
    helper.define_singleton_method(:current_user) { user }
    form = Capybara.string(helper.render_notification_subscription_component(['VoteSubscription']))
    expect(form).to have_field('notification_subscription_group[email]', type: 'hidden', with: user.email, visible: :all)
    expect(form).to have_field('notification_subscription_group[selected_subscription_types][]',
                               type: 'hidden', with: 'VoteSubscription', visible: :all)
  end
end
