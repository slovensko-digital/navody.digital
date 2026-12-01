# frozen_string_literal: true

Altcha.setup do |config|
  config.algorithm = 'SHA-256'
  # The widget brute-forces numbers from 0 up to max_number, so the secret
  # number's range sets the proof-of-work cost. AltchaController picks it from
  # AltchaController::NUMBER_RANGE; max_number must match its upper bound.
  config.max_number = 45_000
  config.timeout = 5.minutes
  config.hmac_key = Rails.application.config_for(:auth).dig(:altcha, :hmac_key)
end
