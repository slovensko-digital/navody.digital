##
# Returns list of found businesses:
# $ businesses = Apps::BusinessRegisterApp::BusinessActs.new.search_business('my name')
#
# Returns list of acts for given business
# acts = Apps::BusinessRegisterApp::BusinessActs.new.search_acts(businesses.first)
#
module Apps
  module OrSrApp
    module ActsSubmission
      class BusinessActs
      def search_business(query)
        return [] unless query.present?
        res = client.get('https://sluzby.orsr.sk/api/legal-person', 'Filter.CorporateBodyFullNameOrRegistrationNumber' => query)

        if res.success?
          Business.array_from_json(res.body)
        else
          Rails.logger.error res.body
          raise "Api fail"
        end
      end

      def search_acts(business)
        if !business || business.section_code.blank? || business.vlozka.blank? || business.court_code.blank?
          return []
        end

        res = client.get(
          'https://sluzby.orsr.sk/api/legal-person/documents',
          oddiel: business.section_code,
          vlozka: business.vlozka,
          sud: business.court_code,
        )
        if res.success?
          Act.array_from_json(res.body)
        else
          Rails.logger.error res.body
          raise "Api fail"
        end
      end

      def perform
      end

      def client
        Faraday.new do |faraday|
          faraday.request :json
          faraday.response :json
          faraday.response(:logger, Rails.logger, headers: false, bodies: false)
        end
      end

      class Business
        include ActiveModel::Model
        attr_accessor(:ico, :name, :address, :oddiel, :vlozka, :sud, :section_code, :court_code, :raw)

        def self.array_from_json(json)
          json['data'].map do |business|
            new(
              ico: business['registrationNumber'],
              name: business['corporateBodyFullName'],
              address: business.values_at('physicalAddressLine1', 'physicalAddressLine2').compact_blank.join(', '),
              oddiel: business['section'],
              vlozka: business['insertNumber'],
              sud: business['court'],
              section_code: business.dig('fileReference', 'section'),
              court_code: business.dig('fileReference', 'court'),
              raw: business,
            )
          end
        end
      end

      class Act
        include ActiveModel::Model
        attr_accessor(:raw, :name, :formatted_name, :type, :delivery_date, :serial_number, :page_count, :make_copy, :json_value)

        def self.array_from_json(json)
          json.map do |act|
            new(
              name: act['name'],
              formatted_name: act['formattedName'],
              type: act['type'],
              delivery_date: act['deliveryDate'],
              serial_number: act['serialNumber'],
              page_count: act['pageCount'],
              raw: act,
              make_copy: false,
              json_value: {
                "id" => act['serialNumber'],
                "name" => act['name'],
                "code" => act['serialNumber'],
                "make_copy" => true
              }.to_json
            )
          end
        end
      end
      end
    end
  end
end
