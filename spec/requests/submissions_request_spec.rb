require 'rails_helper'

RSpec.describe "Submissions", type: :request do
  describe "POST /podania/nove (public facing API)" do
    let(:path) { start_submissions_path }

    def attachment_fields(body)
      html = Nokogiri::HTML(body)
      filenames = html.css('input[name="submission[attachments][][filename]"]').map { |i| i['value'] }
      bodies = html.css('input[name="submission[attachments][][body_base64]"]').map { |i| i['value'] }
      filenames.zip(bodies)
    end

    def multipart_body(boundary, pairs)
      pairs.map do |name, value|
        "--#{boundary}\r\nContent-Disposition: form-data; name=\"#{name}\"\r\n\r\n#{value}\r\n"
      end.join + "--#{boundary}--\r\n"
    end

    let(:common_pairs) do
      [
        ['submission[email]', 'jan@example.com'],
        ['submission[callback_url]', '/'],
        ['submission[subscription_types][]', 'EmailMeSubmissionInstructionsEmail'],
      ]
    end

    it 'accepts attachments in the documented array of hashes form' do
      pairs = common_pairs + [
        ['submission[attachments][][filename]', 'a.xml'],
        ['submission[attachments][][body_base64]', 'QQ=='],
        ['submission[attachments][][filename]', 'b.xml'],
        ['submission[attachments][][body_base64]', 'Qg=='],
      ]

      post path, params: URI.encode_www_form(pairs), headers: { 'CONTENT_TYPE' => 'application/x-www-form-urlencoded' }

      expect(response).to have_http_status(:ok)
      expect(attachment_fields(response.body)).to eq([['a.xml', 'QQ=='], ['b.xml', 'Qg==']])
    end

    context 'with legacy submission[attachments[]field] naming' do
      let(:legacy_pairs) do
        common_pairs + [
          ['submission[attachments[]filename]', 'a.xml'],
          ['submission[attachments[]body_base64]', 'QQ=='],
          ['submission[attachments[]filename]', 'b.xml'],
          ['submission[attachments[]body_base64]', 'Qg=='],
        ]
      end

      it 'keeps every attachment of an url-encoded form' do
        post path, params: URI.encode_www_form(legacy_pairs), headers: { 'CONTENT_TYPE' => 'application/x-www-form-urlencoded' }

        expect(response).to have_http_status(:ok)
        expect(attachment_fields(response.body)).to eq([['a.xml', 'QQ=='], ['b.xml', 'Qg==']])
      end

      it 'keeps every attachment of a multipart form' do
        boundary = 'navodyboundary'

        post path, params: multipart_body(boundary, legacy_pairs), headers: { 'CONTENT_TYPE' => "multipart/form-data; boundary=#{boundary}" }

        expect(response).to have_http_status(:ok)
        expect(attachment_fields(response.body)).to eq([['a.xml', 'QQ=='], ['b.xml', 'Qg==']])
      end

      it 'accepts a single attachment' do
        pairs = common_pairs + [
          ['submission[attachments[]filename]', 'fuzs.xml'],
          ['submission[attachments[]body_base64]', 'PGZvcm0vPg=='],
        ]

        post path, params: URI.encode_www_form(pairs), headers: { 'CONTENT_TYPE' => 'application/x-www-form-urlencoded' }

        expect(response).to have_http_status(:ok)
        expect(attachment_fields(response.body)).to eq([['fuzs.xml', 'PGZvcm0vPg==']])
      end
    end
  end
end
