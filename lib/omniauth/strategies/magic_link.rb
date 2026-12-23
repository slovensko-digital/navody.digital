require 'omniauth'

module OmniAuth
  module Strategies
    class MagicLink
      include OmniAuth::Strategy

      attr_reader :payload

      option :fields, [:email]
      option :uid_field, :email
      option :on_send_link, nil
      option :info_path, nil
      option :code_lifetime, 10.minutes

      def request_phase
        email = request.params['email']
        return fail!(:empty_email) unless email.present?
        return fail!(:invalid_email) unless email.match? URI::MailTo::EMAIL_REGEXP

        params = {}

        eid_sub = request.params['eid_sub']
        if eid_sub.present?
          params[:eid_sub] = eid_sub
        end

        token = generate_magic_code(email, session.id, params)

        options[:on_send_link]&.call(email, token)

        redirect "#{info_url}?#{URI.encode_www_form(email: email)}"
      end

      def callback_phase
        token = request.params['token']
        @payload = parse_payload(token)

        return fail!(:invalid_credentials) unless payload

        super
      end

      uid do
        raw_info[:email]
      end

      info do
        raw_info
      end

      def raw_info
        payload
      end

      protected

      def parse_payload(token)
        payload = verifier.verify(token, purpose: :magic_link).symbolize_keys
        return false if payload[:session_id].to_s != session.id.to_s

        payload
      rescue ActiveSupport::MessageVerifier::InvalidSignature
        false
      end

      def generate_magic_code(email, session_id, params = {})
        verifier
          .generate(
            verifier_payload(email, session_id, params),
            expires_in: options[:code_lifetime],
            purpose: :magic_link
          )
      end

      def info_path
        options[:info_path] || "#{path_prefix}/#{name}/info"
      end

      def info_url
        full_host + script_name + info_path
      end

      def secret_key
        Rails.application.config.secret_key_base
      end

      def verifier_payload(email, session_id, params = {})
        # Store the session id as a plain string: the verifier serializes
        # to JSON, which would otherwise turn rich session id objects
        # into hashes that no longer compare equal.
        {}
          .merge(params)
          .merge(email: email, session_id: session_id.to_s)
      end

      def verifier
        ActiveSupport::MessageVerifier.new(secret_key)
      end
    end
  end
end
