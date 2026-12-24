class EmailService
  class << self
    def subscribe_to_newsletter(email, list_name)
      list = find_list(list_name)

      raise "Contact list not found: #{list_name}" unless list && list[:id]

      create_contact(email: email, listIds: [list[:id]], updateEnabled: true)
    end

    def subscribe_to_newsletter_with_doi(email, list_name)
      list = find_list(list_name)

      raise "Contact list not found: #{list_name}" unless list && list[:id]

      create_doi_contact(email: email, include_list_ids: [list[:id]])
    end

    def send_email(params)
      email = Brevo::SendSmtpEmail.new(params)
      transactional_emails_api.send_transac_email(email)
    end

    private

    def doi_template_id
      ENV['BREVO_DOI_TEMPLATE_ID']&.to_i
    end

    def create_contact(params)
      contacts_api.create_contact(params)
    end

    def create_doi_contact(params)
      raise ArgumentError, "Email is required" if params[:email].blank?
      raise ArgumentError, "Include list IDs are required" if params[:include_list_ids].blank?

      doi_contact = Brevo::CreateDoiContact.new
      doi_contact.email = params[:email]
      doi_contact.include_list_ids = params[:include_list_ids]
      doi_contact.template_id = doi_template_id
      doi_contact.redirection_url = Rails.application.routes.url_helpers.newsletter_confirmed_url(
        **ActionMailer::Base.default_url_options
      )

      Brevo::ContactsApi.new.create_doi_contact(doi_contact)
    end

    def find_list(name)
      options = {
        limit: 50,
        offset: 0
      }
      result = contacts_api.get_lists(options)
      total_pages = (result.count / options[:limit]) + 1

      total_pages.times do |n|
        matched = result.lists.detect { |i| i[:name] == name }
        return matched if matched
        return if (n + 1) == total_pages

        options[:offset] = (n + 1) * options[:limit]
        result = contacts_api.get_lists(options)
      end
    end

    def contacts_api
      Brevo::ContactsApi.new
    end

    def transactional_emails_api
      Brevo::TransactionalEmailsApi.new
    end
  end
end
