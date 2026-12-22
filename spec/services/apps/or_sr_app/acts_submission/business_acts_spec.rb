require 'rails_helper'

RSpec.describe Apps::OrSrApp::ActsSubmission::BusinessActs do
  subject(:business_acts) { described_class.new }

  let(:stubs) { Faraday::Adapter::Test::Stubs.new }

  before do
    allow(business_acts).to receive(:client).and_return(
      Faraday.new do |faraday|
        faraday.response :json
        faraday.adapter :test, stubs
      end
    )
  end

  describe '#search_business' do
    it 'finds businesses by name or CIN in the ORSR API' do
      stubs.get('https://sluzby.orsr.sk/api/legal-person') do |env|
        expect(env.params).to eq('Filter.CorporateBodyFullNameOrRegistrationNumber' => 'služby slovensko')
        [200, { 'Content-Type' => 'application/json' }, {
          filteredCount: 1,
          data: [{
            id: 380233,
            section: 3,
            insertNumber: 119763,
            court: 2,
            fileReference: { section: 'Sro', insertNumber: 119763, court: 'B', formattedValueSpaced: 'Sro 119763/B' },
            corporateBodyFullName: 'Služby Slovensko.Digital, s.r.o.',
            registrationNumber: '50881337',
            physicalAddressLine1: 'Staré grunty 18',
            physicalAddressLine2: '841 04 Bratislava - mestská časť Karlova Ves',
          }],
        }.to_json]
      end

      business = business_acts.search_business('služby slovensko').sole

      expect(business).to have_attributes(
        ico: '50881337',
        name: 'Služby Slovensko.Digital, s.r.o.',
        address: 'Staré grunty 18, 841 04 Bratislava - mestská časť Karlova Ves',
        oddiel: 3,
        vlozka: 119763,
        sud: 2,
        section_code: 'Sro',
        court_code: 'B',
      )
    end

    it 'returns no businesses for a blank query' do
      expect(business_acts.search_business('')).to eq([])
    end
  end

  describe '#search_acts' do
    let(:business) do
      described_class::Business.new(
        ico: '50881337', name: 'Služby Slovensko.Digital, s.r.o.', oddiel: 3, vlozka: 119763, sud: 2,
        section_code: 'Sro', court_code: 'B'
      )
    end

    it 'lists the documents of the business from the ORSR API' do
      stubs.get('https://sluzby.orsr.sk/api/legal-person/documents') do |env|
        expect(env.params).to eq('oddiel' => 'Sro', 'vlozka' => '119763', 'sud' => 'B')
        [200, { 'Content-Type' => 'application/json' }, [{
          serialNumber: 33,
          name: 'Schválená účtovná závierka za rok 2025',
          formattedName: '<b>Schválená účtovná závierka za rok 2025</b>, typ: 5',
          type: 5,
          deliveryDate: '2026-03-29T00:00:00',
          pageCount: 3,
          isElectronic: true,
        }].to_json]
      end

      act = business_acts.search_acts(business).sole

      expect(act).to have_attributes(
        name: 'Schválená účtovná závierka za rok 2025',
        type: 5,
        delivery_date: '2026-03-29T00:00:00',
        serial_number: 33,
        page_count: 3,
      )
      expect(JSON.parse(act.json_value)).to eq(
        'id' => 33, 'name' => 'Schválená účtovná závierka za rok 2025', 'code' => 33, 'make_copy' => true
      )
    end
  end
end
