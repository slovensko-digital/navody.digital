require 'rails_helper'

RSpec.describe NotificationSubscriptionsController, type: :controller do
  let(:user) { create(:user) }
  let(:blank_journey) { create(:journey, published_status: "BLANK") }

  describe "POST #create" do
    let(:valid_params) do
      {
        notification_subscription_group: {
          email: 'test@example.com',
          selected_subscription_types: ['VoteSubscription'],
          subscription_types: ['VoteSubscription']
        },
        altcha: Base64.encode64('{"test": "data"}')
      }
    end

    let(:blank_journey_params) do
      {
        notification_subscription_group: {
          email: 'test@example.com',
          selected_subscription_types: ['BlankJourneySubscription'],
          subscription_types: ['BlankJourneySubscription'],
          journey_id: blank_journey.id
        },
        altcha: Base64.encode64('{"test": "data"}')
      }
    end

    before do
      allow(AltchaSolution).to receive(:verify_and_save).and_return(true)
    end

    context "as an anonymous user" do
      render_views

      it 'rejects a missing form as a bad request' do
        expect { post :create, params: {}, xhr: true }.to raise_error(ActionController::ParameterMissing)
      end

      it 'renders validation errors when no options were submitted' do
        post :create, params: { notification_subscription_group: { email: 'jana@example.com' } }, xhr: true
        expect(response.body).to include('Vyberte si aspoň jeden typ notifikácie')
      end

      it 'does not save partial subscriptions when the journey no longer exists' do
        params = blank_journey_params
        params[:notification_subscription_group][:selected_subscription_types].unshift('VoteSubscription')
        blank_journey.destroy!
        post :create, params: params, xhr: true
        expect(response).to render_template(:new)
        expect(assigns(:group).errors[:selected_subscription_types]).to be_present
        expect(NotificationSubscription.count).to eq(0)
      end

      it 'rejects obsolete notification types without raising an exception' do
        params = valid_params
        params[:notification_subscription_group][:selected_subscription_types] = ['RemovedSubscription']
        post :create, params: params, xhr: true
        expect(response).to render_template(:new)
        expect(NotificationSubscription.count).to eq(0)
      end

      it "creates a notification subscription group" do
        post :create, params: valid_params, xhr: true
        expect(assigns(:group)).to be_a(NotificationSubscriptionGroup)
        expect(response).to have_http_status(:success)
      end

      it "subscribes to blank journey notification" do
        post :create, params: blank_journey_params, xhr: true
        expect(assigns(:group).journey).to eq(blank_journey)
        expect(response).to have_http_status(:success)
      end

      it "assigns anonymous user to the group" do
        post :create, params: valid_params, xhr: true
        expect(assigns(:group).user).to be_a(AnonymousUser)
      end
    end

    context "as a logged in user" do
      before do
        session[:user_id] = user.id
      end

      it 'keeps one confirmed subscription per journey for a signed-in subscriber' do
        other = create(:journey, published_status: 'BLANK')
        params = blank_journey_params
        params[:notification_subscription_group][:email] = user.email
        [blank_journey, other, blank_journey].each do |journey|
          params[:notification_subscription_group][:journey_id] = journey.id
          post :create, params: params, xhr: true
        end
        subscriptions = NotificationSubscription.where(email: user.email).where.not(confirmed_at: nil)
        expect(subscriptions.pluck(:journey_id)).to match_array([blank_journey.id, other.id])
      end

      it "creates a notification subscription group" do
        post :create, params: valid_params, xhr: true
        expect(assigns(:group)).to be_a(NotificationSubscriptionGroup)
        expect(response).to have_http_status(:success)
      end

      it "subscribes to blank journey notification" do
        post :create, params: blank_journey_params, xhr: true
        expect(assigns(:group).user).to eq(user)
        expect(assigns(:group).journey).to eq(blank_journey)
      end

      it "assigns current_user to the group" do
        post :create, params: valid_params, xhr: true
        expect(assigns(:group).user).to eq(user)
      end
    end

    context "when ALTCHA verification fails" do
      render_views

      before do
        allow(AltchaSolution).to receive(:verify_and_save).and_return(false)
      end

      it "renders failure template" do
        post :create, params: valid_params, xhr: true
        expect(response).to render_template(:failure)
        expect(response).to have_http_status(:unprocessable_content)
      end

      it 'retains the selected journey so the form can be submitted again' do
        blank_journey_params[:notification_subscription_group].delete(:subscription_types)
        post :create, params: blank_journey_params, xhr: true
        expect(assigns(:group).journey).to eq(blank_journey)
        expect(response.body).to include('BlankJourneySubscription', 'journey_id')
        expect(NotificationSubscription.count).to eq(0)
      end
    end

    context "when save fails" do
      before do
        allow_any_instance_of(NotificationSubscriptionGroup).to receive(:save).and_return(false)
      end

      it "renders the new template" do
        post :create, params: valid_params, xhr: true
        expect(response).to render_template(:new)
      end
    end
  end

  describe "GET #confirm" do
    let(:token) { SecureRandom.uuid }
    let!(:subscription) do
      create(:notification_subscription, type: 'VoteSubscription', email: 'jana@example.com',
             confirmation_token: token, confirmation_sent_at: 1.hour.ago)
    end

    it 'confirms all selected subscriptions only once, even when the link is reopened' do
      second = create(:notification_subscription, type: 'NewsletterSubscription', email: subscription.email,
                      confirmation_token: token, confirmation_sent_at: 1.hour.ago)
      expect { get :confirm, params: { id: token } }.to have_enqueued_job(SubscribeToNewsletterJob).twice
      expect(response).to have_http_status(:success)
      expect(subscription.reload.confirmed_at).to be_present
      expect(second.reload.confirmed_at).to be_present
      expect { get :confirm, params: { id: token } }.not_to have_enqueued_job(SubscribeToNewsletterJob)
    end

    it 'honours the 24-hour validity period stated in the email' do
      subscription.update!(confirmation_sent_at: 25.hours.ago)
      expect { get :confirm, params: { id: token } }.not_to have_enqueued_job(SubscribeToNewsletterJob)
      expect(response).to redirect_to(notification_subscription_groups_path)
      expect(flash[:alert]).to be_present
      expect(subscription.reload.confirmed_at).to be_nil
    end

    it 'does not display a success page for an unknown link' do
      get :confirm, params: { id: SecureRandom.uuid }
      expect(response).to redirect_to(notification_subscription_groups_path)
      expect(flash[:alert]).to be_present
    end

    it 'ignores links already confirmed before the upgrade' do
      subscription.update!(confirmed_at: 30.minutes.ago)
      expect { get :confirm, params: { id: token } }.not_to have_enqueued_job(SubscribeToNewsletterJob)
    end

    it 'does not match subscriptions without a token for malformed links' do
      subscription.update!(confirmation_token: nil)
      get :confirm, params: { id: 'invalid' }
      expect(response).to redirect_to(notification_subscription_groups_path)
      expect(subscription.reload.confirmed_at).to be_nil
    end
  end
end
