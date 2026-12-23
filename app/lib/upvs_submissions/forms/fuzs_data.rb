module UpvsSubmissions
  module Forms
    class FuzsData
      include ActiveModel::Model

      attr_accessor(:cin, :name, :address, :court, :org_type, :registration_number, :stakeholders)

      def initialize(cin: nil, name: nil, address: nil, court: nil, registration_number: nil, type: nil, stakeholders: nil)
        corporate_body = get_datahub_corporate_body(cin) unless name

        @cin = cin
        @name = name || corporate_body['name']
        @address = (address ? load_address(address) : load_original_address(corporate_body))
        @court = court ? load_court_from_json(court) : load_court(corporate_body)
        @org_type = type || corporate_body['registration_number']&.split('/')[0]
        @registration_number = registration_number || corporate_body['registration_number']&.split('/')[1]

        raise FuzsError.new unless sro?

        if name
          @registration_number = registration_number
          @stakeholders = load_stakeholders_from_json(stakeholders)
        else
          or_sr_document = OrSrRecordFetcher.get_document(cin)
          @deposit_entries = OrSrRecordFetcher.get_stakeholders_deposit_entries(or_sr_document)
          @identifiers_status = OrSrRecordFetcher.get_stakeholders_identifiers_status(or_sr_document)
          @stakeholders = load_stakeholders_from_cb(corporate_body)

          raise FuzsError.new unless OrSrRecordFetcher.get_stakeholders(or_sr_document).size == @stakeholders.size
        end
      end

      def sro?
        @org_type&.casecmp('sro') == 0
      end

      def all_stakeholders_ok?
        @stakeholders.all? { |stakeholder| stakeholder.identifier_ok }
      end

      def stakeholders_with_missing_identifiers
        @stakeholders.select{ |stakeholder| !stakeholder.identifier_ok }
      end

      def stakeholders_with_missing_identifiers_persons
        stakeholders_with_missing_identifiers.select{ |stakeholder| stakeholder.is_person? }
      end

      def stakeholders_with_missing_identifiers_cb
        stakeholders_with_missing_identifiers.select{ |stakeholder| !stakeholder.is_person? }
      end

      def all_stakeholders_persons?
        @stakeholders.all? { |stakeholder| stakeholder.is_person? }
      end

      def all_stakeholders_corporate_bodies?
        @stakeholders.all? { |stakeholder| !stakeholder.is_person? }
      end

      def with_missing_municipality_identifier?
        @address.slovak? && @address.originally_missing_municipality_id
      end

      class Address
        include ActiveModel::Model

        attr_accessor(:street, :number, :postal_code, :original_municipality, :municipality, :municipality_identifier, :originally_missing_municipality_id, :country, :country_identifier)

        def initialize(street: nil, number: nil, building_number: nil, reg_number: nil, original_municipality: nil, municipality: nil, originally_missing_municipality_id: nil, postal_code: nil, country: nil)
          @street = street
          registration_number = (reg_number != 0 ? reg_number : nil)
          @number = number.present? ? number : join_numbers(building_number, registration_number)
          @postal_code = postal_code
          @original_municipality = original_municipality
          @municipality = municipality.present? ? municipality : original_municipality
          @originally_missing_municipality_id = originally_missing_municipality_id
          @country = country
          load_municipality_identifier
          load_country_identifier

          raise FuzsError.new unless required_data_present?
        end

        def formatted
          [street_with_number, postal_code, municipality].compact.join(', ')
        end

        def update_municipality(value)
          @municipality = value
          load_municipality_identifier
        end

        def municipality_code_list
          original_municipality_similars = CodeList::Municipality.where("value ilike ?", "#{@original_municipality}%")

          return original_municipality_similars if original_municipality_similars.present?

          CodeList::Municipality.where("value ilike ?", "#{@original_municipality.split('-')&.first&.strip}%")
        end

        def unsupported_slovak_address?
          slovak? && originally_missing_municipality_id && !municipality_code_list.present?
        end

        def slovak?
          country&.include?('Slovenská')
        end

        private

        def street_with_number
          [street, number].compact.join(' ')
        end

        def join_numbers(building_number, reg_number)
          [reg_number, building_number].compact.join('/')
        end

        def load_municipality_identifier
          return unless slovak?

          municipality_code_list_object = CodeList::Municipality.where("lower(value) = lower(?)", @municipality&.strip).take
          @municipality_identifier = municipality_code_list_object&.identifier
        end

        def load_country_identifier
          country_code_list_object = CodeList::Country.where("lower(value) = lower(?)", @country&.strip).take
          @country_identifier = country_code_list_object&.identifier
        end

        def required_data_present?
          @number.present? && @municipality.present? && @country.present?
        end
      end

      class Stakeholder
        include ActiveModel::Model

        attr_accessor(
          :full_name, :cin, :foreign, :identifier, :other_identifier, :other_identifier_type,
          :dob_day, :dob_month, :dob_year,
          :address,
          :person_given_names, :person_family_names, :person_prefixes, :person_postfixes,
          :deposit_entries, :deposit, :deposit_currency, :paid_deposit, :paid_deposit_currency,
          :identifier_ok
        )

        def initialize(
          full_name: nil, cin: nil, foreign: nil, identifier: nil, other_identifier: nil, other_identifier_type: nil,
          dob_year: nil, dob_month: nil, dob_day: nil,
          person_formatted_name: nil, person_given_names: nil, person_family_names: nil, person_prefixes: nil, person_postfixes: nil,
          address_street: nil, address_reg_number: nil, address_building_number: nil, address_postal_code: nil, address_municipality: nil, address_country: nil,
          all_deposit_entries: nil, identifiers_status: nil,
          address: nil, deposit_entries: nil, identifier_ok: nil
        )
          @full_name = full_name
          @cin = cin
          @foreign = foreign
          @identifier = identifier
          @other_identifier = other_identifier
          @other_identifier_type = other_identifier_type
          @dob_year = dob_year
          @dob_month = dob_month
          @dob_day = dob_day
          @address = address ? load_address_from_json(address) : load_address_from_datahub_cb(street: address_street, building_number: address_building_number, reg_number: address_reg_number,
                                                                             municipality: address_municipality, postal_code: address_postal_code, country: address_country)
          @person_given_names = person_given_names
          @person_family_names = person_family_names
          @person_prefixes = person_prefixes
          @person_postfixes = person_postfixes
          parse_person_formatted_name(person_formatted_name) if person_formatted_name
          @deposit_entries = deposit_entries ? load_deposit_entries(deposit_entries) : filter_deposit_entries(all_deposit_entries)&.map{ |entry| Deposit.new(*(entry.except("name")).values) }
          @identifier_ok = identifiers_status ? identifier_status(identifiers_status) : identifier_ok

          raise FuzsError.new if missing_deposit_entries? && !@identifier_ok
        end

        def name
          return [[prefixes.presence, given_name, family_name].compact.join(' '), postfixes.presence].compact.join(', ') if is_person?
          full_name
        end

        def given_name
          @person_given_names.compact.join(' ').presence
        end

        def family_name
          @person_family_names.compact.join(' ').presence
        end

        def postfixes
          @person_postfixes.compact.join(' ')
        end

        def prefixes
          @person_prefixes.compact.join(' ')
        end

        def is_person?
          @person_family_names.present? && !@full_name.present?
        end

        def date_of_birth
          @dob_year, @dob_month, @dob_day = get_date_of_birth_from_identifier(@identifier) if !@dob_year.present? && @identifier

          return nil unless (@dob_year.present? && @dob_month.present? && @dob_day.present?)

          @date_of_birth = Date.new(@dob_year.to_i, @dob_month.to_i, @dob_day.to_i)
        end

        def set_if_foreign(nationality: nil)
          @foreign = (nationality == 'sr' ? false : true)
        end

        def set_identifiers(identifier: nil, other_identifier: nil, other_identifier_type: nil)
          if @foreign
            @identifier = nil
            @other_identifier = other_identifier
            @other_identifier_type = other_identifier_type
          else
            @identifier = identifier
            @other_identifier = nil
            @other_identifier_type = nil
            @dob_year = nil
            @dob_month = nil
            @dob_day = nil
          end
        end

        def set_date_of_birth(year: nil, month: nil, day: nil)
          @dob_day = day.present? ? day.to_i : nil
          @dob_month = month.present? ? month.to_i : nil
          @dob_year = year.present? ? year.to_i : nil
        end

        def other_identifier_type_data
          id, value, code = nil, nil, nil

          case @other_identifier_type
          when 'ID'
            id, value, code = 1, 'preukaz totožnosti', 'ID'
          when 'CD'
            id, value, code = 2, 'cestovný doklad', 'CD'
          when 'DPC'
            id, value, code = 3, 'doklad o pobyte cudzinca', 'DPC'
          when 'IIU'
            id, value, code = 4, 'iný identifikačný údaj', 'IIU'
          end

          { :id => id, :value => value, :code => code }
        end

        def with_missing_municipality_identifier?
          @address.slovak? && @address.originally_missing_municipality_id
        end

        private

        def parse_person_formatted_name(formatted_name)
          return if @person_prefixes.present? || @person_postfixes.present?

          formatted_name_pattern = /(.*)\b#{given_name}\b\s\b#{family_name}\b(.*)/
          prefixes, postfixes = formatted_name.match(formatted_name_pattern).captures

          @person_prefixes = [prefixes.presence&.strip].compact
          @person_postfixes = [postfixes.presence&.strip&.delete_prefix(',')&.strip].compact
        end

        def load_address_from_datahub_cb(street: nil, building_number: nil, reg_number: nil, municipality: nil, postal_code: nil, country: nil)
          address = Address.new(street: street, building_number: building_number, reg_number: reg_number, original_municipality: municipality, postal_code: postal_code, country: country)
          address.originally_missing_municipality_id = !address.municipality_identifier.present?

          raise FuzsError.new if address.unsupported_slovak_address?

          address
        end

        def load_address_from_json(data)
          Address.new(street: data['street'], number: data['number'], original_municipality: data['original_municipality'], municipality: data['municipality'],
                      originally_missing_municipality_id: data['originally_missing_municipality_id'], postal_code: data['postal_code'], country: data['country'])
        end

        def get_date_of_birth_from_identifier(identifier)
          day = identifier[4..5].to_i
          month = identifier[2..3].to_i
          year = identifier[0..1].to_i

          month = (month > 50 ? month - 50 : month)
          year += (year > 20 ? 1900 : 2000)

          [year, month, day]
        end

        def load_deposit_entries(entries)
          entries.map { |entry| Deposit.new(entry["deposit"], entry.dig("deposit_currency", "code"), entry["paid_deposit"], entry.dig("paid_deposit_currency", "code")) }
        end

        def filter_deposit_entries(entries)
          entries&.select{ |entry| name_match?(entry["name"]) }
        end

        def missing_deposit_entries?
          data = @deposit_entries.first
          !(data.deposit && data.deposit_currency && data.paid_deposit && data.paid_deposit_currency)
        end

        def identifier_status(status)
          ok = status[:ok].select{ |entry| name_match?(entry) }
          !ok.empty?
        end

        def name_match?(data)
          person_name_match?(data) || cb_name_match?(data)
        end

        def person_name_match?(entry)
          is_person? && entry.include?(family_name) && entry.include?(given_name)
        end

        def cb_name_match?(entry)
          !is_person? && entry.include?(full_name)
        end

        class Deposit
          include ActiveModel::Model

          attr_accessor(:deposit, :deposit_currency, :paid_deposit, :paid_deposit_currency)

          def initialize(deposit, deposit_currency, paid_deposit, paid_deposit_currency)
            @deposit = deposit
            @deposit_currency = CodeList::Currency.find_by(code: deposit_currency)
            @paid_deposit = paid_deposit
            @paid_deposit_currency = CodeList::Currency.find_by(code: paid_deposit_currency)
          end
        end
      end

      class FuzsError < StandardError
      end

      private

      def get_datahub_corporate_body(cin, client: Faraday, datahub_url: ENV.fetch('DATAHUB_URL'), access_token: ENV.fetch('DATAHUB_ACCESS_TOKEN'))
        params = {
          :q => "cin:#{cin}",
          :expand => 'rpo2_organizations',
          :access_token => access_token
        }

        response = client.get("#{datahub_url}/api/datahub/corporate_bodies/search?#{params.to_query}")
        JSON.parse(response.body)
      end

      def effective_rpo2_organization(organizations)
        orgs = organizations.select{ |org| org.dig('data', 'termination').blank? }

        raise FuzsError.new if orgs.size != 1

        orgs.first
      end

      def load_address(data)
        Address.new(street: data['street'], number: data['number'], building_number: data['building_number'], reg_number: data['reg_number'],
                    original_municipality: data['original_municipality'], municipality: data['municipality'], originally_missing_municipality_id: data['originally_missing_municipality_id'],
                    postal_code: data['postal_code'], country: data['country'])
      end

      def load_court_from_json(data)
        CodeList::Court.where("name ilike ?", data['name']).take
      end

      def load_court(corporate_body)
        registration_office = corporate_body['registration_office'].sub('Okresný súd ', '')

        court = CodeList::Court.where("name ilike ?", registration_office.strip).take

        raise FuzsError.new unless court

        court
      end

      def load_stakeholders_from_cb(corporate_body)
        rpo_organization = effective_rpo2_organization(corporate_body['rpo2_organizations'])

        stakeholders_data = rpo_organization.dig('data', 'stakeholders')&.select{ |stakeholder| stakeholder['validTo'].nil? && STAKEHOLDER_TYPE_CODES.include?(stakeholder.dig('stakeholderType', 'code')) }

        stakeholders_data&.map do |data|
          person = data['personName'] || {}
          address = data['address'] || {}

          Stakeholder.new(
            full_name: data['fullName'], cin: data['identifier'].to_s[/\A\d+\z/],
            person_formatted_name: person['formatedName'], person_given_names: name_tokens(person['givenNames']), person_family_names: name_tokens(person['familyNames']),
            person_prefixes: name_tokens(person['prefixes']), person_postfixes: name_tokens(person['postfixes']),
            address_street: address['street'], address_reg_number: address['regNumber'], address_building_number: address['buildingNumber'],
            address_postal_code: Array(address['postalCodes']).first, address_municipality: address.dig('municipality', 'value'), address_country: address.dig('country', 'value'),
            all_deposit_entries: @deposit_entries, identifiers_status: @identifiers_status
          )
        end
      end

      def name_tokens(tokens)
        Array(tokens).map { |token| token.is_a?(Hash) ? token['value'] : token }
      end

      def load_stakeholders_from_json(stakeholders)
        @stakeholders = stakeholders&.map { |stakeholder| Stakeholder.new(
          full_name: stakeholder['full_name'], cin: stakeholder['cin'], address: stakeholder['address'],
          foreign: stakeholder['foreign'], identifier: stakeholder['identifier'], other_identifier: stakeholder['other_identifier'], other_identifier_type: stakeholder['other_identifier_type'],
          dob_year: stakeholder['dob_year'], dob_month: stakeholder['dob_month'], dob_day: stakeholder['dob_day'],
          person_given_names: stakeholder['person_given_names'], person_family_names: stakeholder['person_family_names'], person_prefixes: stakeholder['person_prefixes'], person_postfixes: stakeholder['person_postfixes'],
          deposit_entries: stakeholder['deposit_entries'], identifier_ok: stakeholder['identifier_ok']
        )}
      end

      def company_params(company)
        company.slice('name', 'cin').merge('address_params' => address_params(company))
      end

      def load_original_address(address)
        params = address.slice('street', 'building_number', 'reg_number', 'municipality', 'postal_code', 'country')
        address = Address.new(street: params['street'], building_number: params['building_number'], reg_number: params['reg_number'],
                              original_municipality: params['municipality'], postal_code: params['postal_code'], country: params['country'])
        address.originally_missing_municipality_id = !address.municipality_identifier.present?

        raise FuzsError.new if address.unsupported_slovak_address?

        address
      end

      # RPO V2 stakeholderType codes (CL010109): 99 = Spoločník v.o.s. / s.r.o.
      STAKEHOLDER_TYPE_CODES = ['99']
    end
  end
end
