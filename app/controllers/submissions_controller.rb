class SubmissionsController < ApplicationController
  LEGACY_ATTACHMENT_FIELD = /\Asubmission\[attachments\[\]([^\[\]]+)\]\z/

  skip_before_action :verify_authenticity_token, only: :start
  before_action :set_metadata
  before_action :build_submission, only: [:start, :create]
  before_action :load_submission, only: [:show, :finish, :download_file]

  def start
    @submission.preselect_transactional_emails
  end

  def create
    if @submission.save
      redirect_to @submission
    else
      render :start, status: :unprocessable_content
    end
  end

  def show
  end

  def finish
    @submission.finish

    redirect_to @submission.callback_url
  end

  def download_file
    attachment = @submission.attachments.find { |attachment| attachment['filename'] == params[:filename] }
    if attachment
      data = Base64.decode64(attachment['body_base64']).force_encoding('UTF-8')
      send_data data, filename: attachment['filename'], disposition: :attachment
    end
  end

  def test
    render layout: false # used only in tests
  end

  private

  def submission_params
    normalize_legacy_attachments!
    params.require(:submission).permit(
      :email,
      :callback_url,
      :callback_step_path,
      :callback_step_status,
      :raw_extra,
      subscription_types: [],
      selected_subscription_types: [],
      attachments: [:filename, :body_base64],
    )
  end

  # Older integrators post attachments as `submission[attachments[]filename]`.
  # Rack 2 parsed that into an array of hashes, Rails 8 / Rack 3 parse it into
  # a single `"attachments["` hash where every further attachment overwrites
  # the previous one. Rebuild the array from the raw form pairs (available for
  # both url-encoded and multipart bodies) with the old Rack 2 semantics.
  def normalize_legacy_attachments!
    submission = params[:submission]
    return unless submission.is_a?(ActionController::Parameters)
    return unless submission.key?("attachments[")

    submission.delete("attachments[")
    attachments = legacy_attachments
    submission[:attachments] = attachments if attachments.any?
  end

  def legacy_attachments
    (request.request_parameters_list || []).each_with_object([]) do |(name, value), attachments|
      field = name.to_s[LEGACY_ATTACHMENT_FIELD, 1]
      next unless field && value.is_a?(String)

      attachments << {} if attachments.empty? || attachments.last.key?(field)
      attachments.last[field] = value
    end
  end

  def set_metadata
    @metadata.og.title = params[:title] || 'Návody.Digital: Podanie' # TODO
  end

  def build_submission
    @submission = current_user.build_submission(
      submission_params,
      extra: params[:submission][:extra],
      skip_subscribe: params[:skip_subscribe],
      callback_step: find_callback_step_by_path(submission_params[:callback_step_path])
    )
  end

  def load_submission
    @submission = current_user.find_submission!(params[:id] || params[:submission_id])
  end

  def find_callback_step_by_path(callback_step_path)
    route = Rails.application.routes.recognize_path(callback_step_path)
    return nil if route < { controller: 'steps', action: 'show' }

    Step.where(slug: route[:id]).joins(:journey).where(journey: { slug: route[:journey_id] }).first
  end
end
