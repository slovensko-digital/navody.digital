class AltchaSolution < ApplicationRecord
  validates :algorithm, :challenge, :salt, :signature, :number, presence: true

  def self.verify_and_save(base64encoded)
    submission = Altcha::Submission.verify(base64encoded)
    return false unless submission

    # The unique index protects against replay across all application instances.
    new(
      algorithm: submission.algorithm,
      challenge: submission.challenge,
      salt: submission.salt,
      signature: submission.signature,
      number: submission.number
    ).save
  rescue ActiveRecord::RecordNotUnique
    false
  end

  def self.cleanup
    # Replay attacks are protected by the time stamp in the salt of the challenge for
    # the duration configured in the timeout. All solutions in the database that older
    # can be deleted.
    AltchaSolution.where('created_at < ?', Time.now - Altcha.timeout).delete_all
  end
end
