class AltchaController < ApplicationController
  # The client has to try every number up to the secret one, so a lower bound
  # keeps the minimum proof-of-work cost (altcha-rails < 0.1 used num_range).
  NUMBER_RANGE = (30_000..45_000)

  def new
    challenge = Altcha::Challenge.create(
      number: SecureRandom.random_number(NUMBER_RANGE),
      max_number: NUMBER_RANGE.max
    )

    render json: challenge.to_json
  end
end
