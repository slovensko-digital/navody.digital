class NotificationSubscriptionsController < ApplicationController
  invisible_captcha only: [:create], scope: :notification_subscription_group, honeypot: :more

  def index
    @metadata.og.image = 'og-subscriptions.jpg'
  end

  def create
    attributes = notification_group_params
    journey_id = attributes.delete(:journey_id)
    @group = NotificationSubscriptionGroup.new(attributes)
    @group.subscription_types ||= @group.selected_subscription_types
    @group.user = current_user
    @group.journey = Journey.find_by(id: journey_id) if journey_id.present?

    if AltchaSolution.verify_and_save(params[:altcha])
      respond_to do |format|
        if @group.save
          format.js
        else
          format.js { render :new }
        end
      end
    else
      respond_to do |format|
        format.js { render :failure, status: :unprocessable_content}
      end
    end
  end

  def confirm
    @subscriptions = NotificationSubscription.confirm_by_token(params[:id])
    if @subscriptions.empty?
      redirect_to notification_subscription_groups_path,
                  alert: 'Odkaz na potvrdenie odberu je neplatný, už bol použitý alebo vypršala jeho platnosť.'
    end
  end

  private

  def notification_group_params
    params.expect(notification_subscription_group: [
      :email, :journey_id, selected_subscription_types: [], subscription_types: []
    ])
  end
end
