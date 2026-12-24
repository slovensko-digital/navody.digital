module NotificationSubscriptionsHelper
  def render_notification_subscription_component(subscription_types, journey: nil, content: nil, &block)
    content = capture(&block) if block_given?
    group = NotificationSubscriptionGroup.new(subscription_types: subscription_types)
    group.user = current_user
    group.journey = journey
    @notification_form_index = @notification_form_index.to_i + 1
    render partial: 'notification_subscriptions/component', locals: { group: group, content: content, form_index: @notification_form_index }
  end

  def notification_form_id(index = params[:notification_form_index])
    number = index.to_s.to_i
    number > 1 ? "new_subscription_notification_group_#{number}" : 'new_subscription_notification_group'
  end
end
